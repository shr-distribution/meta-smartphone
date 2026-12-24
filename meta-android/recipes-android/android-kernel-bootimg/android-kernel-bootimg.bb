#
# This recipe is used to create Android device compatible kernel images
#
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-2.0-only;md5=801f80980d171dd6425610833a22dbe6"

PACKAGE_ARCH = "${MACHINE_ARCH}"

KERNEL_IMAGEDEST ?= "boot"

inherit deploy kernel-artifact-names
do_install[depends] += "virtual/kernel:do_deploy"

# Where lk2nd, on a device that boots through it, expects the real boot image:
# the same variable and default as luneos-package (meta-luneos), which packs the
# TWRP zip's boot image that way. 1 MiB for the msm8953-mainline fork (tissot,
# rosy, mido); msm8916-mainline machines (a3-2015, a3-2015-halium) set 512K.
LK2ND_BOOT_IMAGE_OFFSET ?= "1M"

# The offset in 4 KiB blocks, for dd seek=.
def lk2nd_offset_blocks(d):
    value = d.getVar('LK2ND_BOOT_IMAGE_OFFSET').strip()
    units = {'K': 1024, 'M': 1024 * 1024}
    size = int(value[:-1]) * units[value[-1].upper()] if value[-1].upper() in units else int(value)
    if size % 4096:
        bb.fatal("LK2ND_BOOT_IMAGE_OFFSET = %s is not a multiple of 4 KiB" % value)
    return str(size // 4096)

LK2ND_BOOT_IMAGE_OFFSET_BLOCKS = "${@lk2nd_offset_blocks(d)}"

do_install() {
    install -d ${D}/${KERNEL_IMAGEDEST}
    install -m 0644 ${DEPLOY_DIR_IMAGE}/${KERNEL_IMAGETYPE}.fastboot ${D}/${KERNEL_IMAGEDEST}/boot.img
}

# Writes the boot partition only when the package is installed or upgraded on a
# running device (opkg). In an image ($D set) there is nothing to do: the kernel
# goes onto the boot partition while the device is flashed - the TWRP zip
# (luneos-package, behind lk2nd where there is one), the fastboot package or the
# Odin package - not at its first boot. Deferring it to first boot, as
# pkg_postinst_ontarget did, also cannot work on a read-only rootfs: do_rootfs
# refuses a package it cannot configure offline.
pkg_postinst:${PN} () {
    if [ -n "$D" ] ; then
        exit 0
    fi

    if [ ! -e /boot/boot.img ] ; then
        # if the boot image is not available here something went wrong and we don't
        # continue with anything that can be dangerous
        exit 1
    fi

    BOOT_PARTITION_NAMES="LNX boot boot_a KERNEL"
    for i in $BOOT_PARTITION_NAMES; do
        path=$(find /dev -name "$i"|grep disk| head -n 1)
        [ -n "$path" ] && break
    done

    if [ -z "$path" ] ; then
        echo "Boot partition does not exist!"
        exit 1
    fi

    # lk2nd, where a device boots through it, is itself a boot image at the start of the boot
    # partition and boots the real one from LK2ND_BOOT_IMAGE_OFFSET in (512 KiB for
    # msm8916-mainline, 1 MiB for msm8953-mainline). Writing there instead of over it: a plain
    # dd to the start replaced lk2nd on a Galaxy A3 (2015) with the kernel image, which then booted
    # without it, and the phone could only be recovered over Samsung's Download mode (8 Oct 2026).
    # The header's command line (offset 64) is "lk2nd" for both forks.
    if [ "$(dd if=$path bs=1 count=8 2>/dev/null)" = "ANDROID!" ] && \
       [ "$(dd if=$path bs=1 skip=64 count=5 2>/dev/null)" = "lk2nd" ]; then
        echo "Flashing the new kernel /boot/boot.img to $path behind lk2nd (${LK2ND_BOOT_IMAGE_OFFSET} in)"
        dd if=/boot/boot.img of=$path bs=4096 seek=${LK2ND_BOOT_IMAGE_OFFSET_BLOCKS}
    else
        echo "Flashing the new kernel /boot/boot.img to $path"
        dd if=/boot/boot.img of=$path
    fi
    sync
}

FILES:${PN} += "/${KERNEL_IMAGEDEST}/boot.img"
