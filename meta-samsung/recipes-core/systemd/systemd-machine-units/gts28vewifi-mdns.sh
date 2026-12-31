#!/bin/sh
# SM-T713: no mDNS while the display is off.
#
# avahi-daemon joins the mDNS multicast groups, and the Wi-Fi driver keeps passing joined groups while the tablet is
# suspended, whatever its broadcast/multicast filter says. In a home network that ended a suspend every 6 seconds:
# measured on 30 Dec 2026, asleep 69 % of the time with avahi running and 95 % without.
#
# Not only stopped, because luneos-print-adapter asks for it over D-Bus every few seconds and D-Bus starts it again:
# avahi-paused.conf keeps both units from starting while $F exists. Masking them did the same, but each mask and unmask
# makes systemd reload every unit: 271 reloads in an hour and 7 minutes of processor time (31 Dec 2026). $F is in
# /run, so a restart always clears it.
U="avahi-daemon.socket avahi-daemon.service"
F=/run/gts28vewifi-mdns-paused

pause() {
    [ -e $F ] && return
    : > $F; systemctl stop $U; echo "display off: avahi paused"
}

resume() {
    [ -e $F ] || return 0
    rm -f $F; systemctl --no-block start $U; echo "display on: avahi back"
}

case "$1" in
    pause|resume) $1; exit ;;
esac

# As in wlan-suspend-mode: the first reply has the state, the later ones only an event.
tail -f /dev/null | luna-send -i -f luna://com.palm.display/control/status '{"subscribe":true}' 2>/dev/null |
while read -r line; do
    case "$line" in
        *'"state"'*'"off"'*|*'"event"'*'"displayOff"'*) pause ;;
        *'"state"'*'"on"'*|*'"state"'*'"dimmed"'*|*'"event"'*'"displayOn"'*|*'"event"'*'"displayDimmed"'*) resume ;;
    esac
done
exit 1
