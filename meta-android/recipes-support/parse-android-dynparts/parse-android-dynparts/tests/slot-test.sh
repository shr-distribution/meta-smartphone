#!/bin/sh
# Check which copy of the LP metadata parse-android-dynparts reads, without
# root: it only prints the dmsetup table, so no device-mapper is involved.
#
#   ./slot-test.sh <path to a parse-android-dynparts binary>
#
# make-lp-metadata.py ab-updated writes two copies that disagree on where
# vendor_b is: sector 1574912 in slot a's copy, 2099200 in slot b's.
set -u
TOOL=${1:?usage: slot-test.sh <parse-android-dynparts>}
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=$(mktemp -d "${TMPDIR:-/tmp}/slot-test.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
python3 -I "$HERE/make-lp-metadata.py" ab-updated "$WORK/ab.img" >/dev/null
python3 -I "$HERE/make-lp-metadata.py" normal "$WORK/normal.img" >/dev/null

pass=0; fail=0
check() { # check <description> <expected> <actual>
    if [ "$2" = "$3" ]; then pass=$((pass + 1)); echo "PASS $1"
    else fail=$((fail + 1)); echo "FAIL $1: expected [$2], got [$3]"; fi
}
vendor_b() { # the start sector the table gives vendor_b
    "$TOOL" "$@" 2>/dev/null | tr ';' '\n' | sed -n 's/^dynpart-vendor_b,.* \([0-9]*\)$/\1/p'
}

check "no --slot reads slot a's copy"  1574912 "$(vendor_b "$WORK/ab.img")"
check "--slot=_a reads slot a's copy"  1574912 "$(vendor_b --slot=_a "$WORK/ab.img")"
check "--slot=_b reads slot b's copy"  2099200 "$(vendor_b --slot=_b "$WORK/ab.img")"
check "--slot=b, after the device"     2099200 "$(vendor_b "$WORK/ab.img" --slot=b)"
"$TOOL" --slot=_b "$WORK/normal.img" > "$WORK/out" 2>/dev/null
check "--slot=_b with one copy falls back to it" 0 "$?"
check "  ... and maps that copy" 3 "$(tr ';' '\n' < "$WORK/out" | grep -c '^dynpart-')"
"$TOOL" --slot=_c "$WORK/ab.img" >/dev/null 2>&1
check "--slot=_c is refused" 1 "$?"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
