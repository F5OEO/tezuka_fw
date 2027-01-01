#!/bin/sh
set -e

COMMON_DIR="$(dirname "$0")"
BIN_DIR="$1"
# Args from BR2_ROOTFS_POST_IMAGE_SCRIPT_ARG in board config file
BOARD_DIR="$2"
DTB_NAME="$3"

# Buildroot's host-bootgen (xilinx_v2025.2) may be broken.
# Test it, fall back to system bootgen if needed.
BOOTGEN="$HOST_DIR/bin/bootgen"
if ! "$BOOTGEN" -help >/dev/null 2>&1; then
    if [ -x /usr/bin/bootgen ]; then
        BOOTGEN=/usr/bin/bootgen
        echo "WARNING: host-bootgen is broken, using /usr/bin/bootgen"
    else
        echo "ERROR: host-bootgen is broken and no system bootgen found."
        echo "Install bootgen-xlnx: sudo apt-get install bootgen-xlnx"
        exit 1
    fi
fi

# ── SD card ───────────────────────────────────────────────────────────────────
# BOOT.bin: FSBL + U-Boot only (no bitstream — U-Boot programs the FPGA at
# runtime via `fpga load` from system_top.bin on the FAT partition, see
# fpgaload_mmc/sdboot_ram in uboot-env.txt).
# Kernel and rootfs are separate files loaded by U-Boot from the FAT partition.
# Requires: fsbl.elf, u-boot.elf, system_top.bit.bin, Image.lzma
# (produced by postimage-qspi.sh when called via post-image.sh)

SDIMGDIR="$BIN_DIR/sdimg"


echo "generating BOOT.bin"
echo "img : {[bootloader] $BIN_DIR/fsbl.elf $BIN_DIR/u-boot.elf}" > "$SDIMGDIR/boot.bif"
"$BOOTGEN" -image "$SDIMGDIR/boot.bif" -w -o i "$SDIMGDIR/BOOT.bin"

if [ -e "$BOARD_DIR/bitstream/overclock/" ]; then
    mkdir -p "$SDIMGDIR/overclock"
    for filename in "$BOARD_DIR/bitstream/overclock/"*.elf; do
        echo "img : {[bootloader] $filename $BIN_DIR/u-boot.elf}" > "$SDIMGDIR/boot.bif"
        NAME=$(basename -- "$filename" .elf)
        "$BOOTGEN" -image "$SDIMGDIR/boot.bif" -w -o i "$SDIMGDIR/overclock/BOOT_${NAME}"
    done
fi

rm "$SDIMGDIR/boot.bif"

cp "$BIN_DIR/system_top.bit.bin" "$SDIMGDIR/system_top.bin"

# Every .xsa in the board's bitstream/ folder also gets its own <name>_top.bin,
# named after the project directory that produced it (tezuka.xsa -> tezuka_top.bin,
# orf.xsa -> orf_top.bin, ...) - maia-sdr's per-project Makefile now names its
# install output that way instead of always "tezuka.xsa", so a board's bitstream/
# can carry more than one candidate bitstream side by side. system_top.bin above is
# untouched and stays what U-Boot's $bitstream_image env var defaults to; these are
# additional and selected manually with `setenv bitstream_image <name>_top.bin` at
# the U-Boot prompt, so no boot-script change is needed to use one.
for xsa in "$BOARD_DIR/bitstream/"*.xsa; do
    [ -e "$xsa" ] || continue
    NAME=$(basename -- "$xsa" .xsa)
    # Extract straight to $NAME.bit via stdout, not via a fixed system_top.bit
    # intermediate then a rename - a .xsa named system_top.xsa (one board's bitstream/
    # folder carries a stale one) would rename that file onto itself and abort under
    # set -e (mv exits 1 for "same file").
    unzip -p "$xsa" system_top.bit > "$BIN_DIR/$NAME.bit"
    echo "img : {$BIN_DIR/$NAME.bit }" > "$BIN_DIR/$NAME.bif"
    "$BOOTGEN" -image "$BIN_DIR/$NAME.bif" -process_bitstream bin -arch zynq -w -o i "$BIN_DIR/$NAME.bit.bin"
    cp "$BIN_DIR/$NAME.bit.bin" "$SDIMGDIR/${NAME}_top.bin"
    rm -f "$BIN_DIR/$NAME.bif" "$BIN_DIR/$NAME.bit" "$BIN_DIR/$NAME.bit.bin"
done

# uboot does not decompress the ramdisk — kernel handles it
mkimage -A arm -T ramdisk -C none -d "$BIN_DIR/rootfs.cpio.xz" "$SDIMGDIR/uramdisk.image.xz"
mkimage -A arm -O linux -T kernel -C lzma -a 0x8000 -e 0x8000 \
	-n "Linux kernel" -d "$BIN_DIR/Image.lzma" "$SDIMGDIR/uImage"

cp "$BIN_DIR/$DTB_NAME" "$SDIMGDIR/devicetree.dtb"
cp "$BIN_DIR/uboot-env.txt" "$SDIMGDIR/uEnv.txt"

# sdroxide (package/sdroxide): too large for the ramdisk rootfs, so it's built
# as an image (BINARIES_DIR) instead of a target install -- see sdroxide.mk.
# Copied here onto the SD card's FAT partition itself, which
# overlay_tezuka's S20fat-mount mounts at /boot at runtime; only present when
# BR2_PACKAGE_SDROXIDE is enabled for this board. sdroxide-web/ (the browser
# client's wasm bundle, JS glue and index.html) goes alongside it the same
# way, for the same reason.
if [ -e "$BIN_DIR/sdroxide" ]; then
    cp "$BIN_DIR/sdroxide" "$SDIMGDIR/sdroxide"
fi
if [ -d "$BIN_DIR/sdroxide-web" ]; then
    rm -rf "$SDIMGDIR/sdroxide-web"
    cp -a "$BIN_DIR/sdroxide-web" "$SDIMGDIR/sdroxide-web"
fi

# gnuradio4 (package/gnuradio4-*): same reasoning as sdroxide above -- about
# 75 MB stripped, which this ramdisk rootfs would have to hold in RAM, so the
# packages install to BINARIES_DIR instead of the target and the whole gr4/
# tree is copied onto the FAT partition here. On the running board it is
# /boot/gr4; source /boot/gr4/gr4-env.sh to put its bin/ on PATH and point
# the loader and the block plugin search at it. Only present when the board
# has gnuradio4-runtime: compiled by gnuradio4-control-plane, or copied
# prebuilt by gnuradio4-runtime (GNURADIO4_PREBUILT, which the CI uses).
if [ -d "$BIN_DIR/gr4" ]; then
    rm -rf "$SDIMGDIR/gr4"
    cp -a "$BIN_DIR/gr4" "$SDIMGDIR/gr4"
fi

# gnuradio4-studio-web: the Studio browser bundle (architecture independent
# static files, about 1.5 MB). Same SD-card treatment as gr4/ above; nginx in
# the rootfs serves it from /boot/gr4-web and proxies /api to gr4cp_server.
if [ -d "$BIN_DIR/gr4-web" ]; then
    rm -rf "$SDIMGDIR/gr4-web"
    cp -a "$BIN_DIR/gr4-web" "$SDIMGDIR/gr4-web"
fi


