FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

# Xperia X settings for the container, installed under the per-codename
# directory 65-extra-init reads (ro.product.vendor.device=suzu); see each .rc:
#   bt-bdaddr        the Bluetooth address path, which LineageOS sets in a
#                    system property file the Halium GSI does not carry
#   camera-vfe-clock the VFE clock the front camera's binned mode needs
SRC_URI:append:suzu = " file://bt-bdaddr-suzu.rc file://camera-vfe-clock-suzu.rc"

# PACKAGE_ARCH is MACHINE_ARCH, so this bumps the revision of the suzu package
# alone; raise it when the suzu files change. meta-luneos appends ".3" after
# this layer, so the result is r<base>.<this>.3, and it must not sort below a
# suzu revision already built (".1" once gave r20.1.3 < r20.3:
# version-going-backwards).
PR:append:suzu = ".5"

do_install:append:suzu() {
    install -d ${D}${localstatedir}/lib/lxc/android/extra-init.d/suzu
    install -m 0644 ${UNPACKDIR}/bt-bdaddr-suzu.rc \
        ${D}${localstatedir}/lib/lxc/android/extra-init.d/suzu/bt-bdaddr.rc
    install -m 0644 ${UNPACKDIR}/camera-vfe-clock-suzu.rc \
        ${D}${localstatedir}/lib/lxc/android/extra-init.d/suzu/camera-vfe-clock.rc
}
