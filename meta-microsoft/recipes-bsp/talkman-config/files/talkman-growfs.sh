#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# talkman-growfs.sh: grow the LuneOS filesystems to fill their partitions, once, on the first boot.
# The images are written smaller than the SD card partitions they go into. Only the filesystems are grown;
# the partition table is never touched.
set -u
log() { echo "talkman-growfs: $*"; }

root=$(findfs LABEL=luneos-root 2>/dev/null)
if [ -n "$root" ]; then
	# ext4 grows online, while mounted as /
	resize2fs "$root" 2>&1 | tail -n 1 | sed 's/^/talkman-growfs: /'
fi

boot=$(findfs LABEL=luneos-boot 2>/dev/null)
if [ -n "$boot" ]; then
	if grep -q "^$boot " /proc/mounts; then
		log "$boot is mounted, leaving it"
	else
		# ext2 grows offline only, after a forced check (exit 1 = errors corrected, still fine)
		e2fsck -fy "$boot" >/dev/null 2>&1
		if [ $? -le 1 ]; then
			resize2fs "$boot" 2>&1 | tail -n 1 | sed 's/^/talkman-growfs: /'
		else
			log "e2fsck found errors on $boot it could not fix, not resizing"
		fi
	fi
fi

mkdir -p /var/lib/talkman
touch /var/lib/talkman/growfs.done
