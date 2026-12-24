SUMMARY = "Lumia 950 (talkman) boot partition"
DESCRIPTION = "ext2 image for the LUNEBOOT partition: the kernel, its device tree, \
the initramfs and the extlinux.conf that lk2nd boots."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

COMPATIBLE_MACHINE = "talkman"
PACKAGE_ARCH = "${MACHINE_ARCH}"

inherit deploy nopackages

INHIBIT_DEFAULT_DEPS = "1"
DEPENDS = "e2fsprogs-native"
do_deploy[depends] += "virtual/kernel:do_deploy ${INITRAMFS_IMAGE_TALKMAN}:do_image_complete"

# lk2nd needs an ext2 partition of at least 16 MiB; LUNEBOOT is larger, the rest stays unused
TALKMAN_BOOT_SIZE_MB ?= "128"

do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_deploy() {
    B=${WORKDIR}/bootfs
    rm -rf $B; mkdir -p $B/extlinux
    install -m 0644 ${DEPLOY_DIR_IMAGE}/${KERNEL_IMAGETYPE} $B/${KERNEL_IMAGETYPE}
    install -m 0644 ${DEPLOY_DIR_IMAGE}/$(basename ${KERNEL_DEVICETREE}) $B/talkman.dtb
    install -m 0644 ${DEPLOY_DIR_IMAGE}/${INITRAMFS_IMAGE_TALKMAN}-${MACHINE}.cpio.gz $B/initramfs.cpio.gz
    cat > $B/extlinux/extlinux.conf <<EOC
default luneos
timeout 1

label luneos
    linux /${KERNEL_IMAGETYPE}
    fdt /talkman.dtb
    initrd /initramfs.cpio.gz
    append ${KERNEL_CMDLINE}
EOC
    rm -f ${WORKDIR}/talkman-boot.ext2
    mkfs.ext2 -q -L luneos-boot -O ^metadata_csum,^64bit -d $B ${WORKDIR}/talkman-boot.ext2 ${TALKMAN_BOOT_SIZE_MB}M
    install -m 0644 ${WORKDIR}/talkman-boot.ext2 ${DEPLOYDIR}/talkman-boot-${MACHINE}.ext2
}

addtask deploy after do_install before do_build
