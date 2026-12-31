#!/bin/sh
# GNU Radio 4 environment for an SD-card install.
#
# GR4 is not in the rootfs (see gnuradio4-control-plane.mk): it lives on the
# SD card's FAT partition, which S20fat-mount mounts at /boot. Nothing in
# gr4cp_server has an RPATH, so the loader needs LD_LIBRARY_PATH, and the
# block plugin path is not compiled in either - only core's command line
# tools carry a built-in default, and the server is not one of them.
#
# Usage:
#   . /boot/gr4/gr4-env.sh
#   gr4cp_server

GR4_ROOT="${GR4_ROOT:-/boot/gr4}"

export LD_LIBRARY_PATH="${GR4_ROOT}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
export GNURADIO4_PLUGIN_DIRECTORIES="${GR4_ROOT}/lib/gnuradio-4/plugins${GNURADIO4_PLUGIN_DIRECTORIES:+:${GNURADIO4_PLUGIN_DIRECTORIES}}"
export PATH="${GR4_ROOT}/bin${PATH:+:${PATH}}"
