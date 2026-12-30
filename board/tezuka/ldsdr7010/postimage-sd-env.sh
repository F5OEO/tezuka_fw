#!/bin/sh
# LDSDR 7010 rev2.1 has no QSPI. The U-Boot environment lives in uboot.env
# on the FAT partition of the SD card (CONFIG_ENV_IS_IN_FAT in U-Boot,
# /etc/fw_env.config in Linux), so saveenv and fw_setenv keep their values
# across reboots.
#
# This hook runs after postimage-sd.sh and before postimage-zip.sh:
# - add the board defaults to the environment: mode=2r2t (adi_config_rf_mode
#   turns an unset mode into 1r1t and strips adi,2rx-2tx-mode-enable from the
#   Linux device tree) and the fixed MAC;
# - build sdimg/uboot.env from it with mkenvimage;
# - replace sdimg/uEnv.txt, a full copy of the default environment, with a
#   file that only holds user overrides. preboot imports uEnv.txt after
#   uboot.env is loaded, so a full copy would undo every saved value.
set -e

BIN_DIR="$1"
SDIMGDIR="$BIN_DIR/sdimg"
ENVTXT="$BIN_DIR/uboot-env.txt"

if [ ! -f "$ENVTXT" ]; then
	echo "ERROR: $ENVTXT not found (made by prepost-image.sh)" >&2
	exit 1
fi

grep -q '^mode=' "$ENVTXT" || printf '\nmode=2r2t\n' >> "$ENVTXT"
grep -q '^ethaddr=' "$ENVTXT" || printf 'ethaddr=02:4c:44:53:44:52\n' >> "$ENVTXT"

"$HOST_DIR/bin/mkenvimage" -s 0x20000 -o "$SDIMGDIR/uboot.env" "$ENVTXT"

cat > "$SDIMGDIR/uEnv.txt" <<'UENV'
# Optional U-Boot overrides, imported at each SD boot after uboot.env.
# The environment itself is in uboot.env: change it with fw_setenv in Linux
# or setenv + saveenv at the U-Boot prompt.
# A name=value line added here wins over uboot.env at every boot, but only
# in U-Boot: fw_printenv in Linux still shows the uboot.env value.
# Example, to use another MAC address:
#ethaddr=02:4c:44:53:44:53
UENV
