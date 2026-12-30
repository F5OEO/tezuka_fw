################################################################################
#
# libiio - pinned to v1.0.0 (overrides Buildroot built-in libiio v0.26)
#
# Buildroot's built-in package/libiio/libiio.mk is removed by
# patches/buildroot/0006-libiio-drop-builtin-mk-for-external-override.patch
# (applied by getbuildroot.sh); its Config.in still provides the options.
#
# ABI / SDK layout:
#   staging include/iio.h is a verbatim copy of the v0.26 public header
#   (package/libiio/iio-compat.h), and the -liio linker symlink resolves to
#   the v0.26 compat shared library libiio.so.0. Old-API code compiles and
#   links unchanged against this shim.
#   The 1.0 API lives in <iio/iio.h> and libiio.so.1. New-API code must
#   include <iio/iio.h> and link libiio.so.1 explicitly (for example
#   -l:libiio.so.1 or the full sysroot path).
#   Never mix <iio.h> and <iio/iio.h> in one translation unit: both use the
#   __IIO_H__ include guard, so the second include is silently dropped.
#
################################################################################

LIBIIO_VERSION = 1.0.0
LIBIIO_SITE = $(call github,analogdevicesinc,libiio,v$(LIBIIO_VERSION))
LIBIIO_INSTALL_STAGING = YES
LIBIIO_LICENSE = LGPL-2.1+ GPL-2.0+ MIT
LIBIIO_LICENSE_FILES = COPYING.txt COPYING_GPL.txt COPYING_MIT.txt
LIBIIO_DEPENDENCIES = host-patchelf

LIBIIO_CONF_OPTS = -DENABLE_IPV6=ON \
	-DWITH_LOCAL_BACKEND=$(if $(BR2_PACKAGE_LIBIIO_LOCAL_BACKEND),ON,OFF) \
	-DWITH_NETWORK_BACKEND=$(if $(BR2_PACKAGE_LIBIIO_NETWORK_BACKEND),ON,OFF) \
	-DINSTALL_UDEV_RULE=$(if $(BR2_PACKAGE_HAS_UDEV),ON,OFF) \
	-DWITH_TESTS=$(if $(BR2_PACKAGE_LIBIIO_TESTS),ON,OFF) \
	-DWITH_DOC=OFF \
	-DWITH_ZSTD=$(if $(BR2_PACKAGE_ZSTD),ON,OFF) \
	-DWITH_MODULES=OFF \
	-DWITH_IIOD_V0_COMPAT=ON \
	-DLIBIIO_COMPAT=ON

ifeq ($(BR2_TOOLCHAIN_HAS_THREADS),y)
LIBIIO_CONF_OPTS += -DNO_THREADS=OFF
else
LIBIIO_CONF_OPTS += -DNO_THREADS=ON
endif

ifeq ($(BR2_PACKAGE_LIBIIO_XML_BACKEND),y)
LIBIIO_DEPENDENCIES += libxml2
LIBIIO_CONF_OPTS += -DWITH_XML_BACKEND=ON
else
LIBIIO_CONF_OPTS += -DWITH_XML_BACKEND=OFF
endif

ifeq ($(BR2_PACKAGE_LIBIIO_USB_BACKEND),y)
LIBIIO_DEPENDENCIES += libusb
LIBIIO_CONF_OPTS += -DWITH_USB_BACKEND=ON
else
LIBIIO_CONF_OPTS += -DWITH_USB_BACKEND=OFF
endif

ifeq ($(BR2_PACKAGE_LIBIIO_SERIAL_BACKEND),y)
LIBIIO_DEPENDENCIES += libserialport
LIBIIO_CONF_OPTS += -DWITH_SERIAL_BACKEND=ON
else
LIBIIO_CONF_OPTS += -DWITH_SERIAL_BACKEND=OFF
endif

ifeq ($(BR2_PACKAGE_ZSTD),y)
LIBIIO_DEPENDENCIES += zstd
endif

ifeq ($(BR2_PACKAGE_LIBIIO_IIOD),y)
LIBIIO_DEPENDENCIES += host-flex host-bison
LIBIIO_CONF_OPTS += -DWITH_IIOD=ON
else
LIBIIO_CONF_OPTS += -DWITH_IIOD=OFF
endif

ifeq ($(BR2_PACKAGE_LIBIIO_IIOD_USBD),y)
LIBIIO_DEPENDENCIES += libaio
LIBIIO_CONF_OPTS += -DWITH_IIOD_USBD=ON
else
LIBIIO_CONF_OPTS += -DWITH_IIOD_USBD=OFF
endif

ifeq ($(BR2_PACKAGE_LIBAIO),y)
LIBIIO_DEPENDENCIES += libaio
LIBIIO_CONF_OPTS += -DWITH_AIO=ON
else
LIBIIO_CONF_OPTS += -DWITH_AIO=OFF
endif

ifeq ($(BR2_PACKAGE_AVAHI_LIBAVAHI_CLIENT),y)
LIBIIO_DEPENDENCIES += avahi
LIBIIO_CONF_OPTS += -DHAVE_DNS_SD=ON
else
LIBIIO_CONF_OPTS += -DHAVE_DNS_SD=OFF
endif

ifeq ($(BR2_PACKAGE_LIBIIO_BINDINGS_CSHARP),y)
define LIBIIO_INSTALL_CSHARP_BINDINGS_TO_TARGET
	$(HOST_DIR)/bin/gacutil -root $(TARGET_DIR)/usr/lib -i \
		$(TARGET_DIR)/usr/lib/cli/libiio-sharp-$(LIBIIO_VERSION)/libiio-sharp.dll
endef
define LIBIIO_INSTALL_CSHARP_BINDINGS_TO_STAGING
	$(HOST_DIR)/bin/gacutil -root $(STAGING_DIR)/usr/lib -i \
		$(STAGING_DIR)/usr/lib/cli/libiio-sharp-$(LIBIIO_VERSION)/libiio-sharp.dll
endef
LIBIIO_POST_INSTALL_TARGET_HOOKS += LIBIIO_INSTALL_CSHARP_BINDINGS_TO_TARGET
LIBIIO_POST_INSTALL_STAGING_HOOKS += LIBIIO_INSTALL_CSHARP_BINDINGS_TO_STAGING
LIBIIO_DEPENDENCIES += mono
LIBIIO_CONF_OPTS += -DCSHARP_BINDINGS=ON
else
LIBIIO_CONF_OPTS += -DCSHARP_BINDINGS=OFF
endif

# libiio 1.0 CMake hard-fails at configure time when libzstd is missing
# (WITH_ZSTD=OFF) and either a client backend (USB/network/serial, which
# sets IIOD_CLIENT) is enabled, or IIOD async I/O (WITH_AIO, driven here by
# BR2_PACKAGE_LIBAIO) is enabled. Fail early with a clear message instead of
# a cryptic CMake SEND_ERROR.
LIBIIO_NEEDS_ZSTD =
ifneq ($(BR2_PACKAGE_LIBIIO_USB_BACKEND)$(BR2_PACKAGE_LIBIIO_NETWORK_BACKEND)$(BR2_PACKAGE_LIBIIO_SERIAL_BACKEND),)
LIBIIO_NEEDS_ZSTD = y
endif
ifeq ($(BR2_PACKAGE_LIBIIO_IIOD)$(BR2_PACKAGE_LIBAIO),yy)
LIBIIO_NEEDS_ZSTD = y
endif
ifeq ($(BR2_PACKAGE_ZSTD),)
ifneq ($(LIBIIO_NEEDS_ZSTD),)
$(error libiio 1.0: BR2_PACKAGE_ZSTD=y is required when IIOD with USB/network/serial/AIO backends is enabled)
endif
endif

$(eval $(cmake-package))

# libiio 1.0 moved headers to include/iio/ subdir. Create compat symlinks
# so downstream packages using find_path(iio.h) or #include <iio.h> work.
# iio.h uses the v0.26 compat header so old API callers (soapyplutosdr) compile
# against the old declarations and link against libiio.so.0 (compat layer).
#
# Upstream builds iio-compat with NO_SONAME ON (and SUFFIX .so.0), so the
# compat library has no DT_SONAME and old-API executables would record an
# unversioned DT_NEEDED libiio.so (the dev symlink) instead. Set SONAME
# libiio.so.0 on the compat library in staging and target so consumers get
# DT_NEEDED libiio.so.0 and no dev symlink needs to ship in the image.
define LIBIIO_CREATE_COMPAT_SYMLINKS
	cp $(BR2_EXTERNAL_PLUTOSDR_PATH)/package/libiio/iio-compat.h \
		$(STAGING_DIR)/usr/include/iio.h
	ln -sf iio/iio-debug.h $(STAGING_DIR)/usr/include/iio-debug.h
	ln -sf iio/iio-lock.h $(STAGING_DIR)/usr/include/iio-lock.h
	ln -sf iio/iiod-client.h $(STAGING_DIR)/usr/include/iiod-client.h
	ln -sf iio/iio-backend.h $(STAGING_DIR)/usr/include/iio-backend.h
	$(HOST_DIR)/bin/patchelf --set-soname libiio.so.0 \
		$(STAGING_DIR)/usr/lib/libiio.so.0
	# Both main and compat libs have OUTPUT_NAME=iio but different
	# SOVERSIONs (1 vs 0). CMake's libiio.so symlink points to
	# libiio.so.1 (new API) which lacks old symbols. Fix: make the
	# linker symlink point to the compat library (libiio.so.0) which
	# exports all old symbols and forwards to libiio.so.1 at runtime.
	rm -f $(STAGING_DIR)/usr/lib/libiio.so
	ln -sf libiio.so.0 $(STAGING_DIR)/usr/lib/libiio.so
endef

LIBIIO_POST_INSTALL_STAGING_HOOKS += LIBIIO_CREATE_COMPAT_SYMLINKS

# Same SONAME fix for target, and drop the dev symlink so the image carries
# no unversioned libiio.so (all consumers resolve libiio.so.0 or .so.1).
define LIBIIO_FIX_TARGET_LINKER_SYMLINK
	$(HOST_DIR)/bin/patchelf --set-soname libiio.so.0 \
		$(TARGET_DIR)/usr/lib/libiio.so.0
	rm -f $(TARGET_DIR)/usr/lib/libiio.so
endef

LIBIIO_POST_INSTALL_TARGET_HOOKS += LIBIIO_FIX_TARGET_LINKER_SYMLINK

# libiio 1.0 replaced iio_readdev and iio_writedev with iio_rwdev
# (iio_rwdev -w writes). Install wrappers under the old names so existing
# scripts keep working.
ifeq ($(BR2_PACKAGE_LIBIIO_TESTS),y)
define LIBIIO_INSTALL_RWDEV_WRAPPERS
	$(INSTALL) -D -m 0755 $(LIBIIO_PKGDIR)/utils/iio_readdev \
		$(TARGET_DIR)/usr/bin/iio_readdev
	$(INSTALL) -D -m 0755 $(LIBIIO_PKGDIR)/utils/iio_writedev \
		$(TARGET_DIR)/usr/bin/iio_writedev
endef
LIBIIO_POST_INSTALL_TARGET_HOOKS += LIBIIO_INSTALL_RWDEV_WRAPPERS
endif
