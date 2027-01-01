################################################################################
#
# gnuradio4-control-plane
#
################################################################################

# Pinned to the gnuradio4 maint-4.0 manifest (RC3 component pin).
GNURADIO4_CONTROL_PLANE_VERSION = 4cee265ae9b4ad8fe53ea495b1cf79267c95bbbd
GNURADIO4_CONTROL_PLANE_SITE = $(call github,gnuradio,gnuradio4-control-plane,$(GNURADIO4_CONTROL_PLANE_VERSION))
GNURADIO4_CONTROL_PLANE_LICENSE = MIT
GNURADIO4_CONTROL_PLANE_LICENSE_FILES = LICENSE
GNURADIO4_CONTROL_PLANE_INSTALL_STAGING = YES
GNURADIO4_CONTROL_PLANE_SUPPORTS_IN_SOURCE_BUILD = NO

# boost supplies Beast (header only) and json-for-modern-cpp is nlohmann/json.
# zlib is find_package(ZLIB REQUIRED); openssl and brotli become REQUIRED
# pkg-config lookups on the branch taken when cpp-httplib is found through
# its .pc file rather than a CMake package config.
GNURADIO4_CONTROL_PLANE_DEPENDENCIES = \
	host-pkgconf \
	gnuradio4-blocks \
	boost \
	json-for-modern-cpp \
	cpp-httplib \
	zlib \
	openssl \
	brotli

# Optional, and a build-order dependency rather than a link one: the Studio
# sink plugin installs itself into staging's plugins directory, which the
# images step below globs. Without this the glob could run first and the SD
# tree would silently lack the gr::studio::* blocks.
ifeq ($(BR2_PACKAGE_GNURADIO4_STUDIO_BLOCKS),y)
GNURADIO4_CONTROL_PLANE_DEPENDENCIES += gnuradio4-studio-blocks
endif

# Boost.Beast aliases beast::string_view to boost::string_view unless
# BOOST_BEAST_USE_STD_STRING_VIEW is defined, while this code expects
# std::string_view (http_server.cpp calls request.target() into one).
# Defining it is Beast's own documented switch and is correct for any Boost
# version. It has to extend CMAKE_CXX_FLAGS rather than use
# CMAKE_CXX_FLAGS_INIT, because Buildroot's toolchainfile.cmake already seeds
# CMAKE_CXX_FLAGS into the cache, which makes the _INIT form a no-op.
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

GNURADIO4_CONTROL_PLANE_CONF_OPTS = \
	-DENABLE_TESTING=OFF \
	-DGR4CP_ENABLE_GR4_CATALOG=ON \
	-DWARNINGS_AS_ERRORS=OFF \
	-DUSE_CCACHE=OFF \
	-DCMAKE_CXX_FLAGS="$(TARGET_CXXFLAGS) -DBOOST_BEAST_USE_STD_STRING_VIEW -DGR_CACHE_LINE_SIZE=64"

# Nothing goes into the rootfs. The rootfs is a cpio.xz ramdisk unpacked
# whole into RAM at every boot, and GR4 is about 75 MB stripped with the
# Studio sinks - roughly three quarters of the current rootfs, all of it
# resident. So the runtime files are installed as IMAGES (BINARIES_DIR) and
# postimage-sd.sh copies the gr4/ directory onto the SD card's FAT partition,
# which overlay_tezuka's S20fat-mount mounts at /boot. This is the mechanism
# package/sdroxide already uses for the same reason.
#
# This package assembles the whole chain's runtime files, not just its own,
# because it is last in the dependency order and the earlier packages install
# to staging only.
#
# Only shared objects and the two executables are taken; the static archives
# and headers in staging are development artifacts. Stripping is done here
# because Buildroot only strips what it installs into the rootfs, and these
# files never go there. The libraries have no versioned SONAME symlinks,
# which matters: the destination is FAT and cannot store a symlink.
GNURADIO4_CONTROL_PLANE_INSTALL_TARGET = NO
GNURADIO4_CONTROL_PLANE_INSTALL_IMAGES = YES

GNURADIO4_CONTROL_PLANE_SD_LIBS = \
	libgr4cp_core.so \
	libgr4cp_cli.so \
	libgnuradio-plugin.so \
	libgnuradio-blocklib-core.so

# brotli is the one library gr4cp_server needs that a stock rootfs for these
# boards does not already carry (openssl, zlib, libstdc++ and the rest are
# all present). Bundling it here keeps the SD-card tree self-contained, so it
# runs on firmware built before this package existed without a reflash --
# which is the whole point of not putting GR4 in the rootfs.
#
# cp -L is required, not cosmetic: these are SONAME symlink chains
# (libbrotlicommon.so.1 -> libbrotlicommon.so.1.2.0) and the destination is
# FAT, which cannot store a symlink. The real object has to carry the .so.1
# name the dynamic loader asks for.
GNURADIO4_CONTROL_PLANE_SD_SYSLIBS = \
	libbrotlicommon.so.1 \
	libbrotlidec.so.1 \
	libbrotlienc.so.1

define GNURADIO4_CONTROL_PLANE_INSTALL_IMAGES_CMDS
	rm -rf $(BINARIES_DIR)/gr4
	mkdir -p $(BINARIES_DIR)/gr4/bin $(BINARIES_DIR)/gr4/lib/gnuradio-4/plugins
	for b in gr4cp_server gr4cp-cli; do \
		cp -L $(STAGING_DIR)/usr/bin/$$b $(BINARIES_DIR)/gr4/bin/$$b; \
	done
	for l in $(GNURADIO4_CONTROL_PLANE_SD_LIBS); do \
		cp -L $(STAGING_DIR)/usr/lib/$$l $(BINARIES_DIR)/gr4/lib/$$l; \
	done
	for l in $(GNURADIO4_CONTROL_PLANE_SD_SYSLIBS); do \
		cp -L $(STAGING_DIR)/usr/lib/$$l $(BINARIES_DIR)/gr4/lib/$$l; \
	done
	cp -L $(STAGING_DIR)/usr/lib/gnuradio-4/plugins/*.so \
		$(BINARIES_DIR)/gr4/lib/gnuradio-4/plugins/
	$(TARGET_STRIP) --strip-unneeded $(BINARIES_DIR)/gr4/bin/* \
		$(BINARIES_DIR)/gr4/lib/*.so* \
		$(BINARIES_DIR)/gr4/lib/gnuradio-4/plugins/*.so
	chmod 0755 $(BINARIES_DIR)/gr4/bin/* $(BINARIES_DIR)/gr4/lib/*.so* \
		$(BINARIES_DIR)/gr4/lib/gnuradio-4/plugins/*.so
	$(INSTALL) -D -m 0755 $(GNURADIO4_CONTROL_PLANE_PKGDIR)/gr4-env.sh \
		$(BINARIES_DIR)/gr4/gr4-env.sh
	$(INSTALL) -d $(BINARIES_DIR)/gr4/examples
	$(INSTALL) -m 0644 $(GNURADIO4_CONTROL_PLANE_PKGDIR)/examples/*.yaml \
		$(BINARIES_DIR)/gr4/examples/
	$(INSTALL) -m 0755 $(GNURADIO4_CONTROL_PLANE_PKGDIR)/examples/*.sh \
		$(BINARIES_DIR)/gr4/examples/
endef

$(eval $(cmake-package))
