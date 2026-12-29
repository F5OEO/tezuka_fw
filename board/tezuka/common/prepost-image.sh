#!/bin/sh
set -e
COMMON_DIR="$(dirname "$0")"
BIN_DIR="$1"
# Args from BR2_ROOTFS_POST_IMAGE_SCRIPT_ARG in board config file
BOARD_DIR="$2"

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
# ── Shared: kernel, bitstream, U-Boot env ────────────────────────────────────
# These artifacts are consumed by both the flash (.frm/.dfu) and SD paths.

# Extract raw kernel from zImage and compress with lzma
LINUX_VERSION=$(sed -n 's/^BR2_LINUX_KERNEL_VERSION="\(.*\)"$/\1/p' "$BR2_CONFIG")
KBUILD_DIR="$BUILD_DIR/linux-${LINUX_VERSION}"
KBUILD_IMAGE="$KBUILD_DIR/arch/arm/boot/Image"
if [ -f "$KBUILD_IMAGE" ] && ! grep -q '^CONFIG_KERNEL_GZIP=y' "$KBUILD_DIR/.config"; then
    # Kernel not gzip compressed (fishball_mini_7020 sets BR2_LINUX_KERNEL_LZMA):
    # its zImage holds no gzip stream, so take the Image of the kernel build.
    cp "$KBUILD_IMAGE" "$BIN_DIR/Image"
else
    skip=$(LC_ALL=C grep -a -b -o -P '\x1f\x8b\x08' "$BIN_DIR/zImage" | head -1 | cut -d: -f1)
    if [ -z "$skip" ]; then
        echo "ERROR: no gzip stream found in $BIN_DIR/zImage" >&2
        exit 1
    fi
    # The zImage goes on after the compressed kernel, so a good extraction ends
    # with gunzip exit status 2 and "trailing garbage ignored". Accept exactly
    # that; any other failure (wrong offset, truncated or corrupt stream) would
    # otherwise leave a short Image that still passes the size guard below.
    gunzip_rc=0
    dd if="$BIN_DIR/zImage" bs=1 skip="$skip" | gunzip > "$BIN_DIR/Image" 2> "$BIN_DIR/Image.gunzip.log" || gunzip_rc=$?
    if [ "$gunzip_rc" -ne 0 ] && \
       ! { [ "$gunzip_rc" -eq 2 ] && grep -q "trailing garbage ignored" "$BIN_DIR/Image.gunzip.log"; }; then
        echo "ERROR: extracting the kernel from zImage failed (gunzip exit $gunzip_rc):" >&2
        cat "$BIN_DIR/Image.gunzip.log" >&2
        exit 1
    fi
    rm -f "$BIN_DIR/Image.gunzip.log"
    if [ ! -s "$BIN_DIR/Image" ]; then
        echo "ERROR: kernel Image extracted from zImage is empty" >&2
        exit 1
    fi
    # Where the kernel build left its own uncompressed Image, the extracted one
    # must be identical to it.
    # Only the configured kernel: a linux-* directory left by an earlier version
    # would make the comparison fail.
    if [ -f "$KBUILD_IMAGE" ] && ! cmp -s "$KBUILD_IMAGE" "$BIN_DIR/Image"; then
        echo "ERROR: kernel Image extracted from zImage differs from $KBUILD_IMAGE" >&2
        exit 1
    fi
fi

# Guard against the zImage self-decompression corruption from issue #450:
# every board's flash FIT (plutomaia.its) loads the kernel at 0x8000 and
# ships it as a self-extracting zImage (compression="none"). On real
# hardware this corrupts scattered bytes starting at Image-file offset
# 0xE88000 (phys 0x8000 + 0xE88000 = 0xE90000) on every boot, once the
# uncompressed kernel grows past it -- confirmed independent of bootloader
# version. This does not affect Image.lzma / the SD uImage path, which
# U-Boot decompresses itself.
KERNEL_CORRUPT_OFFSET=$((0xE88000))   # 15237120 bytes / ~14.53 MiB
KERNEL_WARN_MARGIN=$((512 * 1024))    # heads-up 512 KiB before the cliff
IMAGE_SIZE=$(wc -c < "$BIN_DIR/Image")
# Boards whose plutomaia.its already ships Image.lzma/compression=lzma
# (see PR #449) let U-Boot do the decompression instead of the kernel's
# own self-extracting zImage stub, so this offset never applies to them.
# Boards with no plutomaia.its at all (e.g. pciesdr7010) never generate a
# flash FIT in the first place -- SD boot uses the uImage path, which
# U-Boot also decompresses itself -- so the corruption guard is moot there.
if [ ! -f "$BOARD_DIR/plutomaia.its" ] || grep -q '"lzma"' "$BOARD_DIR/plutomaia.its" 2>/dev/null; then
    :
elif [ "$IMAGE_SIZE" -ge "$KERNEL_CORRUPT_OFFSET" ]; then
    echo "ERROR: kernel Image is $IMAGE_SIZE bytes, at or past the known" >&2
    echo "       zImage self-decompression corruption offset 0xE88000" >&2
    echo "       (~14.53 MiB, see issue #450). Any board booting this" >&2
    echo "       kernel from flash via plutomaia.its WILL corrupt .rodata" >&2
    echo "       at boot (wrong FIR/gain/RSSI/temperature, no rates below" >&2
    echo "       2.083 MSPS). Trim the kernel or switch that board's FIT" >&2
    echo "       to Image.lzma/compression=lzma (see PR #449)." >&2
    exit 1
elif [ "$IMAGE_SIZE" -ge "$((KERNEL_CORRUPT_OFFSET - KERNEL_WARN_MARGIN))" ]; then
    echo "WARNING: kernel Image is $IMAGE_SIZE bytes, within $(( (KERNEL_CORRUPT_OFFSET - IMAGE_SIZE) / 1024 )) KiB of the zImage self-decompression corruption offset (issue #450)."
fi

lzma -z -k -f "$BIN_DIR/Image"

# Convert FPGA bitstream to raw binary
echo "img : {$BIN_DIR/system_top.bit }" > "$BIN_DIR/system.bif"
"$BOOTGEN" -image "$BIN_DIR/system.bif" -process_bitstream bin -arch zynq -w -o i "$BIN_DIR/system_top.bit.bin"

# Prepare FSBL + U-Boot ELF (reused by boot.img and BOOT.bin)
cp "$BOARD_DIR/bitstream/fsbl.elf" "$BIN_DIR"
cp "$BIN_DIR/u-boot" "$BIN_DIR/u-boot.elf"

# Generate U-Boot environment binary
FW_VERSION=$(cd "$COMMON_DIR" && git describe --abbrev=4 --always --tags)
FIT_SIZE="${4:-$(grep "^fit_size=" "$BOARD_DIR/uboot-env.txt" 2>/dev/null | cut -d= -f2)}"
: "${FIT_SIZE:=0x1E00000}"
sed -e "s/#BUILD#/${FW_VERSION}/g" \
    -e "s/^fit_size=.*/fit_size=${FIT_SIZE}/" \
    "$COMMON_DIR/uboot-env.txt" > "$BIN_DIR/uboot-env.txt"
"$HOST_DIR/bin/mkenvimage" -s 0x20000 -o "$BIN_DIR/uboot-env.bin" "$BIN_DIR/uboot-env.txt"

QSPIDIR="$BIN_DIR/flash"
mkdir -p "$QSPIDIR"

SDIMGDIR="$BIN_DIR/sdimg"
mkdir -p "$SDIMGDIR"

JTAGDIR="$QSPIDIR/jtag"
mkdir -p "$JTAGDIR"