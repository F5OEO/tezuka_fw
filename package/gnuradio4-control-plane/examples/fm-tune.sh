#!/bin/sh
#
# Retune the autostarted FM receiver.   Usage: fm-tune.sh 101.4
#
# This exists because SoapySource's `frequency` is a vector<double>, and the
# control plane's block-settings endpoint refuses arrays in both directions:
#   POST .../blocks/rx/settings  ->  "settings arrays are not supported"
#   GET  .../blocks/rx/settings  ->  "runtime returned unsupported settings value"
# (block_settings_service.cpp:105 and :149). Scalar parameters retune live and
# instantly; a vector cannot, so changing station means rebuilding the session
# from the YAML -- about three seconds of silence. Once the endpoint handles
# tensors, a Studio control-panel slider bound to rx.frequency replaces this
# script entirely.

set -e

URL=http://127.0.0.1:8081
YAML=/boot/gr4/autostart.yaml

if [ -z "$1" ]; then
	echo "usage: $(basename "$0") <MHz>    e.g. $(basename "$0") 101.4"
	exit 1
fi
[ -r "$YAML" ] || { echo "no $YAML"; exit 1; }

HZ=$(awk -v m="$1" 'BEGIN { printf "%.0f", m * 1000000 }')
case "$HZ" in
	''|*[!0-9]*) echo "not a frequency: $1"; exit 1 ;;
esac

. /boot/gr4/gr4-env.sh

sed -i "s|frequency: !!float64 \[[0-9]*\]|frequency: !!float64 [$HZ]|" "$YAML"
# The spectrum sink labels its x axis from center_freq, so it has to follow.
sed -i "s|center_freq: [0-9.]*|center_freq: $HZ.0|" "$YAML"
grep -q "\[$HZ\]" "$YAML" || { echo "could not rewrite frequency in $YAML"; exit 1; }

# Stop whatever is holding the radio; only one session can own the AD9361.
for s in $(curl -s "$URL/sessions" | grep -o '"id":"sess_[0-9a-f]*"' | cut -d'"' -f4); do
	gr4cp-cli sessions stop "$s" --url "$URL" >/dev/null 2>&1 || true
done

# The AD9361 capture ring is not handed back the moment a session stops.
# Creating the next one immediately leaves buffer/enable at 0: the graph runs,
# the websocket is served, and not one sample ever arrives. Wait for the
# kernel to drop the buffer before asking for it again.
i=0
while [ "$i" -lt 15 ]; do
	[ "$(cat /sys/bus/iio/devices/iio:device3/buffer/enable 2>/dev/null)" = "1" ] || break
	i=$((i + 1))
	sleep 1
done
sleep 2

id=$(gr4cp-cli sessions create --file "$YAML" --name "fm $1" --url "$URL" |
	sed -n 's/.*"id": "\(sess_[0-9a-f]*\)".*/\1/p')
[ -n "$id" ] || { echo "session create failed"; exit 1; }
gr4cp-cli sessions start "$id" --url "$URL" >/dev/null

# Report honestly whether the radio actually came up: a running session with
# buffer/enable still 0 means the capture ring was refused (usually CMA
# fragmentation) and there will be silence.
i=0
while [ "$i" -lt 15 ]; do
	[ "$(cat /sys/bus/iio/devices/iio:device3/buffer/enable 2>/dev/null)" = "1" ] && break
	i=$((i + 1))
	sleep 1
done
if [ "$(cat /sys/bus/iio/devices/iio:device3/buffer/enable 2>/dev/null)" = "1" ]; then
	echo "tuned to $1 MHz  ($id)"
else
	echo "session $id is running but the capture buffer never started -- no audio"
	exit 1
fi
