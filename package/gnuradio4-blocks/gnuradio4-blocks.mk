################################################################################
#
# gnuradio4-blocks
#
################################################################################

# Pinned to the gnuradio4 maint-4.0 manifest (RC3 component pin).
GNURADIO4_BLOCKS_VERSION = 5d20139bc95bc5ef3679e324454460d0807cf949
GNURADIO4_BLOCKS_SITE = $(call github,gnuradio,gnuradio4-blocks,$(GNURADIO4_BLOCKS_VERSION))
GNURADIO4_BLOCKS_LICENSE = MIT
GNURADIO4_BLOCKS_LICENSE_FILES = LICENSE
GNURADIO4_BLOCKS_INSTALL_STAGING = YES
# Nothing goes into the rootfs: that rootfs is a cpio.xz ramdisk unpacked
# whole into RAM at boot, and GR4 is about 75 MB stripped. The runtime
# files are assembled into BINARIES_DIR by gnuradio4-control-plane and
# land on the SD card's FAT partition instead - same approach as
# package/sdroxide. Staging still gets everything, for the other
# packages in the chain to build against.
GNURADIO4_BLOCKS_INSTALL_TARGET = NO
GNURADIO4_BLOCKS_SUPPORTS_IN_SOURCE_BUILD = NO

# host-python3 drives the block registration generator
# (blocklib_generator/parse_registrations.py), which runs on the build host.
GNURADIO4_BLOCKS_DEPENDENCIES = \
	host-pkgconf \
	host-python3 \
	gnuradio4-library \
	cpp-httplib \
	vir-simd \
	boost-ext-ut \
	soapy-sdr

# The SDR family is on: these are AD9361 SDR boards, and soapy-sdr supplies
# usr/share/cmake/SoapySDR/SoapySDRConfig.cmake in staging, which is what
# blocks/sdr/CMakeLists.txt needs. Everything in that directory - SoapySource,
# SoapySink and RTL2832Source - sits inside if(TARGET SoapySDR), so without
# the CMake package the family registers no blocks at all rather than
# degrading gracefully. libSoapySDR is already in the rootfs on these boards.
#
# ZeroMQ and audio stay off: the ZeroMQ family hard-requires a cppzmq CMake
# package or cppzmq.pc (BR2_PACKAGE_CPPZMQ would have to be selected), and
# libsoundio is not packaged in this Buildroot at all.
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

GNURADIO4_BLOCKS_CONF_OPTS = \
	-DCMAKE_CXX_FLAGS="$(TARGET_CXXFLAGS) -DGR_CACHE_LINE_SIZE=64" \
	-DENABLE_TESTING=OFF \
	-DGR_USE_FETCHCONTENT_DEPS=OFF \
	-DWARNINGS_AS_ERRORS=OFF \
	-DUSE_CCACHE=OFF \
	-DGR4_ENABLE_ZEROMQ=OFF \
	-DGR4_ENABLE_SDR=ON \
	-DGR4_ENABLE_AUDIO=OFF

$(eval $(cmake-package))
