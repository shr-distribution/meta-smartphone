DESCRIPTION = "Halium init script to boot on an Android device with an Halium image"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

PACKAGE_ARCH = "${MACHINE_ARCH}"
PACKAGES = "${PN}"

# luneos-charger: init.sh asks it whether this is a charger-mode boot and runs
# it if so (and boots normally without it).
# dumpe2fs: halium-boot.sh reads the userdata block count and features with it.
# Without it the resize check sees a size of 0 and runs resize2fs every boot,
# and 0006 cannot tell whether there is a journal. tune2fs: adds a journal to a
# userdata flashed without one (0006); busybox's applet cannot.
RDEPENDS:${PN} = "busybox-mdev e2fsprogs-e2fsck e2fsprogs-resize2fs e2fsprogs-dumpe2fs e2fsprogs-tune2fs luneos-charger"

SRC_URI += " \
  file://init.sh \
  file://machine.conf \
  file://distro.conf \
  git://github.com/Tofee/initramfs-tools-halium.git;branch=tofe/halium-9.0;protocol=https \
  file://0001-halium-find-the-Android-image-instead-of-assuming-whe.patch \
  file://0002-halium-size-userdata-from-sysfs-not-proc-partitions.patch \
  file://0003-halium-fail-loudly-when-the-rootfs-mount-fails.patch \
  file://0004-halium-bind-cache-when-the-mountpoint-exists-unmounted.patch \
  file://0005-halium-leave-charger-mode-boots-to-the-distro.patch \
  file://0006-halium-check-a-journal-less-userdata-in-full-add-the.patch \
  file://0007-halium-make-a-directory-rootfs-read-only-by-its-own-.patch \
  file://functions \
  file://pkvm-modprobe \
"

SRCREV = "0a2275aafe651d19e9eb3aa7a801c4d28550298f"
PR = "r1"

do_install:append() {
    install -m 0755 ${UNPACKDIR}/init.sh ${D}/init
    install -m 0644 ${UNPACKDIR}/machine.conf ${D}/machine.conf
    install -m 0644 ${UNPACKDIR}/distro.conf ${D}/distro.conf
    # panic() and enable_adb open the root debug shells only with this set
    # (INITRAMFS_DEBUG_SHELL, meta-android/conf/layer.conf).
    echo 'initramfs_debug_shell="${INITRAMFS_DEBUG_SHELL}"' >> ${D}/distro.conf

    install -m 0644 ${S}/scripts/halium ${D}/halium-boot.sh
    install -m 0644 ${UNPACKDIR}/functions ${D}/functions

    # The kernel execs CONFIG_MODPROBE_PATH itself, before /init, to load the
    # pKVM early modules named in kvm-arm.protected_modules
    # (arch/arm64/kvm/pkvm.c, __pkvm_request_early_module). Android's GKI
    # config sets that to /system/bin/modprobe, where stock's generic ramdisk
    # has toybox and ours had nothing - so on gs101/gs201 exynos-pd and
    # pkvm_s2mpu never registered with the hypervisor and the USB PHY later
    # took a fatal CFI panic. Harmless on any device whose kernel never asks.
    install -d ${D}/system/bin
    install -m 0755 ${UNPACKDIR}/pkvm-modprobe ${D}/system/bin/modprobe
}

FILES:${PN} += " \
    /init /machine.conf /distro.conf \
    /halium-boot.sh /functions \
    /system/bin/modprobe \
"
