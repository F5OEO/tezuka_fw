#!/bin/sh
# Install the fw_printenv/fw_setenv fallback wrapper into a target rootfs.
# The stock binaries are kept as fw_printenv.real / fw_setenv.real.
set -e

TARGET_DIR=$1
BOARD_DIR=${2:-$(dirname "$0")}
SYSBIN="${TARGET_DIR}/usr/sbin"

[ -n "${TARGET_DIR}" ] || exit 1

if [ ! -e "${SYSBIN}/fw_printenv" ] && [ ! -e "${SYSBIN}/fw_printenv.real" ]; then
    exit 0
fi

if [ -e "${SYSBIN}/fw_printenv" ] && \
   ! grep -q '^# TEZUKA_FW_ENV_FALLBACK' "${SYSBIN}/fw_printenv" 2>/dev/null; then
    mv "${SYSBIN}/fw_printenv" "${SYSBIN}/fw_printenv.real"
fi

install -m 0755 "${BOARD_DIR}/fw_printenv-fallback.sh" "${SYSBIN}/fw_printenv"
ln -sf fw_printenv "${SYSBIN}/fw_setenv"
rm -f "${SYSBIN}/fw_setenv.real"

# The stock fw_printenv binary selects its mode from argv[0].  Keep the real
# binary under basenames the tool expects so the QSPI path still runs the
# original printenv and setenv modes.
LIBEXEC="${TARGET_DIR}/usr/libexec/tezuka-fwenv"
install -d "${LIBEXEC}"
ln -sf ../../sbin/fw_printenv.real "${LIBEXEC}/fw_printenv"
ln -sf fw_printenv "${LIBEXEC}/fw_setenv"
