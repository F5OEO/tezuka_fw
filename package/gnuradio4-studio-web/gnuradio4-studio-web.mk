################################################################################
#
# gnuradio4-studio-web
#
################################################################################

# Same maint-4.0 Studio pin the gnuradio4 superbuild manifest uses, so the
# frontend matches the API of the gnuradio4-control-plane pin shipped here.
GNURADIO4_STUDIO_WEB_VERSION = 006923a25f031e7c7cbae634ecaca4c5c75e3280
GNURADIO4_STUDIO_WEB_SITE = $(call github,gnuradio,gnuradio4-studio,$(GNURADIO4_STUDIO_WEB_VERSION))
GNURADIO4_STUDIO_WEB_LICENSE = MIT
GNURADIO4_STUDIO_WEB_LICENSE_FILES = LICENSE

# host-nodejs is virtual here and resolves to host-nodejs-bin, a prebuilt
# download, so this costs no V8 compile. nginx is a build-order dependency,
# not a link one: it makes this package's target install run after nginx's,
# so the nginx.conf below replaces the one nginx ships.
GNURADIO4_STUDIO_WEB_DEPENDENCIES = host-nodejs nginx

# The bundle is plain HTML/JS/CSS - there is no native code in it and nothing
# architecture specific, so it is built with the host toolchain and simply
# copied to the target. Deliberately no TARGET_CONFIGURE_OPTS and no cross CC:
# esbuild and node-gyp would try to cross-compile and fail.
#
# ELECTRON_SKIP_BINARY_DOWNLOAD: electron 35.6.0 is a devDependency of the
# desktop build and npm ci would otherwise fetch its ~100 MB runtime, which a
# web-only build never uses.
#
# npm_config_cache: npm defaults to ~/.npm on the build host's home, which on
# this machine is the nearly full system disk.
GNURADIO4_STUDIO_WEB_NPM_ENV = \
	PATH=$(HOST_DIR)/bin:$$PATH \
	npm_config_cache=$(@D)/.npm-cache \
	ELECTRON_SKIP_BINARY_DOWNLOAD=1

define GNURADIO4_STUDIO_WEB_BUILD_CMDS
	cd $(@D) && $(GNURADIO4_STUDIO_WEB_NPM_ENV) npm ci
	cd $(@D) && $(GNURADIO4_STUDIO_WEB_NPM_ENV) npm run build:web
endef

# dist/ goes to the SD card, not the rootfs: the rootfs is a cpio.xz ramdisk
# held in RAM, and this sits next to the gr4/ tree that is already there for
# the same reason. postimage-sd.sh copies it to the FAT partition, where
# S20fat-mount makes it /boot/gr4-web - which is nginx's root below.
GNURADIO4_STUDIO_WEB_INSTALL_IMAGES = YES

# fm-player.html is ours, not Vite's, so it has to be copied in after the
# bundle -- `rm -rf` above would otherwise delete it on every rebuild. The
# anchor appended to index.html is the only way to reach it from Studio: the
# bundle is a built artifact we do not patch, and a link in <body> is inert
# for the React app, which mounts into #root.
define GNURADIO4_STUDIO_WEB_INSTALL_IMAGES_CMDS
	rm -rf $(BINARIES_DIR)/gr4-web
	mkdir -p $(BINARIES_DIR)/gr4-web
	cp -aL $(@D)/dist/. $(BINARIES_DIR)/gr4-web/
	$(INSTALL) -m 0644 $(GNURADIO4_STUDIO_WEB_PKGDIR)/fm-player.html \
		$(BINARIES_DIR)/gr4-web/fm-player.html
	sed -i 's|<div id="root"></div>|<div id="root"></div>\n    <a href="/fm-player.html" \
style="position:fixed;right:12px;bottom:10px;z-index:9999;font:12px ui-sans-serif,system-ui,sans-serif;\
padding:6px 12px;border-radius:7px;border:1px solid #2b3550;background:#172036cc;color:#7ee8a0;\
text-decoration:none">Spectrum + audio monitor</a>|' \
		$(BINARIES_DIR)/gr4-web/index.html
endef

# Only the config and the init script are small enough for the ramdisk.
define GNURADIO4_STUDIO_WEB_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0644 $(GNURADIO4_STUDIO_WEB_PKGDIR)/nginx.conf \
		$(TARGET_DIR)/etc/nginx/nginx.conf
	$(INSTALL) -D -m 0644 $(GNURADIO4_STUDIO_WEB_PKGDIR)/studio-locations.conf \
		$(TARGET_DIR)/etc/nginx/gr4-studio-locations.conf
	$(INSTALL) -D -m 0644 $(GNURADIO4_STUDIO_WEB_PKGDIR)/studio-tls.conf \
		$(TARGET_DIR)/etc/nginx/gr4-studio-tls.conf
	$(INSTALL) -D -m 0755 $(GNURADIO4_STUDIO_WEB_PKGDIR)/S67gr4studio \
		$(TARGET_DIR)/etc/init.d/S67gr4studio
endef

$(eval $(generic-package))
