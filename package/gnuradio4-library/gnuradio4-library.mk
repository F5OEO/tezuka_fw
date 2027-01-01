################################################################################
#
# gnuradio4-library
#
################################################################################

# Pinned to the gnuradio4 maint-4.0 manifest (RC3 component pin).
GNURADIO4_LIBRARY_VERSION = 15d1dbe1f86e9b3834bfe4210039ac55620f1a60
GNURADIO4_LIBRARY_SITE = $(call github,gnuradio,gnuradio4-library,$(GNURADIO4_LIBRARY_VERSION))
GNURADIO4_LIBRARY_LICENSE = MIT
GNURADIO4_LIBRARY_LICENSE_FILES = LICENSE
GNURADIO4_LIBRARY_INSTALL_STAGING = YES
# Nothing goes into the rootfs: that rootfs is a cpio.xz ramdisk unpacked
# whole into RAM at boot, and GR4 is about 75 MB stripped. The runtime
# files are assembled into BINARIES_DIR by gnuradio4-control-plane and
# land on the SD card's FAT partition instead - same approach as
# package/sdroxide. Staging still gets everything, for the other
# packages in the chain to build against.
GNURADIO4_LIBRARY_INSTALL_TARGET = NO
GNURADIO4_LIBRARY_SUPPORTS_IN_SOURCE_BUILD = NO

# It repeats core's ut and cpp-httplib lookups rather than inheriting them,
# and core does not install vir headers when GR_USE_FETCHCONTENT_DEPS=OFF.
GNURADIO4_LIBRARY_DEPENDENCIES = \
	host-pkgconf \
	gnuradio4-core \
	cpp-httplib \
	vir-simd \
	boost-ext-ut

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

GNURADIO4_LIBRARY_CONF_OPTS = \
	-DCMAKE_CXX_FLAGS="$(TARGET_CXXFLAGS) -DGR_CACHE_LINE_SIZE=64" \
	-DENABLE_TESTING=OFF \
	-DGR_USE_FETCHCONTENT_DEPS=OFF \
	-DWARNINGS_AS_ERRORS=OFF \
	-DUSE_CCACHE=OFF

$(eval $(cmake-package))
