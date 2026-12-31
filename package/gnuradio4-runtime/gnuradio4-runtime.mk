################################################################################
#
# gnuradio4-runtime
#
################################################################################

# Nothing is downloaded: the package installs files kept here.
GNURADIO4_RUNTIME_SOURCE =
GNURADIO4_RUNTIME_VERSION = 1
GNURADIO4_RUNTIME_LICENSE = MIT

# nginx is a build-order dependency, not a link one: it makes this package's
# target install run after nginx's, so the nginx.conf below replaces the one
# nginx ships.
GNURADIO4_RUNTIME_DEPENDENCIES = nginx

# Only the config and the init script are small enough for the ramdisk.
define GNURADIO4_RUNTIME_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0644 $(GNURADIO4_RUNTIME_PKGDIR)/nginx.conf \
		$(TARGET_DIR)/etc/nginx/nginx.conf
	$(INSTALL) -D -m 0644 $(GNURADIO4_RUNTIME_PKGDIR)/studio-locations.conf \
		$(TARGET_DIR)/etc/nginx/gr4-studio-locations.conf
	$(INSTALL) -D -m 0644 $(GNURADIO4_RUNTIME_PKGDIR)/studio-tls.conf \
		$(TARGET_DIR)/etc/nginx/gr4-studio-tls.conf
	$(INSTALL) -D -m 0755 $(GNURADIO4_RUNTIME_PKGDIR)/S67gr4studio \
		$(TARGET_DIR)/etc/init.d/S67gr4studio
endef

ifeq ($(BR2_PACKAGE_GNURADIO4_PREBUILT),y)

ifeq ($(BR2_PACKAGE_GNURADIO4_CONTROL_PLANE)$(BR2_PACKAGE_GNURADIO4_STUDIO_WEB),)
else
$(error BR2_PACKAGE_GNURADIO4_PREBUILT is set: disable gnuradio4-control-plane and gnuradio4-studio-web, which would install the same gr4/ and gr4-web/)
endif

GNURADIO4_RUNTIME_PREBUILT_DIR = $(call qstrip,$(BR2_PACKAGE_GNURADIO4_PREBUILT_DIR))

# Same destination as the packages that compile them, so postimage-sd.sh
# copies them onto the FAT partition either way. A missing tree fails the
# build here rather than giving an SD card without GR4.
GNURADIO4_RUNTIME_INSTALL_IMAGES = YES
define GNURADIO4_RUNTIME_INSTALL_IMAGES_CMDS
	for d in gr4 gr4-web; do \
		if [ ! -d "$(GNURADIO4_RUNTIME_PREBUILT_DIR)/$$d" ]; then \
			echo "gnuradio4-runtime: no $$d/ in '$(GNURADIO4_RUNTIME_PREBUILT_DIR)'" >&2; \
			exit 1; \
		fi; \
		rm -rf $(BINARIES_DIR)/$$d; \
		cp -a "$(GNURADIO4_RUNTIME_PREBUILT_DIR)/$$d" $(BINARIES_DIR)/$$d; \
	done
endef

endif

$(eval $(generic-package))
