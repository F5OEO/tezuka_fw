#!/bin/sh
# TEZUKA_FW_ENV_FALLBACK
#
# Tezuka normally stores its saved U-Boot environment in QSPI at /dev/mtd1.
# Boards without QSPI keep the environment in the plain-text /boot/uEnv.txt
# file on the SD card, which U-Boot imports at boot.  The stock fw_printenv /
# fw_setenv tools only understand the binary MTD format, so fall back to the
# text file when the configured environment device is absent.

# The stock fw_printenv binary decides between printenv and setenv from
# argv[0], so delegate through symlinks whose basenames are exactly
# "fw_printenv" and "fw_setenv".
REAL_PRINTENV=/usr/libexec/tezuka-fwenv/fw_printenv
REAL_SETENV=/usr/libexec/tezuka-fwenv/fw_setenv
ENVFILE="${FW_ENV_FILE:-/boot/uEnv.txt}"
FW_ENV_CONFIG="${FW_ENV_CONFIG:-/etc/fw_env.config}"

prog=${0##*/}

configured_device() {
    [ -r "$FW_ENV_CONFIG" ] || return 0
    awk '!/^[[:space:]]*#/ && NF { print $1; exit }' "$FW_ENV_CONFIG"
}

# Keep the stock tools whenever a real MTD/flash environment exists.
DEV=$(configured_device)
if [ -z "$DEV" ] || [ -e "$DEV" ] || [ ! -r "$ENVFILE" ]; then
    case "$prog" in
        fw_setenv) exec "$REAL_SETENV" "$@" ;;
        *)         exec "$REAL_PRINTENV" "$@" ;;
    esac
fi

print_all() {
    tr -d '\r' < "$ENVFILE" | awk '
        {
            sep = index($0, "=")
            if (sep > 1) {
                key = substr($0, 1, sep - 1)
                if (key ~ /^[A-Za-z_][A-Za-z0-9_]*$/) {
                    if (!(key in seen)) {
                        order[++n] = key
                        seen[key] = 1
                    }
                    value[key] = substr($0, sep + 1)
                }
            }
        }
        END {
            for (i = 1; i <= n; i++)
                print order[i] "=" value[order[i]]
        }
    '
}

get_env() {
    tr -d '\r' < "$ENVFILE" | awk -v key="$1" '
        {
            sep = index($0, "=")
            if (sep > 1 && substr($0, 1, sep - 1) == key) {
                val = substr($0, sep + 1)
                found = 1
            }
        }
        END {
            if (found)
                print val
            else
                exit 1
        }
    '
}

valid_key() {
    case "$1" in
        ''|*[!A-Za-z0-9_]*) return 1 ;;
        [0-9]*) return 1 ;;
    esac
    return 0
}

CR=$(printf '\r')
NL='
'

set_one() {
    key=$1
    value=$2
    valid_key "$key" || return 1
    case "$value" in
        *"$NL"*) return 1 ;;
    esac

    tmp=$(mktemp "${ENVFILE}.tmp.XXXXXX") || return 1
    found=0
    while IFS= read -r line || [ -n "$line" ]; do
        clean=${line%"$CR"}
        k=${clean%%=*}
        if [ "$clean" != "$k" ] && [ "$k" = "$key" ]; then
            if [ "$found" -eq 0 ]; then
                printf '%s=%s\n' "$key" "$value"
                found=1
            fi
        else
            printf '%s\n' "$line"
        fi
    done < "$ENVFILE" > "$tmp" || { rm -f "$tmp"; return 1; }

    if [ "$found" -eq 0 ]; then
        printf '%s=%s\n' "$key" "$value" >> "$tmp" || { rm -f "$tmp"; return 1; }
    fi

    sync
    mv -f "$tmp" "$ENVFILE" || { rm -f "$tmp"; return 1; }
    sync
    return 0
}

delete_one() {
    key=$1
    valid_key "$key" || return 1

    tmp=$(mktemp "${ENVFILE}.tmp.XXXXXX") || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        clean=${line%"$CR"}
        k=${clean%%=*}
        if [ "$clean" != "$k" ] && [ "$k" = "$key" ]; then
            continue
        fi
        printf '%s\n' "$line"
    done < "$ENVFILE" > "$tmp" || { rm -f "$tmp"; return 1; }

    sync
    mv -f "$tmp" "$ENVFILE" || { rm -f "$tmp"; return 1; }
    sync
    return 0
}

if [ "$prog" != "fw_setenv" ]; then
    if [ $# -eq 0 ]; then
        print_all
        exit 0
    fi

    names_only=0
    if [ "$1" = "-n" ]; then
        names_only=1
        shift
    fi
    [ $# -gt 0 ] || exit 1

    rc=0
    for key in "$@"; do
        if value=$(get_env "$key"); then
            if [ "$names_only" -eq 1 ]; then
                printf '%s\n' "$value"
            else
                printf '%s=%s\n' "$key" "$value"
            fi
        else
            rc=1
        fi
    done
    exit "$rc"
fi

if command -v flock >/dev/null 2>&1; then
    exec 9>"/tmp/fw_setenv.lock" || exit 1
    flock 9 || exit 1
fi

case "${1:-}" in
    -s|--script)
        [ $# -eq 2 ] || exit 1
        batch=$2
        [ -r "$batch" ] || exit 1
        while IFS= read -r line || [ -n "$line" ]; do
            clean=${line%"$CR"}
            case "$clean" in
                ''|\#*) continue ;;
            esac
            key=${clean%% *}
            rest=${clean#"$key"}
            rest=${rest# }
            case "$rest" in
                '='*) value=${rest#=} ;;
                *)     value=$rest ;;
            esac
            set_one "$key" "$value" || exit 1
        done < "$batch"
        exit 0
        ;;
    -d|--delete)
        [ $# -eq 2 ] || exit 1
        delete_one "$2"
        exit $?
        ;;
esac

if [ $# -eq 1 ]; then
    delete_one "$1"
elif [ $# -eq 2 ]; then
    set_one "$1" "$2"
else
    exit 1
fi
