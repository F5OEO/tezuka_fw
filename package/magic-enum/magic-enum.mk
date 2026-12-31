################################################################################
#
# magic-enum
#
################################################################################

# v0.9.3 is commit e1ea11a, the revision gnuradio4-deps builds for GR4.
MAGIC_ENUM_VERSION = v0.9.3
MAGIC_ENUM_SITE = $(call github,Neargye,magic_enum,$(MAGIC_ENUM_VERSION))
MAGIC_ENUM_LICENSE = MIT
MAGIC_ENUM_LICENSE_FILES = LICENSE
MAGIC_ENUM_INSTALL_STAGING = YES
MAGIC_ENUM_INSTALL_TARGET = NO

# MAGIC_ENUM_OPT_INSTALL defaults to ON only for a top-level project, which a
# Buildroot build is, but the three are spelled out as gnuradio4-deps does.
MAGIC_ENUM_CONF_OPTS = \
	-DMAGIC_ENUM_OPT_INSTALL=ON \
	-DMAGIC_ENUM_OPT_BUILD_TESTS=OFF \
	-DMAGIC_ENUM_OPT_BUILD_EXAMPLES=OFF

$(eval $(cmake-package))
