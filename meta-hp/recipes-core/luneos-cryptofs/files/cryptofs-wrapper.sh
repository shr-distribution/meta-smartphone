#!/bin/sh
#
# PATH shim installed as ${libdir}/cryptofs-rt/wrap/cryptofs.
#
# webOS's mountcfs launches the cryptofs daemon with
#   system("echo <password> | cryptofs -o nonempty ... -r <backing> <mnt>")
# i.e. it expects a plain "cryptofs" on PATH. cryptofs is a soft-float binary
# and this userspace is hard-float, so re-invoke the real binary through the
# bundled loader with its private library path. exec preserves stdin, so the
# password mountcfs pipes in reaches the real cryptofs unchanged.
RT=/usr/lib/cryptofs-rt
exec "$RT/lib/ld-linux.so.3" --library-path "$RT/lib:$RT/usr/lib" \
    "$RT/usr/bin/cryptofs" "$@"
