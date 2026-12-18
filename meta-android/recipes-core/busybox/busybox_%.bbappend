# build package busybox-mdev, needed by initramfs scripts
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += " \
    file://mdev.cfg \
    file://mdev-partlabel.sh \
"

# dd's conv= (and ibs=/obs=). The initramfs (init.sh: VENDOR_MODULE_PATCHES,
# the failure log) and mount-android.sh (VENDOR_DLKM_PATCHES, the mali_kbase
# fix for bluejay and panther) patch bytes in place with
# "dd ... conv=notrunc". oe-core's defconfig leaves this off, and dd then
# refuses the whole command, which they cannot see (2>/dev/null): the
# vendor_dlkm mali_kbase fix never applied, and on bluejay with Android 16 the
# kernel oopsed in gpu_dvfs_kctx_init+0x50 at the first GPU context.
SRC_URI += "file://dd-conv.cfg"

# telnetd only for the initramfs debug shells (INITRAMFS_DEBUG_SHELL,
# meta-android/conf/layer.conf). This busybox is the rootfs's too, so telnetd
# was in every image as well, although only the initramfs uses it.
SRC_URI += "${@oe.utils.conditional('INITRAMFS_DEBUG_SHELL', '1', 'file://telnetd.cfg', '', d)}"

do_install:append() {
    install -m 0755 ${UNPACKDIR}/mdev-partlabel.sh ${D}${sysconfdir}/mdev
}
