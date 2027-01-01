################################################################################
#
# vir-simd
#
################################################################################

VIR_SIMD_VERSION = v0.4.4
VIR_SIMD_SITE = $(call github,mattkretz,vir-simd,$(VIR_SIMD_VERSION))
VIR_SIMD_LICENSE = LGPL-3.0-or-later
VIR_SIMD_LICENSE_FILES = LICENSE
VIR_SIMD_INSTALL_STAGING = YES
VIR_SIMD_INSTALL_TARGET = NO

# Header only. With GR_USE_FETCHCONTENT_DEPS=OFF, gnuradio4-core locates this
# through find_path(vir-simd_SOURCE_DIR vir/simd.h), so the headers only have
# to exist in staging; no CMake package config is involved.
define VIR_SIMD_INSTALL_STAGING_CMDS
	$(INSTALL) -d -m 0755 $(STAGING_DIR)/usr/include/vir
	cp -dpfr $(@D)/vir/. $(STAGING_DIR)/usr/include/vir/
endef

$(eval $(generic-package))
