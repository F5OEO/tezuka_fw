#!/bin/sh
# Change the Zynq-7000 CPU clock from Linux by writing the SLCR clock registers.
# Runs ON THE TARGET (needs busybox devmem, root). Not persistent: lost at reboot.
#
#   zynq_overclock.sh              show the current ARM PLL / CPU clock
#   zynq_overclock.sh <cpu_mhz>    set the CPU clock, e.g. 800, 667, 333, 200
#   zynq_overclock.sh bypass       bypass the PLL: CPU runs from the PS_CLK oscillator
#                                  (same as giving the oscillator frequency, e.g. 33)
#
# Env: PS_CLK_MHZ  PS_CLK input (default: from the device tree, else 33.333333)
#      PLL_CFG     ARM_PLL_CFG value to write (default: from UG585 Table 25-6)
#      FORCE=1     allow the PLL above 1800 MHz, up to 2200 MHz
#
# PLL range (DS187): 780 MHz min, max 1600 (-1), 1800 (-2), 2000 (-3).
#
# The kernel is not told about the change and its timers run from the CPU clock:
# system time drifts by the ratio new clock / boot clock.
#
# Registers (UG585):
#   0xF8000008 SLCR_UNLOCK  (0xDF0D). Linux unlocks the SLCR once at boot and relies on
#                           it staying unlocked (reboot, clk drivers): never lock it here.
#   0xF8000100 ARM_PLL_CTRL [0] RESET [1] PWRDWN [4] BYPASS_FORCE [18:12] FDIV
#   0xF800010C PLL_STATUS   [0] ARM_PLL_LOCK
#   0xF8000110 ARM_PLL_CFG  [7:4] PLL_RES [11:8] PLL_CP [21:12] LOCK_CNT
#   0xF8000120 ARM_CLK_CTRL [5:4] SRCSEL [13:8] DIVISOR (1 and 3 illegal with the PLL)
#   0xF80001C4 CLK_621_TRUE [0] CPU_1x = CPU/6 if set, else CPU/4

SLCR_UNLOCK=0xF8000008
PLL_CTRL=0xF8000100
PLL_STATUS=0xF800010C
PLL_CFG_REG=0xF8000110
CLK_CTRL=0xF8000120
CLK_621=0xF80001C4

die() { echo "$*" >&2; exit 1; }
rd()  { devmem "$1" 32; }
wr()  { devmem "$1" 32 "$(printf '0x%08X' "$2")"; }

[ "$(id -u)" = 0 ] || die "run as root"
command -v devmem >/dev/null || die "devmem not found"

# PS_CLK in kHz
if [ -n "$PS_CLK_MHZ" ]; then
    REF=$(awk -v m="$PS_CLK_MHZ" 'BEGIN{printf "%d", m*1000+0.5}')
else
    REF=33333
    f=$(find /proc/device-tree/ -name ps-clk-frequency 2>/dev/null | head -n 1)
    if [ -n "$f" ]; then
        hz=$(hexdump -v -e '1/1 "%02x"' "$f")
        [ "${#hz}" -eq 8 ] && REF=$(( (0x$hz + 500) / 1000 ))
    fi
fi
[ "$REF" -ge 30000 ] && [ "$REF" -le 60000 ] || die "PS_CLK $REF kHz out of range (30-60 MHz)"

read_state() {
    CTRL=$(rd $PLL_CTRL); CFG=$(rd $PLL_CFG_REG); CLK=$(rd $CLK_CTRL)
    [ -n "$CTRL" ] && [ -n "$CFG" ] && [ -n "$CLK" ] || die "cannot read the SLCR"
    FDIV=$(( (CTRL >> 12) & 0x7F ))
    BYP=$(( (CTRL >> 4) & 1 ))
    DIV=$(( (CLK >> 8) & 0x3F ))
    [ "$DIV" -gt 0 ] || die "unexpected CPU divisor 0"
}

# show <bypass> <fdiv> <divisor>
show() {
    if [ "$1" = 1 ]; then
        echo "ARM PLL bypassed, PS_CLK $(( (REF + 500) / 1000 )) MHz / $3 -> CPU $(( (REF / $3 + 500) / 1000 )) MHz"
    else
        echo "ARM PLL: FDIV=$2 -> $(( (REF * $2 + 500) / 1000 )) MHz / $3 -> CPU $(( (REF * $2 / $3 + 500) / 1000 )) MHz"
    fi
}

# UG585 Table 25-6: required PLL_CP, PLL_RES, LOCK_CNT for each FDIV
pll_cfg() {
    case $1 in
        13) set -- 2 6 750;;    14) set -- 2 6 700;;    15) set -- 2 6 650;;
        16) set -- 2 10 625;;   17) set -- 2 10 575;;   18) set -- 2 10 550;;
        19) set -- 2 10 525;;   20) set -- 2 12 500;;   21) set -- 2 12 475;;
        22) set -- 2 12 450;;   23) set -- 2 12 425;;   24|25) set -- 2 12 400;;
        26) set -- 2 12 375;;   27|28) set -- 2 12 350;; 29|30) set -- 2 12 325;;
        31|32|33) set -- 2 2 300;; 34|35|36) set -- 2 2 275;;
        37|38|39|40) set -- 2 2 250;;
        41|42|43|44|45|46|47) set -- 3 12 250;;
        *) set -- 2 4 250;;     # 48..66
    esac
    echo $(( ($3 << 12) | ($1 << 8) | ($2 << 4) ))
}

set_div() { wr $CLK_CTRL $(( (CLK & ~0x3F00) | ($1 << 8) )); }

# relock <fdiv> <cfg>: the CPU must already be in bypass, and stays in bypass
relock() {
    c=$(( (CTRL & ~0x7F013) | ($1 << 12) | 0x10 ))
    wr $PLL_CFG_REG "$2"
    wr $PLL_CTRL $c
    wr $PLL_CTRL $(( c | 1 ))
    wr $PLL_CTRL $c
    n=0
    while [ $(( $(rd $PLL_STATUS) & 1 )) -eq 0 ]; do    # 60 us worst case
        n=$((n + 1))
        [ $n -lt 200 ] || return 1
    done
}

read_state
if [ $# -eq 0 ]; then
    show "$BYP" "$FDIV" "$DIV"
    exit 0
fi
[ $(( (CLK >> 4) & 2 )) -eq 0 ] || die "CPU clock source is not the ARM PLL, not supported"

# --- choose the new setting: NBYP, NFDIV, NDIV
OSC_MHZ=$(( (REF + 500) / 1000 ))
case $1 in
    bypass) MHZ=$OSC_MHZ;;
    ''|*[!0-9]*|0?*|?????*) die "usage: $0 [<cpu_mhz>|bypass]";;
    *) MHZ=$1;;
esac
[ "$MHZ" -ge "$OSC_MHZ" ] || die "minimum is the oscillator frequency, $OSC_MHZ MHz"

if [ "$MHZ" -eq "$OSC_MHZ" ]; then
    NBYP=1; NFDIV=$FDIV; NDIV=1
else
    MAX=1800000
    [ "${FORCE:-0}" = 1 ] && MAX=2200000
    FMIN=$(( (780000 + REF - 1) / REF ))
    FMAX=$(( MAX / REF ))
    [ $FMAX -le 66 ] || FMAX=66
    NBYP=0; NFDIV=; BEST=
    d=2
    while [ $d -le 62 ]; do
        f=$(( (MHZ * 1000 * d + REF / 2) / REF ))
        if [ $f -ge $FMIN ] && [ $f -le $FMAX ]; then
            e=$(( REF * f / d - MHZ * 1000 ))
            [ $e -ge 0 ] || e=$(( -e ))
            # on equal error keep the current FDIV: no relock needed
            if [ -z "$BEST" ] || [ $e -lt "$BEST" ] ||
               { [ $e -eq "$BEST" ] && [ $f -eq "$FDIV" ]; }; then
                BEST=$e; NFDIV=$f; NDIV=$d
            fi
        fi
        d=$((d + 2))
    done
    if [ -z "$NFDIV" ]; then
        msg="$MHZ MHz is out of range, maximum is $(( (REF * FMAX + 1000) / 2000 )) MHz"
        [ "${FORCE:-0}" = 1 ] || msg="$msg (FORCE=1 to go higher)"
        die "$msg"
    fi
fi

if [ $NBYP = 1 ]; then NEW_KHZ=$REF; else NEW_KHZ=$(( REF * NFDIV / NDIV )); fi
NCFG=$(( ${PLL_CFG:-$(pll_cfg "$NFDIV")} ))
if [ $(( $(rd $CLK_621) & 1 )) -eq 1 ]; then R=6; else R=4; fi

printf 'current: '; show "$BYP" "$FDIV" "$DIV"
printf 'target:  '; show $NBYP "$NFDIV" "$NDIV"
echo "warning: system time will run at the wrong speed until reboot"
if [ $(( NEW_KHZ / R )) -le 60000 ]; then
    echo "warning: CPU_1x will be $(( NEW_KHZ / R / 1000 )) MHz, USB needs more than 60 MHz:" \
         "a USB connection to the board will probably drop (power-cycle to recover)"
fi

# --- switch. Do not let a lost SSH session stop us halfway.
trap '' HUP INT TERM PIPE
wr $SLCR_UNLOCK 0xDF0D

if [ $NBYP = 1 ]; then
    # bypass first: divisor 1 is only legal without the PLL
    wr $PLL_CTRL $(( CTRL | 0x10 ))
    set_div 1
elif [ "$BYP" = 0 ] && [ "$NFDIV" = "$FDIV" ] && [ -z "$PLL_CFG" ]; then
    set_div "$NDIV"                     # same PLL frequency: the divisor is enough
else
    wr $PLL_CTRL $(( CTRL | 0x10 ))
    set_div 2                           # do not crawl in bypass with a large divisor
    if relock "$NFDIV" $NCFG; then
        set_div "$NDIV"                 # before leaving bypass
        wr $PLL_CTRL $(( c & ~0x10 ))
    else
        echo "PLL did not lock, restoring the previous settings" >&2
        if relock "$FDIV" $(( CFG )); then
            set_div "$DIV"
            wr $PLL_CTRL $(( CTRL ))
            die "previous settings restored"
        fi
        die "PLL still not locked: CPU left in bypass on PS_CLK, reboot to recover"
    fi
fi

read_state
printf 'now:     '; show "$BYP" "$FDIV" "$DIV"
[ "$BYP" = $NBYP ] && [ "$DIV" = "$NDIV" ] && [ "$FDIV" = "$NFDIV" ] ||
    die "registers do not match the target"
