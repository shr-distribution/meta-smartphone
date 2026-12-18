#!/bin/sh
# Lumia 950: the modem can drop into "no service" and stay there - after its first
# network search at boot (seen 2026-12-08), and after a stretch out of coverage
# (2026-12-09: texts missed until the phone was rebooted). A phone keeps looking
# for a cell on its own; this does it for the modem.
#
# While the radio is on and the modem is not registered: after 45 s turn the radio
# off and on (as airplane mode does; it sets off a new network search, and oFono
# refuses NetworkRegistration.Register in automatic mode), then keep at it, the
# pause doubling from 2 min to at most 15 min while there is no service.
# Registered again: start over. The radio off is the user's (airplane mode) and
# is left alone.
D="dbus-send --system --print-reply --dest=org.ofono /gobi_0"
POLL=10

netreg() {
	$D org.ofono.NetworkRegistration.GetProperties 2>/dev/null |
		grep -A1 '"Status"' | grep -oE '"[a-z]+"$' | tr -d '"'
}
online() {
	$D org.ofono.Modem.GetProperties 2>/dev/null | grep -A1 '"Online"' | grep -q true
}
now() { cut -d. -f1 /proc/uptime; }

lost=0          # when service went, 0 while registered
next=0          # when to cycle the radio next
pause=120

while :; do
	status="$(netreg)"
	case "$status" in
	registered|roaming)
		[ "$lost" -ne 0 ] && echo "network: $status again after $(( $(now) - lost )) s"
		lost=0; pause=120
		;;
	*)
		if ! online; then
			lost=0; pause=120         # airplane mode, or oFono not up
		elif [ "$lost" -eq 0 ]; then
			lost=$(now); next=$((lost + 45))
			echo "network: ${status:-unknown}, watching"
		elif [ "$(now)" -ge "$next" ]; then
			echo "no service for $(( $(now) - lost )) s: radio off/on"
			$D org.ofono.Modem.SetProperty string:Online variant:boolean:false >/dev/null
			sleep 3
			$D org.ofono.Modem.SetProperty string:Online variant:boolean:true >/dev/null
			next=$(( $(now) + pause ))
			pause=$((pause * 2)); [ "$pause" -gt 900 ] && pause=900
		fi
		;;
	esac
	sleep $POLL
done
