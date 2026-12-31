################################################################################
#
# gnuradio4-core
#
################################################################################

# GR4 main, at the commit the gnuradio4 superbuild's "complete stack" CI built
# and passed on 2026-12-30 (run 52675294932); the components are pinned as one
# set, see doc/gr4-upstream-patches.md.
GNURADIO4_CORE_VERSION = e36cabd2314c855380676c876ebcbd128233bd0e
GNURADIO4_CORE_SITE = $(call github,gnuradio,gnuradio4-core,$(GNURADIO4_CORE_VERSION))
GNURADIO4_CORE_LICENSE = MIT
GNURADIO4_CORE_LICENSE_FILES = LICENSE
GNURADIO4_CORE_INSTALL_STAGING = YES
# Nothing goes into the rootfs: that rootfs is a cpio.xz ramdisk unpacked
# whole into RAM at boot, and GR4 is about 75 MB stripped. The runtime
# files are assembled into BINARIES_DIR by gnuradio4-control-plane and
# land on the SD card's FAT partition instead - same approach as
# package/sdroxide. Staging still gets everything, for the other
# packages in the chain to build against.
GNURADIO4_CORE_INSTALL_TARGET = NO
GNURADIO4_CORE_SUPPORTS_IN_SOURCE_BUILD = NO

# Since main, core fetches nothing: every dependency is a CMake package found
# with find_package(... CONFIG), which is how gnuradio4-deps installs them.
# magic_enum and vir-simd are required; Boost.UT and cpp-httplib only with
# ENABLE_TESTING.
GNURADIO4_CORE_DEPENDENCIES = \
	host-pkgconf \
	host-python3 \
	vir-simd \
	magic-enum

# USE_MOLD_LINKER defaults to ON upstream and falls back to lld; both would be
# host linkers here. ENABLE_TESTING also gates the Boost.UT test targets and
# ENABLE_EXAMPLES builds target binaries nothing on the board needs.
# gr::kCacheLine is the alignment, and therefore the layout, of public types
# such as gr::Sequence and the claim strategies, and the default alignment of
# gr::allocator::Aligned. Left empty, GR_CACHE_LINE_SIZE resolves to
# std::hardware_destructive_interference_size, which this armv7 toolchain
# reports as 32 while every tested host is 64, and SimdFFT::transform()
# hard-requires 64-byte alignment: it throws "input is not 64-bytes aligned"
# out of fft.hpp, which terminates the whole gr4cp_server process. Since main
# the value is a compile definition on core's gnuradio-meta interface and in
# gnuradio4.pc, so every consumer gets it from core: it is set here only.

GNURADIO4_CORE_CONF_OPTS = \
	-DGR_CACHE_LINE_SIZE=64 \
	-DENABLE_TESTING=OFF \
	-DENABLE_EXAMPLES=OFF \
	-DWARNINGS_AS_ERRORS=OFF \
	-DUSE_CCACHE=OFF \
	-DUSE_MOLD_LINKER=OFF \
	-DGR_BUILD_PARALLEL_LEVEL=$(PARALLEL_JOBS)

ifeq ($(BR2_PACKAGE_GNURADIO4_CORE_TOOLS),y)
GNURADIO4_CORE_CONF_OPTS += -DENABLE_TOOLS=ON
else
GNURADIO4_CORE_CONF_OPTS += -DENABLE_TOOLS=OFF
endif

$(eval $(cmake-package))
