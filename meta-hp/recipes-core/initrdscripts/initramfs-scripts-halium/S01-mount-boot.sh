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
#
# Without store/luneos-data (an install that predates it, or a device prepared
# without it), the userdata link pointed nowhere and mountroot stopped with
# "Couldn't find data partition." and nothing to tell the user why. vfat is not
# an option: it cannot hold /var and /home, which is why luneos-data exists.
# So boot with an ext4 userdata in RAM instead - a sparse file on a tmpfs,
# behind a loop device - and say loudly that nothing will be kept. mountroot
# and the generic process_bind_mounts() then treat it like the real volume.
# The tmpfs stays mounted, hidden, after switch_root; the loop device keeps
# the file in use. It is sparse, so it only takes the RAM that is written.
LUNEOS_DATA_WIKI="https://wiki.webos-ports.org/wiki/Install_LuneOS_for_Tenderloin#Preparing_your_device_&_installation_instructions"

luneos_data_in_ram() {
    mkdir -p /luneos-ram || return 1
    mount -t tmpfs -o size=256m,mode=0700 luneos-ram /luneos-ram || return 1
    # 248 MiB, leaving the tmpfs room for its own bookkeeping
    dd if=/dev/zero of=/luneos-ram/userdata.img bs=1M count=0 seek=248 2>/dev/null || return 1
    _loop=$(losetup -f) && losetup "$_loop" /luneos-ram/userdata.img || return 1
    # Without the features e2fsprogs 1.47 turns on by default, which the 3.4
    # kernel cannot mount (see USERDATA_IMAGE_FEATURES in userdataimg.bbclass).
    mke2fs -q -F -t ext4 -b 4096 -L luneos-ram \
        -O ^64bit,^metadata_csum,^metadata_csum_seed,^orphan_file "$_loop" ||
        { losetup -d "$_loop"; return 1; }
    ln -s "$_loop" /dev/store/userdata
}

if [ -e /dev/store/luneos-data ]; then
    ln -s luneos-data /dev/store/userdata
else
    for _l in \
        "******************************************************************" \
        "WARNING: there is no store/luneos-data volume on this TouchPad." \
        "LuneOS needs an ext4 logical volume named luneos-data in the" \
        "store volume group for /var, /home and its user data. See:" \
        "$LUNEOS_DATA_WIKI" \
        "Booting with userdata in RAM: NOTHING IS KEPT ACROSS A REBOOT." \
        "******************************************************************"; do
        tell_kmsg "$_l"
    done
    if luneos_data_in_ram; then
        tell_kmsg "userdata: ext4 in RAM on $(readlink /dev/store/userdata), 248 MiB"
    else
        panic "No store/luneos-data volume, and no RAM userdata either: create luneos-data as described at $LUNEOS_DATA_WIKI"
    fi
fi
