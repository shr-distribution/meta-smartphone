#!/bin/sh
# SM-T713: let com.webos.service.camera2 look for the cameras again once Android has them.
#
# It asks droidcamsrc six times in its first 12 s. Android's camera provider waits until the camera daemon has been
# up for 10 s, and a process that asked before that keeps getting "no cameras". Not an ExecStartPre of the camera
# service, as that would hold up webos-cbd.target.
n=0
while [ $n -lt 45 ]; do
    c=$(lxc-attach -n android -- /system/bin/dumpsys media.camera 2>/dev/null | sed -n 's/^Number of camera devices: \([0-9]*\).*/\1/p')
    [ "${c:-0}" -ge 2 ] && break
    n=$((n + 1)); sleep 2
done
[ "${c:-0}" -ge 1 ] || { echo "Android has no cameras after $n tries"; exit 1; }
echo "Android has $c cameras"
# Until its six tries are over the service does not answer with a final list.
sleep 3
case $(luna-send -n 1 luna://com.webos.service.camera2/getCameraList '{}' 2>/dev/null) in
    *'"id"'*) echo "LuneOS lists them already" ;;
    *) echo "restarting the camera service"; systemctl try-restart com.webos.service.camera.service ;;
esac
