################################################################################
#
# vir-simd
#
################################################################################

VIR_SIMD_VERSION = v0.4.4
VIR_SIMD_SITE = $(call github,mattkretz,vir-simd,$(VIR_SIMD_VERSION))
VIR_SIMD_LICENSE = LGPL-3.0-or-later
VIR_SIMD_LICENSE_FILES = LICENSE
VIR_SIMD_INSTALL_STAGING = YES
VIR_SIMD_INSTALL_TARGET = NO

# Header only, but built as a CMake package: GR4 main finds it with
# find_package(vir-simd CONFIG REQUIRED), and vir-simd's own install writes
# lib/cmake/vir-simd/vir-simd-config.cmake. The test targets are
# EXCLUDE_FROM_ALL, so nothing is compiled.
#
# 0001 is upstream's <bit> include fix, the one patch of gnuradio4-deps'
# vir-simd series that is not MSVC specific.

$(eval $(cmake-package))
