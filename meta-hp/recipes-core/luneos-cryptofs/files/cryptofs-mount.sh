#!/bin/sh
#
# luneos-cryptofs-mount - put the shared vfat store and the webOS cryptofs FUSE
# in place at /media on LuneOS.
#
# The generic Halium initramfs binds /media/internal and /media/cryptofs from
# the ext4 data volume (store/luneos-data). That keeps LuneOS's apps and user
# files on an ext4 volume only LuneOS can read. The HP TouchPad dual-boots with
# webOS, which - by the legacy webOS convention - keeps apps and user files on
# the vfat "media" store (store/media), apps inside an encrypted cryptofs over
# /media/internal/.palm. To share that store with webOS we drop the ext4 binds
# and put the vfat store (at /media/internal) and the cryptofs FUSE (at
# /media/cryptofs) in their place.
#
# cryptofs and mountcfs are the stock soft-float webOS binaries; this machine's
# userspace is hard-float, so they run through the bundled loader sandbox in
# ${RT}. mountcfs reads /proc/nduid, derives the cryptofs password and runs
#
#     echo <password> | cryptofs -o nonempty -o allow_other -s -r <backing> <mnt>
#
# via system(), i.e. the hard-float /bin/sh. We must NOT export LD_LIBRARY_PATH
# for the soft-float libraries: that shell would load the soft-float libc and
# abort. Instead a wrapper named "cryptofs" in ${RT}/wrap re-invokes the real
# soft-float cryptofs through the loader, and we put ${RT}/wrap first on PATH so
# mountcfs's system() call finds it. The explicit loader invocation keeps the
# soft-float search path confined to the two processes that need it.

set -e

RT=/usr/lib/cryptofs-rt
LDR="$RT/lib/ld-linux.so.3"
LIBS="$RT/lib:$RT/usr/lib"
MEDIA_DEV=/dev/store/media
INT=/media/internal
CFS=/media/cryptofs

log() { echo "luneos-cryptofs: $*"; }

# The media LV is activated by the initramfs, but its /dev node may lag a touch
# behind systemd starting us. Wait briefly rather than fail the boot.
i=0
while [ ! -e "$MEDIA_DEV" ] && [ $i -lt 50 ]; do
    usleep 200000 2>/dev/null || sleep 1
    i=$((i + 1))
done
if [ ! -e "$MEDIA_DEV" ]; then
    log "ERROR: $MEDIA_DEV never appeared; leaving the initramfs /media binds in place"
    exit 1
fi

# Drop the generic ext4 binds (cryptofs first: it sits under /media/internal's
# source on webOS, and nothing has opened either this early in boot).
umount -l "$CFS" 2>/dev/null || true
umount -l "$INT" 2>/dev/null || true

mkdir -p "$INT" "$CFS"

log "mounting vfat $MEDIA_DEV at $INT"
mount -t vfat \
    -o rw,noatime,fmask=0000,dmask=0000,shortname=mixed,utf8,errors=remount-ro \
    "$MEDIA_DEV" "$INT"

# A freshly initialised store has no cryptofs yet; webOS's mountcfs creates one
# on first mount, so just make sure the backing directory exists.
mkdir -p "$INT/.palm"

log "mounting cryptofs FUSE over $INT/.palm at $CFS"
PATH="$RT/wrap:$PATH" "$LDR" --library-path "$LIBS" \
    "$RT/usr/bin/mountcfs" -s "$INT/.palm/.cryptofs" -m "$CFS" -k "$INT/.palm"

# mountcfs returns once the cryptofs daemon has backgrounded itself; confirm the
# mount is actually there so a silent failure fails the unit rather than the UI.
if grep -q " $CFS fuse.cryptofs " /proc/mounts; then
    log "cryptofs mounted; apps on the shared vfat store are available"
else
    log "ERROR: cryptofs did not mount at $CFS"
    exit 1
fi
