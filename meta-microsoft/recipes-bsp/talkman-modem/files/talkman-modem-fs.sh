#!/bin/sh
# First boot: copies of the modem's file storage partitions for rmtfs. The modem then writes to the copies, never to
# the phone's MODEM_FS partitions, which belong to Windows 10 Mobile: they are only read here.
D=/var/lib/rmtfs
[ -s $D/modem_fs1 ] && exit 0
mkdir -p $D.new
for p in MODEM_FS1 MODEM_FS2 MODEM_FSC MODEM_FSG; do
	u=$(grep -l "^PARTNAME=$p\$" /sys/class/block/*/uevent 2>/dev/null | head -n 1)
	[ -n "$u" ] || { echo "no $p partition"; exit 1; }
	dev=/dev/$(sed -n 's/^DEVNAME=//p' "$u")
	f=$(echo $p | tr A-Z a-z)
	dd if="$dev" of=$D.new/$f bs=64k 2>/dev/null || { echo "reading $p failed"; exit 1; }
done
sync
rm -rf $D; mv $D.new $D
echo "copied the modem file storage to $D"
