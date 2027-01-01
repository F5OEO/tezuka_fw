################################################################################
#
# gnuradio4-studio-blocks
#
################################################################################

# Same maint-4.0 Studio pin as package/gnuradio4-studio-web, which is what the
# gnuradio4 superbuild manifest pins for this release. The sinks and the
# frontend that plots them come out of one repository and must match.
GNURADIO4_STUDIO_BLOCKS_VERSION = 006923a25f031e7c7cbae634ecaca4c5c75e3280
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
# openssl is OpenSSL::Crypto and cpp-httplib is found through its .pc file;
# blocks/studio/CMakeLists.txt requires both off Emscripten.
GNURADIO4_STUDIO_BLOCKS_DEPENDENCIES = \
	host-pkgconf \
	host-python3 \
	gnuradio4-blocks \
	cpp-httplib \
	openssl

# -D_GLIBCXX_USE_TBB_PAR_BACKEND=0 is carried over from the superbuild
# manifest, which passes it for this module and no other: libstdc++ otherwise
# routes the parallel algorithms these headers use through TBB, which is not
# available here. It has to extend CMAKE_CXX_FLAGS rather than use the
# CMAKE_CXX_FLAGS_INIT form the manifest uses, because Buildroot's
# toolchainfile.cmake already seeds CMAKE_CXX_FLAGS into the cache, which
# makes the _INIT form a no-op - the same reason noted in
# gnuradio4-control-plane.mk.
#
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

GNURADIO4_STUDIO_BLOCKS_CONF_OPTS = \
	-DENABLE_TESTING=OFF \
	-DUSE_CCACHE=OFF \
	-DCMAKE_CXX_FLAGS="$(TARGET_CXXFLAGS) -D_GLIBCXX_USE_TBB_PAR_BACKEND=0 -DGR_CACHE_LINE_SIZE=64"

# blocks/cmake/PluginHelpers.cmake installs the plugin into plain libdir, not
# into libdir/gnuradio-4/plugins where every other GR4 block plugin lands.
# Upstream gets away with it because the superbuild's activate.sh puts both
# directories on GNURADIO4_PLUGIN_DIRECTORIES; the gr4-env.sh shipped for the
# board names only the plugins directory, and gnuradio4-control-plane
# assembles the SD tree by globbing it. Moving it there in staging is what
# makes both of those find it, with no change to either.
define GNURADIO4_STUDIO_BLOCKS_RELOCATE_PLUGIN
	$(INSTALL) -D -m 0755 \
		$(STAGING_DIR)/usr/lib/libGr4StudioBlocksPlugin.so \
		$(STAGING_DIR)/usr/lib/gnuradio-4/plugins/libGr4StudioBlocksPlugin.so
	rm -f $(STAGING_DIR)/usr/lib/libGr4StudioBlocksPlugin.so
endef

GNURADIO4_STUDIO_BLOCKS_POST_INSTALL_STAGING_HOOKS += GNURADIO4_STUDIO_BLOCKS_RELOCATE_PLUGIN

$(eval $(cmake-package))
