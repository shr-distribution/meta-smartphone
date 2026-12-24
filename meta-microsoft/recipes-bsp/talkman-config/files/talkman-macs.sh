#!/bin/sh
# Factory Wi-Fi and Bluetooth addresses from the Lumia's DPP partition (mounted read-only).
# "print": Wi-Fi address, for the udev rule. "bt": public address for the unconfigured hci0.
PATH=/usr/sbin:/usr/bin:/sbin:/bin
D=/run/talkman-dpp.$$
U=$(grep -l '^PARTNAME=DPP$' /sys/class/block/mmcblk*p*/uevent 2>/dev/null | head -n 1)
[ -n "$U" ] || exit 1
DEV=/dev/$(basename "$(dirname "$U")")
mac() { dd if="$1" bs=1 skip="$2" count=6 2>/dev/null | hexdump -v -e '1/1 "%02x:"' | cut -c1-17; }
mkdir -p $D; mount -t vfat -o ro "$DEV" $D || exit 1
W=$(mac $D/QCOM/WLAN.PROVISION 3); B=$(mac $D/QCOM/BT.PROVISION 2)
umount $D; rmdir $D
case "$1" in
print) echo "$W" ;;
wlan)
  [ ${#W} = 17 ] || exit 1
  ip link set dev "$2" address "$W" ;;
bt)
  i=0
  while [ $i -lt 15 ]; do
    i=$((i + 1))
    hciconfig hci0 2>/dev/null | grep -qi "$B" && exit 0
    /usr/sbin/bt-public-addr 0 "$B" && exit 0
    sleep 1
  done
  exit 1 ;;
esac
