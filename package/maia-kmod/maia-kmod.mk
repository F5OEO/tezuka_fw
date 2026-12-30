################################################################################
#
# MaiaKmod
#
################################################################################

# Sources in app/maia/maia-kmod (imported from F5OEO/maia-sdr with
# their history, same content as upstream maia-sdr tag v0.12.0 plus the
# tezuka fixes committed there). Upstream commit 6f997c69 (2026-03-25,
# "maia-kmod: fix kernel 6.4+ and 6.11+ API compatibility") does the same
# as our kernel 6.4 fix: drop one of them if upstream changes are merged.
MAIA_KMOD_VERSION = local
MAIA_KMOD_SITE_METHOD = local
MAIA_KMOD_SITE = $(BR2_EXTERNAL_PLUTOSDR_PATH)/app/maia
MAIA_KMOD_LICENSE = GPL-2.0
MAIA_KMOD_LICENSE_FILES = maia-kmod/LICENSE
MAIA_KMOD_MODULE_SUBDIRS = maia-kmod
MAIA_KMOD_MODULE_DEPENDENCIES = linux
MAIA_KMOD_MODULE_MAKE_OPTS = KVERSION=$(LINUX_VERSION_PROBED)
#MAIA_KMOD_MAKE_OPTS=KBUILD_MODPOST_WARN=1 ---> TO BE INSPECTED
define MAIA_KMOD_MODULE_BUILD_CMDS
	$(MAKE) -C $(@D) $(LINUX_MAKE_FLAGS) M=$(@D) KERNELDIR=$(LINUX_DIR)
endef

$(eval $(kernel-module))
$(eval $(generic-package))