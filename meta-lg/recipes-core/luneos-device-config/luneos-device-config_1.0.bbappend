# Ship the LG G2's Tier 1 adaptations (galbi-d802-halium, galbi-ls980-halium). Installed
# unconditionally like every other adaptation - one only takes effect when the running device's
# codename matches - so no COMPATIBLE_MACHINE guard. Named flatly rather than as an adaptations/
# tree so they do not shadow the base recipe's own adaptations directory in the file:// search path.
#
# A directory name has to equal what luneos-device-config derives as the codename, which it reads
# from ro.product.vendor.device first: the LineageOS 18.1 vendors of these machines set it to d802
# and ls980 (their vendor build.prop).
FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI += "file://d802-deviceinfo file://ls980-deviceinfo"

do_install:append() {
    install -d ${D}${datadir}/luneos/adaptations/d802
    install -m 0644 ${UNPACKDIR}/d802-deviceinfo \
        ${D}${datadir}/luneos/adaptations/d802/deviceinfo
    install -d ${D}${datadir}/luneos/adaptations/ls980
    install -m 0644 ${UNPACKDIR}/ls980-deviceinfo \
        ${D}${datadir}/luneos/adaptations/ls980/deviceinfo
}
