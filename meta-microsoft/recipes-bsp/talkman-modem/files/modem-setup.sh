#!/bin/sh
# Lumia 950, at boot (modem-setup.service, before oFono): load the IPA driver, start the modem and activate the SIM.
# Mobile data: ofono.service opens the hardware data port first (modem-dpm.sh); oFono (gobi, embedded mode) then sets
# the QMAP data format over QMUX and creates the rmnet interfaces on rmnet_ipa0.
[ -d /sys/module/ipa2_lite ] || modprobe ipa2-lite || exit 1
modem-up.sh || exit 1
[ -e /dev/wwan0qmi0 ] || exit 1
modem-sim.sh
echo "modem ready for oFono"
