#!/bin/sh
# Wait until the secure world has loaded: teei_daemon then sets soter.teei.init to INIT_OK.
i=0
while [ $i -lt 60 ]; do
    grep -qs INIT_OK /var/lib/m6t-fingerprint/props/soter.teei.init && exit 0
    i=$((i + 1))
    sleep 1
done
echo "the secure world did not start"
exit 1
