# Ship the Meizu M6T Tier 1 adaptation. Installed unconditionally like every
# other adaptation - it only takes effect when the running device's codename
# matches - so no COMPATIBLE_MACHINE guard. Named flatly rather than as an
# adaptations/ tree so it does not shadow the base recipe's own adaptations
# directory in the file:// search path.
#
# The directory name has to equal what luneos-device-config derives as the
# codename. On the M6T that is "M6T" (ro.product.device, and the same from
# luneos-adaptation --codename; confirmed live on the booted device).
FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI += "file://M6T-deviceinfo"

do_install:append() {
    install -d ${D}${datadir}/luneos/adaptations/M6T
    install -m 0644 ${UNPACKDIR}/M6T-deviceinfo \
        ${D}${datadir}/luneos/adaptations/M6T/deviceinfo
}
