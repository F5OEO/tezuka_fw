################################################################################
#
# gnuradio4-core
#
################################################################################

# Pinned to the gnuradio4 maint-4.0 manifest (RC3 component pin).
GNURADIO4_CORE_VERSION = 6c917fa1ea97eba9984aeb4e96dab1d4f37aa786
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

GNURADIO4_CORE_DEPENDENCIES = \
	host-pkgconf \
	host-python3 \
	cpp-httplib \
	vir-simd \
	boost-ext-ut

# GR_USE_FETCHCONTENT_DEPS=OFF keeps the build offline: ut and vir-simd are
# taken from staging rather than cloned by FetchContent during the build.
# cpp-httplib is never fetched on a non-Emscripten target even with that
# option ON, so it is a hard dependency either way.
#
# USE_MOLD_LINKER defaults to ON upstream and falls back to lld; both would be
# host linkers here. ENABLE_TESTING also gates the Boost.UT test targets and
# ENABLE_EXAMPLES builds target binaries nothing on the board needs.
# gr::kCacheLine is the alignment, and therefore the layout, of public types
# such as gr::Tag, gr::Sequence and gr::Block::progress, and the default
# alignment of gr::allocator::Aligned. It resolves to
# std::hardware_destructive_interference_size, which this armv7 toolchain
# reports as 32 while every tested host is 64. Two things break at 32:
# SimdFFT::transform() hard-requires 64-byte alignment and throws
# "input is not 64-bytes aligned" out of fft.hpp, which terminates the whole
# gr4cp_server process; and the value has to be identical in every binary
# that shares those types, which upstream states on the option itself.
# gnuradio4.pc does not carry the define, so pkg-config consumers would
# otherwise silently disagree with the library - hence it is set here for
# every package in the chain, not just the ones that use the CMake package.

GNURADIO4_CORE_CONF_OPTS = \
	-DCMAKE_CXX_FLAGS="$(TARGET_CXXFLAGS) -DGR_CACHE_LINE_SIZE=64" \
	-DGR_CACHE_LINE_SIZE=64 \
	-DENABLE_TESTING=OFF \
	-DENABLE_EXAMPLES=OFF \
	-DGR_USE_FETCHCONTENT_DEPS=OFF \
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
