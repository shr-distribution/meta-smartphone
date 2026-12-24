#!/bin/sh
# Lumia 950: bring the modem back after the kernel restarted it (remoteproc crash recovery). The modem's AT ports come
# back by themselves, but its QMI channel (/dev/wwan0qmi0) only opens when modem-up.sh asks for it, and the SIM steps
# have to be done again; oFono, which lost its modem, is restarted around that.
[ -e /dev/wwan0qmi0 ] && exit 0
echo "modem restarted without its QMI channel: setting it up again"
systemctl stop ofono.service
if modem-up.sh && [ -e /dev/wwan0qmi0 ]; then
	modem-sim.sh
	echo "modem ready for oFono"
else
	echo "modem recovery failed"
fi
systemctl start ofono.service

# ConnMan leaves the cellular service idle after its modem went away and came back, even with AutoConnect on (seen
# 2026-12-03; at boot it connects). Once oFono is attached again, connect the services set to connect automatically.
i=0
while [ $i -lt 60 ]; do
	dbus-send --system --print-reply --dest=org.ofono /gobi_0 org.ofono.ConnectionManager.GetProperties 2>/dev/null |
		tr -s ' \n' ' ' | grep -q '"Attached" variant boolean true' && break
	sleep 2; i=$((i + 2))
done
for s in $(connmanctl services 2>/dev/null | grep -oE 'cellular_[0-9a-z_]+'); do
	p=$(connmanctl services "$s" 2>/dev/null)
	echo "$p" | grep -q 'AutoConnect = True' && echo "$p" | grep -q 'State = idle' &&
		connmanctl connect "$s" >/dev/null 2>&1 && echo "reconnected the cellular service"
done
