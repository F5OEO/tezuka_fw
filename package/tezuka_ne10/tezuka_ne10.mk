################################################################################
#
# ne10
#
################################################################################

TEZUKA_NE10_VERSION = 8cb22b11cdbdd4d24a6be942d22e45805f114af1
TEZUKA_NE10_SITE = $(call github,jamse101,Ne10,$(TEZUKA_NE10_VERSION))
TEZUKA_NE10_LICENSE = BSD-3-Clause or Apache-2.0
TEZUKA_NE10_LICENSE_FILES = doc/LICENSE
TEZUKA_NE10_INSTALL_STAGING = YES

TEZUKA_NE10_CONF_OPTS = \
	-DGNULINUX_PLATFORM=ON \
	-DNE10_BUILD_EXAMPLES=OFF \
	-DNE10_BUILD_UNIT_TEST=OFF \
	-DNE10_LINUX_TARGET_ARCH=$(if $(BR2_aarch64),aarch64,armv7)

ifeq ($(BR2_INSTALL_LIBSTDCPP),y)
TEZUKA_NE10_CONF_OPTS += -DNE10_ENABLE_DSP=ON
else
TEZUKA_NE10_CONF_OPTS += -DNE10_ENABLE_DSP=OFF
endif

ifeq ($(BR2_STATIC_LIBS),)
TEZUKA_NE10_CONF_OPTS += \
	-DNE10_BUILD_SHARED=ON
endif

# The package does not have any install target, so have to provide
# INSTALL_STAGING_CMDS and INSTALL_TARGET_CMDS.

ifeq ($(BR2_STATIC_LIBS),)
define TEZUKA_NE10_INSTALL_STAGING_SHARED_LIB
	cp -dpf $(@D)/modules/libNE10*.so* $(STAGING_DIR)/usr/lib/
endef
endif

define TEZUKA_NE10_INSTALL_STAGING_CMDS
	cp -dpf $(@D)/inc/NE10*h $(STAGING_DIR)/usr/include/
#	cp -dpf $(@D)/modules/libNE10.a $(STAGING_DIR)/usr/lib/
	$(NE10_INSTALL_STAGING_SHARED_LIB)
endef

ifeq ($(BR2_STATIC_LIBS),)
define TEZUKA_NE10_INSTALL_TARGET_CMDS
	cp -dpf $(@D)/modules/libNE10*.so* $(TARGET_DIR)/usr/lib/
endef
endif

$(eval $(cmake-package))
