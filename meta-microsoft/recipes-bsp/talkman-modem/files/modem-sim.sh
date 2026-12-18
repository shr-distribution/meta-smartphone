#!/bin/sh
# Lumia 950 modem bring-up, after modem-up.sh: activate the USIM (no SIM writes), confirm the subscription (this
# firmware has halt_subscription set, so it waits for UIM 0x0040), go online, and set the active subscription.
D=/dev/wwan0qmi0
qmuxcmd $D provision | grep USIM
i=0; while [ $i -lt 15 ]; do
	s=$(qmuxcmd $D 11 002f | grep "tlv 0x10" | awk '{print $21}')
	[ "$s" = 04 ] || [ "$s" = 07 ] && break
	i=$((i + 1)); sleep 1
done
echo "USIM state $s"
[ "$s" = 04 ] && qmuxcmd $D 11 0040 01:0000 02:01 | grep "tlv 0x02"
sleep 3
echo "USIM state $(qmuxcmd $D 11 002f | grep "tlv 0x10" | awk '{print $21}')"
qmuxcmd $D 2 002e 01:00 | grep "tlv 0x02"
# Turn the SIM's radio on: active-subscription mask (NAS 0x004B TLV 0x14, u64), as Windows' WMRil does. Without it the
# call manager keeps "no standby" once the subscription is confirmed, and the modem never registers.
qmuxcmd $D 3 004b 14:0100000000000000 | grep "tlv 0x02"
i=0; while [ $i -lt 30 ]; do
	s=$(qmuxcmd $D 3 0024 | grep "tlv 0x01 len 6")
	echo "$s" | grep -q ": 01" && break
	i=$((i + 1)); sleep 2
done
echo "registered: $(echo "$s" | grep -q ": 01" && echo yes || echo no)"
