#!/bin/sh
# SM-T713: the microphone is quiet at 100 %. +8 dB sounded right (30 Dec 2026). PulseAudio is back at 100 %
# after each start, so set it then, and look for a few seconds whether audiod changes it.
# Not PULSE_RUNTIME_PATH=/run/pulse: with that, libpulse as root makes the directory root's, mode 0700, and audiod
# and the applications can no longer connect. audiod then tried again without end until it ran out of files.
export PULSE_SERVER=unix:/run/pulse/native
S=source.primary_input
n=0
until pactl set-source-volume $S 8dB 2>/dev/null; do
    n=$((n + 1)); [ $n -lt 60 ] || { echo "no $S after $n s"; exit 1; }
    sleep 1
done
echo "set after $n s"
n=0
while [ $n -lt 10 ]; do
    sleep 2; n=$((n + 1))
    pactl get-source-volume $S | grep -q " 8.00 dB" || { echo "was changed, setting it again"; pactl set-source-volume $S 8dB; }
done
