SUMMARY = "Lumia 950 (talkman) initramfs"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

COMPATIBLE_MACHINE = "talkman"

PACKAGE_INSTALL = "busybox base-passwd initramfs-scripts-talkman"
IMAGE_FEATURES = ""
IMAGE_LINGUAS = ""
IMAGE_FSTYPES = "cpio.gz"
IMAGE_ROOTFS_SIZE = "8192"
IMAGE_ROOTFS_EXTRA_SPACE = "0"
IMAGE_NAME_SUFFIX ?= ""

# A console for init (see meta-mainline's initramfs-simple-image)
USE_DEVFS = "0"
IMAGE_DEVICE_TABLES = "files/device_table-minimal.txt"

inherit core-image
