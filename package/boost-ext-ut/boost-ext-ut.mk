################################################################################
#
# boost-ext-ut
#
################################################################################

# Pinned to the same revision gnuradio4-core fetches when
# GR_USE_FETCHCONTENT_DEPS=ON, so an offline build matches an online one.
BOOST_EXT_UT_VERSION = 53e17f25119598c6458d30351b260193096ba67e
BOOST_EXT_UT_SITE = $(call github,boost-ext,ut,$(BOOST_EXT_UT_VERSION))
BOOST_EXT_UT_LICENSE = BSL-1.0
BOOST_EXT_UT_LICENSE_FILES = LICENSE.md
BOOST_EXT_UT_INSTALL_STAGING = YES
BOOST_EXT_UT_INSTALL_TARGET = NO

# Single header. gnuradio4-core, -library and -blocks each look for it with
# find_package(ut CONFIG) and then fall back to find_path(boost/ut.hpp); the
# fallback is what this satisfies. Required even with ENABLE_TESTING=OFF,
# because the lookup is not gated on it.
define BOOST_EXT_UT_INSTALL_STAGING_CMDS
	$(INSTALL) -D -m 0644 $(@D)/include/boost/ut.hpp \
		$(STAGING_DIR)/usr/include/boost/ut.hpp
endef

$(eval $(generic-package))
