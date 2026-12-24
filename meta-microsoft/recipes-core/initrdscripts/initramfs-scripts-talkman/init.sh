#!/bin/sh
# Lumia 950 (talkman) initramfs: USB network, check and mount the root filesystem (ext4 labeled luneos-root on the
# LUNEROOT partition), switch to it. It never writes the partition table: the eMMC is shared with Windows 10 Mobile.
export PATH=/sbin:/bin:/usr/sbin:/usr/bin
mkdir -p /proc /sys /dev /run /rfs
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
mount -t configfs configfs /sys/kernel/config 2>/dev/null
say() { echo "talkman-init: $*" > /dev/kmsg; }

# USB network (NCM, and RNDIS for Windows hosts): the device is 172.16.45.2, the host gets 172.16.45.1 by DHCP
G=/sys/kernel/config/usb_gadget/g1
gadget() {
	U=$(ls /sys/class/udc 2>/dev/null | head -n 1)
	[ -n "$U" ] || return 1
	mkdir -p $G/strings/0x409 $G/functions/ncm.usb0 $G/functions/rndis.usb1 $G/configs/c.1/strings/0x409
	echo 0x1d6b > $G/idVendor; echo 0x0104 > $G/idProduct
	echo "Lumia 950 (LuneOS)" > $G/strings/0x409/product
	echo talkman > $G/strings/0x409/serialnumber
	echo "NCM+RNDIS" > $G/configs/c.1/strings/0x409/configuration
	ln -s $G/functions/ncm.usb0 $G/configs/c.1/ 2>/dev/null
	ln -s $G/functions/rndis.usb1 $G/configs/c.1/ 2>/dev/null
	echo "$U" > $G/UDC
}
# The USB controller registers about 18 s after boot (deferred probing): wait up to 40 s
i=0; until gadget; do i=$((i + 1)); [ $i -ge 40 ] && { say "no USB device controller"; break; }; sleep 1; done
ip link set lo up
for n in usb0 usb1; do ip link set $n up 2>/dev/null; done
ip addr add 172.16.45.2/24 dev usb0 2>/dev/null
ip addr add 172.16.46.2/24 dev usb1 2>/dev/null
printf 'interface usb0\nstart 172.16.45.1\nend 172.16.45.1\nmax_leases 1\noption subnet 255.255.255.0\nlease_file /run/udhcpd.leases\n' > /run/udhcpd.conf
: > /run/udhcpd.leases
udhcpd /run/udhcpd.conf 2>/dev/null

# The root filesystem
R=
i=0
while [ -z "$R" ] && [ $i -lt 20 ]; do
	R=$(findfs LABEL=luneos-root 2>/dev/null)
	[ -n "$R" ] || { i=$((i + 1)); sleep 0.5; }
done
if [ -n "$R" ]; then
	say "root $R"
	e2fsck -p "$R" > /dev/kmsg 2>&1
	[ $? -ge 4 ] && say "e2fsck: errors left on $R"
	if mount -t ext4 -o rw,noatime "$R" /rfs && [ -x /rfs/sbin/init ]; then
		killall udhcpd 2>/dev/null
		for m in /dev /proc /sys; do mount --move $m /rfs$m; done
		exec switch_root /rfs /sbin/init
	fi
fi
say "no usable root filesystem (luneos-root)"
if [ "@INITRAMFS_DEBUG_SHELL@" = 1 ]; then
	telnetd -l /bin/sh -b 172.16.45.2:23 && say "debug shell: telnet 172.16.45.2"
fi
while true; do sleep 3600; done
