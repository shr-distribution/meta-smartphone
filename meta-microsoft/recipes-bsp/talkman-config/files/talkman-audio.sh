#!/bin/sh
# Lumia 950 (talkman) sound card bring-up, before PulseAudio and audiod start.
#
# The WCD9330 codec sits on the ADSP's SLIMbus. Its NGD controller (qcom-ngd-ctrl,
# A4L) is attached through sysfs once the ADSP runs; the codec then enumerates and
# the built-in wcd9330 and msm8994 drivers bind it and register the card.
NGD=$(ls -d /sys/bus/platform/devices/*.slim-ngd 2>/dev/null | head -n 1)

adsp_running() {
	for r in /sys/class/remoteproc/remoteproc*; do
		[ "$(cat "$r/name" 2>/dev/null)" = adsp ] && [ "$(cat "$r/state" 2>/dev/null)" = running ] && return 0
	done
	return 1
}

i=0
until adsp_running; do
	i=$((i + 1)); [ $i -gt 60 ] && { echo "talkman-audio: the ADSP is not running"; exit 1; }
	sleep 1
done

if [ -n "$NGD" ] && [ "$(cat "$NGD/ngd_up" 2>/dev/null)" != 1 ]; then
	echo 1 > "$NGD/ngd_hw"
	echo 1 > "$NGD/ngd_up"
fi

i=0
until grep -q Octagon /proc/asound/cards 2>/dev/null; do
	i=$((i + 1)); [ $i -gt 30 ] && { echo "talkman-audio: no sound card"; exit 1; }
	sleep 1
done
echo "talkman-audio: $(grep Octagon /proc/asound/cards | head -n 1 | sed 's/^ *//')"
