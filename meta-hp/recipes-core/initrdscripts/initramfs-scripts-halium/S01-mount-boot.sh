#!/bin/sh

# mount boot partition:
mkdir -p /mnt/boot
mount -o ro /dev/mmcblk0p13 /mnt/boot

# use lvm.static binary file to initialize /dev/store
[ ! -d /var/lock ] && mkdir -p /var/lock
[ ! -d /run/lock ] && mkdir -p /run/lock

if [ -e /mnt/boot/usr/sbin/lvm.static ]
    then
    tell_kmsg "[initramfs] Activating LVM..."
    export LVM_SYSTEM_DIR=/mnt/boot/etc/lvm 
    tell_kmsg "LVM_SYSTEM_DIR: $LVM_SYSTEM_DIR"
    # Activate until the root volume is there rather than sleeping 3 seconds
    # before, between and after two activations (9 seconds on every boot).
    # Without udev the static lvm makes the /dev/store nodes itself, so they
    # exist when vgchange returns; the retries are only for an eMMC whose
    # partitions are not all there yet.
    i=0
    while [ $i -lt 50 ]; do
        /mnt/boot/usr/sbin/lvm.static vgchange -ay
        if [ -e /dev/store/${distro_name}-root ] || [ -e /dev/store/ext3fs ]; then
            break
        fi
        usleep 200000
        i=$((i + 1))
    done
    tell_kmsg "[initramfs] LVM active after $i retries"
    else
        tell_kmsg "/mnt/boot/usr/sbin/lvm.static not found: skipping LVM2 volume group activation!"
    fi

for g in `ls /dev/store`
do
   tell_kmsg "Partition in dev/store: $g"
done

if [ ! -d /dev/store ]; then
   panic "Failed to start LVM"
fi

# initialize the "syspart" variable to the correct path
syspart=/dev/store/ext3fs
if [ -e /dev/store/${distro_name}-root ]; then
    syspart=/dev/store/${distro_name}-root
fi
# Halium hesitates a bit between these two names: set them both.
_syspart=$syspart

if [ ! -e $syspart ]; then
    panic "Failed to find root partition !"
fi

# Point Halium's "userdata" partition at our dedicated ext4 data volume
# (store/luneos-data), NOT at the vfat store/media.
#
# Historically this symlinked "userdata" to the vfat "media" LV, which could not
# hold the /var and /home bind sources (no symlinks, no POSIX modes on vfat), so
# this script had to override process_bind_mounts() and keep a writable rootfs.
# The ext4 luneos-data volume removes that limitation: the generic, hardened
# process_bind_mounts() in init.sh binds /var and /home from it on a read-only
# rootfs, exactly as it does on every other Halium device. So we no longer
# override it here.
#
# The vfat store/media keeps its own role - /media/internal plus the cryptofs
# FUSE over /media/internal/.palm for /media/cryptofs - so apps and user files
# stay on vfat and are shared with the dual-booted webOS. That takeover is done
# at runtime by the cryptofs service in the rootfs, not here, because the FUSE
# daemon has to keep running after switch_root.
ln -s luneos-data /dev/store/userdata
