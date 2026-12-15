#!/bin/sh
# goyavewifi-display-power - what the SM-T113 needs when LunaDisplayManager turns the display off and on
# (round-45 report, 29 Nov 2026; the tester's fb-blank-watch.sh, tested there with the power key, the idle
# timeout and an unplugged suspend of 693 s).
#
# Off: display "off" only sets the backlight class brightness to 0, which gen-panel turns into tune_level 0
# *plus* its backlight-on commands, so the panel stays visibly lit with the last frame and a screen-off looks
# like a frozen UI. The compositor's setDisplayPower(off) does not reach the framebuffer (no sprdfb_blank in
# dmesg, no HWC power mode in logcat). FB_BLANK_POWERDOWN on fb0 runs sprdfb_power(0): panel sleep,
# backlight runtime suspend, bridge, LVDS and LCD rails off.
#
# On, in this order:
#  1. "on" to /sys/power/state. The kernel has Android EARLYSUSPEND: sleepd's "mem" writes run the
#     early-suspend handlers (mms_ts touchscreen, sprdfb, dhd, gsp) and only "on" runs the late-resume ones.
#     sleepd never writes it, so after the first suspend the touchscreen stayed off and sprdfb's early
#     suspend fought the blank (a white-to-black gradient on wake).
#  2. Unblank fb0 (the panel is back in about 0.4 s).
#  3. Pan fb0: after unblank sprdfb shows nothing until it is panned, and the SPRD composer HAL never pans
#     (the boot logo has the same cause, see luneos-fb-kick).
#  4. Four seconds later, if no Wi-Fi service is ready or online, scan and connect the first saved
#     autoconnect one: after a long suspend the access point has dropped the tablet and connman does not
#     retry, while a manual connect works at once (what Android's screen-on rescan covers).
#
# What should replace it: the hwcomposer QPA's power state reaching the SPRD HWC (which blanks fb0), sleepd
# writing "on" on EARLYSUSPEND kernels, and connman reconnecting on resume.
FB=/sys/class/graphics/fb0

log() { echo "$*"; }

pan() {
    for _ in 1 2 3; do
        echo 0,0 > $FB/pan
        sleep 0.2
    done
}

wifi_kick() {
    command -v connmanctl >/dev/null 2>&1 || return 0
    sleep 4
    connmanctl technologies 2>/dev/null | grep -A4 "technology/wifi" | grep -q "Powered = True" || return 0
    connmanctl services 2>/dev/null | grep -q "^\*A[OR] .*wifi_" && return 0
    connmanctl scan wifi >/dev/null 2>&1
    svc=$(connmanctl services 2>/dev/null | grep "^\*A .*wifi_" | head -n 1 | awk '{print $NF}')
    [ -n "$svc" ] && log "Wi-Fi not connected after wake, connecting $svc: $(connmanctl connect "$svc" 2>&1)"
}

display_off() {
    echo 4 > $FB/blank && log "$1: fb0 blanked"
}

display_on() {
    echo on > /sys/power/state 2>/dev/null && log "$1: power/state on"
    echo 0 > $FB/blank && log "$1: fb0 unblanked"
    pan
    wifi_kick &
}

# tail keeps luna-send's standard input open, which -i needs to stay subscribed.
tail -f /dev/null | luna-send -i -f luna://com.palm.display/control/status '{"subscribe":true}' 2>/dev/null |
while read -r line; do
    case "$line" in
        *'"state"'*'"off"'*)                        display_off "state off" ;;
        *'"state"'*'"on"'*|*'"state"'*'"dimmed"'*)  display_on "state on/dimmed" ;;
        *'"event"'*'"displayOff"'*)                 display_off "displayOff" ;;
        *'"event"'*'"displayOn"'*)                  display_on "displayOn" ;;
        *'"event"'*'"displayDimmed"'*)              display_on "displayDimmed" ;;
    esac
done

# The subscription ended (the display service restarted): do not leave the panel dark, and let systemd
# subscribe again.
display_on "subscription ended"
exit 1
