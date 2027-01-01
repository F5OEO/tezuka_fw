#!/bin/sh
# Print the resolved options a prebuilt gr4/ tree depends on, from a
# Buildroot .config: architecture, toolchain, target and hardening flags,
# and the rootfs libraries gr4/ loads (SoapySDR, OpenSSL, zlib, brotli).
# Their versions come from buildroot.version and the package files, which
# the CI cache key covers. The GR4 packages themselves are left out: a
# board that takes the tree prebuilt does not select them.
#
# The CI builds gr4/ once and compares this output on every board that
# takes it; any difference fails that board's job.
#
# usage: gr4-fingerprint.sh <output>/.config
set -eu
grep -E '^BR2_(ARCH|ENDIAN|NORMALIZED_ARCH|GCC_TARGET_[A-Z]+|cortex_[a-z0-9]+|ARM_[A-Z0-9_]+|BINFMT_[A-Z]+|TOOLCHAIN_[A-Z0-9_]+|OPTIMIZE_[A-Z0-9]+|FORTIFY_SOURCE_[A-Z0-9_]+|SSP_[A-Z_]+|RELRO_[A-Z_]+|PIC_PIE|ENABLE_LTO|ENABLE_DEBUG|DEBUG_[A-Z0-9_]+|STRIP_[a-z]+|STATIC_LIBS|SHARED_LIBS|SHARED_STATIC_LIBS|TARGET_OPTIMIZATION|TARGET_LDFLAGS|PACKAGE_(SOAPY_SDR|OPENSSL|LIBOPENSSL|ZLIB|LIBZLIB|BROTLI)[A-Z0-9_]*)=' "$1" | LC_ALL=C sort
