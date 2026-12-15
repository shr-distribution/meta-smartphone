#!/bin/sh
# On the phone, before oFono starts: open the modem's DPM port set (control port DATA5_CNTL + hardware data port: embedded endpoint,
# interface 1, consumer pipe 4, producer pipe 5), in one Open Port as netmgrd sends it: each Open Port replaces the
# previous port set. Repeating the same set is harmless.
lookup() { qrtr-lookup | while read s v i n p r; do [ "$s" = "$1" ] && echo $n $p && break; done; }
i=0; while [ -z "$(lookup 47)" ] && [ $i -lt 30 ]; do i=$((i + 1)); sleep 1; done
[ -n "$(lookup 47)" ] || { echo "no DPM service"; exit 1; }
qmisend $(lookup 47) 20 101400010a44415441355f434e544c04000000010000001111000104000000010000000400000005000000 | tail -n 1
