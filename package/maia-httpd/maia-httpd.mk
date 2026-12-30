################################################################################
#
# maia-httpd
#
################################################################################

# Sources in app/maia (imported from F5OEO/maia-sdr with their history).
# The whole app/maia tree is the source dir, because maia-wasm uses
# ../maia-httpd/maia-json; the build runs in maia-httpd/.
MAIA_HTTPD_VERSION = local
MAIA_HTTPD_SITE_METHOD = local
MAIA_HTTPD_SITE = $(BR2_EXTERNAL_PLUTOSDR_PATH)/app/maia
MAIA_HTTPD_LICENSE = MIT or Apache-2.0
MAIA_HTTPD_LICENSE_FILES = maia-httpd/LICENSE-MIT maia-httpd/LICENSE-APACHE
MAIA_HTTPD_DEPENDENCIES = host-openssl host-rustc

# Use Buildroot's $(TARGET_CROSS) which expands to $(HOST_DIR)/bin/<prefix>-
# and adapts per toolchain: arm-none-linux-gnueabihf- for Arm GNU, or
# arm-linux- for Bootlin, or arm-buildroot-linux-gnueabihf- for internal.
# Cargo's OPENBLAS_CC / linker config need a full absolute path, not just
# the prefix, hence the gcc/gfortran suffix here.
MAIA_HTTPD_TOOLCHAIN_GCC = $(TARGET_CROSS)gcc
MAIA_HTTPD_TOOLCHAIN_GFORTRAN = $(TARGET_CROSS)gfortran



define MAIA_HTTPD_BUILD_CMDS
	cd $(@D)/maia-httpd && \
	PATH="$(HOST_DIR)/bin:$$PATH" \
	OPENSSL_DIR="$(HOST_DIR)" \
	OPENBLAS_TARGET=armv7 \
	OPENBLAS_HOSTCC=gcc \
	BINDGEN_EXTRA_CLANG_ARGS_armv7_unknown_linux_gnueabihf="--sysroot=$(HOST_DIR)/arm-buildroot-linux-gnueabihf/sysroot" \
	OPENBLAS_CC="$(MAIA_HTTPD_TOOLCHAIN_GCC)" \
	OPENBLAS_FC="$(MAIA_HTTPD_TOOLCHAIN_GFORTRAN)" \
	cargo build --release --target armv7-unknown-linux-gnueabihf \
		--config "target.armv7-unknown-linux-gnueabihf.linker=\"$(MAIA_HTTPD_TOOLCHAIN_GCC)\""
endef

define MAIA_HTTPD_INSTALL_TARGET_CMDS
	xz -f -k $(@D)/maia-httpd/target/armv7-unknown-linux-gnueabihf/release/maia-httpd
	$(INSTALL) -D \
		$(@D)/maia-httpd/target/armv7-unknown-linux-gnueabihf/release/maia-httpd.xz \
		$(TARGET_DIR)/usr/bin/
endef

$(eval $(generic-package))
