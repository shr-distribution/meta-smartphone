SUMMARY = "The virtual HCI module for bluebinder on the GKI Pixels"
DESCRIPTION = "Stock system_dlkm has no hci_vhci.ko, so bluebinder could not \
open /dev/vhci and Bluetooth never came up (Pixel 7, 6 Dec 2026). This ships \
the module linux-halium-gki builds and loads it once Android's init has \
loaded the stock bluetooth.ko it depends on, before bluebinder starts."
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-2.0-only;md5=801f80980d171dd6425610833a22dbe6"

COMPATIBLE_MACHINE = "^(bluejay|panther|tangorpro|cubs|tokay|tegu)$"
PACKAGE_ARCH = "${MACHINE_ARCH}"

SRC_URI = " \
    file://gki-hci-vhci-load \
    file://gki-hci-vhci.service \
    file://10-gki-hci-vhci.conf \
"

do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install[depends] += "linux-halium-gki:do_deploy"

do_install() {
    install -d ${D}${libdir}/luneos-gki-modules
    # Debug info off (it names the build tree): symbols, .modinfo and the
    # __versions CRCs stay, as when OE strips a kernel module.
    ${STRIP} --strip-debug -o ${D}${libdir}/luneos-gki-modules/hci_vhci.ko ${DEPLOY_DIR_IMAGE}/modules/hci_vhci.ko
    chmod 0644 ${D}${libdir}/luneos-gki-modules/hci_vhci.ko
    install -d ${D}${libexecdir}
    install -m 0755 ${UNPACKDIR}/gki-hci-vhci-load ${D}${libexecdir}/gki-hci-vhci-load
    install -d ${D}${systemd_system_unitdir}/bluebinder.service.d
    install -m 0644 ${UNPACKDIR}/gki-hci-vhci.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${UNPACKDIR}/10-gki-hci-vhci.conf ${D}${systemd_system_unitdir}/bluebinder.service.d/
}

# Stripped above; the packaging step would split it into a -dbg package.
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"

FILES:${PN} += "${libdir}/luneos-gki-modules ${systemd_system_unitdir}"
RDEPENDS:${PN} += "kmod"
