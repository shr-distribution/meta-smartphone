FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

PACKAGE_ARCH = "${MACHINE_ARCH}"

# Halium machines only. meta-android is in every build's layers, and without
# the override the mainline machines (PinePhone, PinePhone Pro, PineTab2, the
# mainline mako, hammerhead, tissot ...) got these too:
# - 65-android.rules hands device nodes to Android's users and groups, which
#   do not exist there ("Unknown user 'nfc'" and the like at every boot), and
#   gives the cameras to system:camera, which WebAppMgr is not in;
# - 60-persistent-v4l.rules replaces systemd's with nothing, a workaround for
#   a v4l probe that panicked old Android kernels, so the cameras got no
#   /dev/v4l links;
# - 50-firmware.rules leaves firmware loading to Android's ueventd.
LICENSES:append:halium = " GPL-3.0-only"
LIC_FILES_CHKSUM:append:halium = " file://65-android.rules;beginline=4;endline=17;md5=534bfbe4a9959287b397927ee891ea85"

SRC_URI:append:halium = " \
    file://65-android.rules \
    file://50-firmware.rules \
    file://60-persistent-v4l.rules \
"

do_install:append:halium() {
    install -d ${D}${sysconfdir}/udev/rules.d
    install -m 0644 ${UNPACKDIR}/65-android.rules ${D}${sysconfdir}/udev/rules.d/
    install -m 0644 ${UNPACKDIR}/50-firmware.rules ${D}${sysconfdir}/udev/rules.d/
    install -m 0644 ${UNPACKDIR}/60-persistent-v4l.rules ${D}${sysconfdir}/udev/rules.d/
}
