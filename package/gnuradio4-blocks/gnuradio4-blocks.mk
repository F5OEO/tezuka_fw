################################################################################
#
# gnuradio4-blocks
#
################################################################################

# GR4 main, pinned as one tested set with gnuradio4-core: see
# gnuradio4-core.mk and doc/gr4-upstream-patches.md.
GNURADIO4_BLOCKS_VERSION = 0dce490a4809d8882b93bf5516d266c1910fe183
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
# Since main the former gnuradio4-library (the algorithms, exprtk and the
# gnuradio4Library CMake package Studio's blocks look for) lives in this
# repository, under library/. magic_enum and vir-simd are found directly, not
# only through core; Boost.UT and cpp-httplib only for tests and examples.
GNURADIO4_BLOCKS_DEPENDENCIES = \
	host-pkgconf \
	host-python3 \
	gnuradio4-core \
	vir-simd \
	magic-enum \
	soapy-sdr

# The SDR family is on: these are AD9361 SDR boards, and soapy-sdr supplies
# usr/share/cmake/SoapySDR/SoapySDRConfig.cmake in staging, which is what
# blocks/sdr/CMakeLists.txt needs. The registration of SoapySource and
# SoapySink (GrSdrBlocks) sits inside if(TARGET SoapySDR), so without the CMake
# package the plugin catalogue has no radio block at all, and a graph cannot
# name one. libSoapySDR is already in the rootfs on these boards.
#
# ZeroMQ and audio stay off: the ZeroMQ family hard-requires a cppzmq CMake
# package or cppzmq.pc (BR2_PACKAGE_CPPZMQ would have to be selected), and
# libsoundio is not packaged in this Buildroot at all. The network family
# (new on main) and the Python block stay off as well, which is their default.
#
# ENABLE_EXAMPLES defaults to ON and the benchmarks it builds need Boost.UT.
# GR_CACHE_LINE_SIZE=64 comes from core's CMake package (gnuradio-meta's
# interface), see gnuradio4-core.mk; it must not be set again here.

GNURADIO4_BLOCKS_CONF_OPTS = \
	-DENABLE_TESTING=OFF \
	-DENABLE_EXAMPLES=OFF \
	-DWARNINGS_AS_ERRORS=OFF \
	-DUSE_CCACHE=OFF \
	-DGR4_ENABLE_ZEROMQ=OFF \
	-DGR4_ENABLE_SDR=ON \
	-DGR4_ENABLE_AUDIO=OFF \
	-DGR4_ENABLE_NETWORK=OFF \
	-DGR4_ENABLE_PYTHON=OFF

$(eval $(cmake-package))
