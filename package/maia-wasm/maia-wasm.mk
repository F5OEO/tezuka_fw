################################################################################
#
# maia-wasm
#
################################################################################

# Sources in app/maia (imported from F5OEO/maia-sdr with their history).
# The whole app/maia tree is the source dir, because maia-wasm uses
# ../maia-httpd/maia-json.
MAIA_WASM_VERSION = local
MAIA_WASM_SITE_METHOD = local
MAIA_WASM_SITE = $(BR2_EXTERNAL_PLUTOSDR_PATH)/app/maia
MAIA_WASM_LICENSE = MIT or Apache-2.0
MAIA_WASM_LICENSE_FILES = maia-wasm/LICENSE-MIT maia-wasm/LICENSE-APACHE
MAIA_WASM_DEPENDENCIES = host-rustc rust-wasm wasm-pack

define MAIA_WASM_BUILD_CMDS
	cd $(@D)/maia-wasm && \
	PATH="$(HOST_DIR)/bin:$$PATH" \
	$(HOST_DIR)/bin/cargo generate-lockfile && \
	PATH="$(HOST_DIR)/bin:$$PATH" \
	$(HOST_DIR)/bin/wasm-pack build --target web
endef

define MAIA_WASM_INSTALL_TARGET_CMDS
	mkdir -p $(TARGET_DIR)/root/waterfall/pkg
	cp -r $(@D)/maia-wasm/pkg/* $(TARGET_DIR)/root/waterfall/pkg/
	cp -r $(@D)/maia-wasm/assets/* $(TARGET_DIR)/root/waterfall/
endef

$(eval $(generic-package))
