################################################################################
#
# gnuradio4-studio-blocks
#
################################################################################

# Same Studio pin as package/gnuradio4-studio-web, from the tested set of
# gnuradio4-core.mk. The sinks and the frontend that plots them come out of
# one repository and must match.
GNURADIO4_STUDIO_BLOCKS_VERSION = 58d52bdf97851a708cf92f8e3aeceb40d28d3cd2
GNURADIO4_STUDIO_BLOCKS_SITE = $(call github,gnuradio,gnuradio4-studio,$(GNURADIO4_STUDIO_BLOCKS_VERSION))
GNURADIO4_STUDIO_BLOCKS_LICENSE = MIT
GNURADIO4_STUDIO_BLOCKS_LICENSE_FILES = LICENSE

# The C++ blocks are a self-contained CMake project in blocks/, separate from
# the npm frontend at the repository root. The superbuild manifest declares the
# same thing as SOURCE_SUBDIR blocks.
GNURADIO4_STUDIO_BLOCKS_SUBDIR = blocks

GNURADIO4_STUDIO_BLOCKS_INSTALL_STAGING = YES
GNURADIO4_STUDIO_BLOCKS_SUPPORTS_IN_SOURCE_BUILD = NO

# Nothing goes into the rootfs, for the same reason as the rest of GR4: that
# rootfs is a cpio.xz ramdisk unpacked whole into RAM at boot. The plugin
# reaches the SD card through gnuradio4-control-plane, which assembles the
# gr4/ tree in BINARIES_DIR - see the staging hook below.
GNURADIO4_STUDIO_BLOCKS_INSTALL_TARGET = NO

# host-python3 drives the block registration generator that GnuRadioBlockLib
# installs (parse_registrations.py), which runs on the build host.
# openssl is OpenSSL::Crypto and cpp-httplib is httplib::httplib, from
# cpp-httplib-cmake; blocks/studio/CMakeLists.txt requires both off
# Emscripten. gnuradio4Library, which it also finds, is installed by
# gnuradio4-blocks since main.
GNURADIO4_STUDIO_BLOCKS_DEPENDENCIES = \
	host-pkgconf \
	host-python3 \
	gnuradio4-blocks \
	cpp-httplib-cmake \
	openssl

# The superbuild manifest passes -D_GLIBCXX_USE_TBB_PAR_BACKEND=0 for this
# module, and RC3 needed it here too; since main core's gnuradio-options
# interface defines it whenever ENABLE_TBB is off, and GR_CACHE_LINE_SIZE=64
# comes from core's package the same way (see gnuradio4-core.mk). Neither is
# set here any more.
#
# Since main the plugin installs itself into lib/gnuradio-4/plugins
# (GR4_STUDIO_PLUGIN_INSTALL_DIR), where gnuradio4-control-plane globs the
# plugins for the SD tree: the relocation hook RC3 needed is gone.
GNURADIO4_STUDIO_BLOCKS_CONF_OPTS = \
	-DENABLE_TESTING=OFF \
	-DUSE_CCACHE=OFF

$(eval $(cmake-package))
