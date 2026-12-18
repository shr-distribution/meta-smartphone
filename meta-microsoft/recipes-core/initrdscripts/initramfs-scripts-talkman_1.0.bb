SUMMARY = "Lumia 950 (talkman) initramfs init"
DESCRIPTION = "USB network, root filesystem check and mount by label, switch_root. \
Unlike initramfs-scripts-simple it never resizes or repartitions anything: the \
eMMC is shared with Windows 10 Mobile."
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-or-later;md5=1c76c4cc354acaac30ed4d5eefea7245"

COMPATIBLE_MACHINE = "talkman"
PACKAGE_ARCH = "${MACHINE_ARCH}"

SRC_URI = "file://init.sh"
S = "${UNPACKDIR}"

do_install() {
    install -m 0755 ${S}/init.sh ${D}/init
    sed -i -e 's/@INITRAMFS_DEBUG_SHELL@/${INITRAMFS_DEBUG_SHELL}/' ${D}/init
}

FILES:${PN} = "/init"
RDEPENDS:${PN} = "busybox e2fsprogs-e2fsck util-linux-findfs"
