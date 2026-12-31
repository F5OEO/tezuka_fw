################################################################################
#
# cpp-httplib-cmake
#
################################################################################

# Nothing is downloaded: the package only writes two files into staging.
CPP_HTTPLIB_CMAKE_SOURCE =
CPP_HTTPLIB_CMAKE_VERSION = $(CPP_HTTPLIB_VERSION)
CPP_HTTPLIB_CMAKE_LICENSE = MIT
CPP_HTTPLIB_CMAKE_INSTALL_STAGING = YES
CPP_HTTPLIB_CMAKE_INSTALL_TARGET = NO
CPP_HTTPLIB_CMAKE_DEPENDENCIES = cpp-httplib openssl zlib brotli

# Buildroot builds cpp-httplib with meson, which installs cpp-httplib.pc but no
# CMake package, while GR4 main finds it with find_package(httplib CONFIG
# REQUIRED) and links httplib::httplib. The config links what the RC3 control
# plane linked through pkg-config (OpenSSL, zlib, Brotli), and like the .pc
# defines no CPPHTTPLIB_*_SUPPORT macro, so the headers compile as they did.
define CPP_HTTPLIB_CMAKE_INSTALL_STAGING_CMDS
	$(INSTALL) -D -m 0644 $(CPP_HTTPLIB_CMAKE_PKGDIR)/httplibConfig.cmake \
		$(STAGING_DIR)/usr/lib/cmake/httplib/httplibConfig.cmake
	sed 's/@VERSION@/$(CPP_HTTPLIB_VERSION)/' \
		$(CPP_HTTPLIB_CMAKE_PKGDIR)/httplibConfigVersion.cmake.in \
		> $(STAGING_DIR)/usr/lib/cmake/httplib/httplibConfigVersion.cmake
endef

$(eval $(generic-package))
