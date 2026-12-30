#!/bin/sh
# LDSDR 7010 rev2.1 is a 2R2T board.  The shared U-Boot environment does not
# set "mode", and adi_config_rf_mode turns an unset/unknown value into 1r1t,
# which strips adi,2rx-2tx-mode-enable from the Linux device tree before
# boot.  Append the board default to the SD environment after
# postimage-sd.sh has copied it and before postimage-zip.sh packs the zip.
set -e

BIN_DIR="$1"

for envfile in "$BIN_DIR/uboot-env.txt" "$BIN_DIR/sdimg/uEnv.txt"; do
    if [ -f "$envfile" ]; then
        if ! grep -q '^mode=' "$envfile"; then
            printf '\nmode=2r2t\n' >> "$envfile"
        fi
        if ! grep -q '^ethaddr=' "$envfile"; then
            printf 'ethaddr=02:4c:44:53:44:52\n' >> "$envfile"
        fi
    fi
done
