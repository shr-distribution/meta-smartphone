#!/bin/sh
# Lumia 950 modem bring-up: rmtfs (file copies of the MODEM_FS partitions), then the modem, then its QMI channel
# (/dev/wwan0qmi0). The modem can miss rmtfs's announcement at start: restarting rmtfs fixes it.
D=/var/lib/rmtfs
[ -s $D/modem_fs1 ] || { echo "no $D/modem_fs1"; exit 1; }
systemctl start rmtfs.service
for r in /sys/class/remoteproc/*; do [ "$(cat $r/name)" = fc880000.remoteproc ] && M=$r; done
[ -n "$M" ] || { echo "no mss remoteproc"; exit 1; }
sync
[ "$(cat $M/state)" = running ] || echo start > $M/state
for try in 1 2 3 4; do
	for i in 1 2 3 4 5 6; do [ -e /dev/wwan0at0 ] && break 2; sleep 1; done
	echo "no AT ports after try $try: restarting rmtfs"
	systemctl restart rmtfs.service
done
[ -e /dev/wwan0at0 ] || { echo "modem services did not start"; exit 1; }
# One DPM Open Port with the whole port set, as netmgrd does: control port DATA5_CNTL (default endpoint: embedded,
# interface 1) = /dev/wwan0qmi0, and the hardware data port (embedded, interface 1, consumer pipe 4, producer pipe 5).
# Each Open Port replaces the previous set, so the two must not be sent separately.
L=$(qrtr-lookup | while read s v i n p r; do [ "$s" = 47 ] && echo $n $p; done)
[ -n "$L" ] && [ ! -e /dev/wwan0qmi0 ] && qmisend $L 20 101400010a44415441355f434e544c04000000010000001111000104000000010000000400000005000000
i=0; while [ ! -e /dev/wwan0qmi0 ] && [ $i -lt 10 ]; do i=$((i + 1)); sleep 1; done
echo "modem $(cat $M/state), $(ls /dev/wwan0qmi0 2>/dev/null || echo no QMI port)"
