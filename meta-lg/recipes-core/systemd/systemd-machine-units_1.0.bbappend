FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

# The machine appends below add nothing but local files, so nothing lands in
# the default S = "${UNPACKDIR}/${BP}" and do_qa_unpack warns about it.
# Scoped per machine rather than set outright: this bbappend is parsed for
# every build, and a bare S here would also apply to MACHINEs that get no
# SRC_URI from this layer at all.
S:mako = "${UNPACKDIR}"
S:hammerhead = "${UNPACKDIR}"
S:hammerhead-halium = "${UNPACKDIR}"
S:mako-halium = "${UNPACKDIR}"
S:galbi-halium = "${UNPACKDIR}"

# ofono drop-ins (hammerhead-halium's ofono-settle.conf, mako-halium's ofono-wait-rild.conf). The base
# recipe packages only the units themselves, so without this do_package failed with "installed but not
# shipped". Nothing is installed there for the other machines.
FILES:${PN} += "${systemd_unitdir}/system/ofono.service.d"

SRC_URI:append:mako = " \
    file://wifi-macaddr-persister.service \
    file://wifi-module-load.service \
    file://persist-wifi-mac-addr.sh \
    file://hciattach.service \
    file://hciattach.sh \
    file://dev-ttyHS99.device \
"

do_install:append:mako() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/hciattach.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/dev-ttyHS99.device ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-module-load.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/hciattach.sh ${D}${bindir}
}

SYSTEMD_SERVICE:${PN}:mako = " \
    wifi-macaddr-persister.service \
    wifi-module-load.service \
    hciattach.service \
    dev-ttyHS99.device \
"


SRC_URI:append:hammerhead = " \
    file://wifi-macaddr-persister.service \
    file://wifi-module-load.service \
    file://persist-wifi-mac-addr.sh \
    file://hciattach.service \
    file://hciattach.sh \
    file://dev-ttyHS99.device \
"

do_install:append:hammerhead() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/hciattach.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/dev-ttyHS99.device ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-module-load.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/hciattach.sh ${D}${bindir}
}

SYSTEMD_SERVICE:${PN}:hammerhead = " \
    wifi-macaddr-persister.service \
    wifi-module-load.service \
    hciattach.service \
    dev-ttyHS99.device \
"


SRC_URI:append:hammerhead-halium = " \
    file://android-host-apexes \
    file://ofono-lte-cap.service \
    file://ofono-lte-cap.sh \
    file://ofono-settle.conf \
    file://wifi-macaddr-persister.service \
    file://wifi-module-load.service \
    file://persist-wifi-mac-addr.sh \
    file://hciattach.service \
    file://hciattach.sh \
    file://dev-ttyHS99.device \
"

do_install:append:hammerhead-halium() {
    install -d ${D}${sysconfdir}
    install -m 0644 ${UNPACKDIR}/android-host-apexes ${D}${sysconfdir}/android-host-apexes

    install -d ${D}${systemd_unitdir}/system/ofono.service.d
    install -m 0644 ${UNPACKDIR}/ofono-settle.conf ${D}${systemd_unitdir}/system/ofono.service.d/ofono-settle.conf

    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/hciattach.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/ofono-lte-cap.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/dev-ttyHS99.device ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-module-load.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/hciattach.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/ofono-lte-cap.sh ${D}${bindir}
}

SYSTEMD_SERVICE:${PN}:hammerhead-halium = " \
    wifi-macaddr-persister.service \
    wifi-module-load.service \
    hciattach.service \
    ofono-lte-cap.service \
    dev-ttyHS99.device \
"


SRC_URI:append:mako-halium = " \
    file://wifi-macaddr-persister.service \
    file://wifi-module-load.service \
    file://persist-wifi-mac-addr.sh \
    file://mako-rmnet-init.service \
    file://ofono-wait-rild.conf \
    file://mako-bt-address.service \
    file://mako-bt-address.sh \
"

do_install:append:mako-halium() {
    install -d ${D}${systemd_unitdir}/system/ofono.service.d
    install -m 0644 ${UNPACKDIR}/ofono-wait-rild.conf ${D}${systemd_unitdir}/system/ofono.service.d/ofono-wait-rild.conf

    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/mako-rmnet-init.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/mako-bt-address.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-module-load.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/mako-bt-address.sh ${D}${bindir}
}

SYSTEMD_SERVICE:${PN}:mako-halium = " \
    mako-bt-address.service \
    mako-rmnet-init.service \
    wifi-macaddr-persister.service \
    wifi-module-load.service \
"


# Nexus 5X: see bullhead-halium/sensorfwd-restart.conf and wam-maps-capture.service (found
# through the machine override).
S:bullhead-halium = "${UNPACKDIR}"

SRC_URI:append:bullhead-halium = " file://sensorfwd-restart.conf file://wam-maps-capture.service file://wam-maps-capture.sh file://android-host-apexes"

do_install:append:bullhead-halium() {
    install -d ${D}${systemd_unitdir}/system/sensorfwd.service.d
    install -m 0644 ${UNPACKDIR}/sensorfwd-restart.conf \
        ${D}${systemd_unitdir}/system/sensorfwd.service.d/sensorfwd-restart.conf
    install -m 0644 ${UNPACKDIR}/wam-maps-capture.service ${D}${systemd_unitdir}/system
    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/wam-maps-capture.sh ${D}${bindir}
    # The Adreno 418's 3.10 kgsl can only map GPU buffers below 0xc0000000, and
    # webruntime reserves the whole low 4GB unless this file exists (meta-luneos
    # 0002-Halium-let-a-device-opt-out-of-the-low-4GB-reservation.patch).
    install -d ${D}${sysconfdir}/webruntime
    touch ${D}${sysconfdir}/webruntime/no-low-4gb-reservation
    # As on hammerhead: libdroidmedia (gst-droid, on the host) links the media APEXes' codec
    # libraries; round 9 logged "libcom.android.media.swcodec.apexcodecs.so" not found.
    install -m 0644 ${UNPACKDIR}/android-host-apexes ${D}${sysconfdir}/android-host-apexes
}

FILES:${PN}:append:bullhead-halium = " ${systemd_unitdir}/system/sensorfwd.service.d ${systemd_unitdir}/system/wam-maps-capture.service ${bindir}/wam-maps-capture.sh ${sysconfdir}/webruntime/no-low-4gb-reservation ${sysconfdir}/android-host-apexes"
SYSTEMD_SERVICE:${PN}:append:bullhead-halium = " wam-maps-capture.service"


# LG G2 (galbi-d802-halium and galbi-ls980-halium, which both carry the galbi-halium override; the files
# are in the galbi-halium directory, found through it). Wi-Fi needs no unit: bcmdhd is built into the
# kernel. Bluetooth goes through the vendor's HAL service and bluebinder.
SRC_URI:append:galbi-halium = " file://android-host-apexes file://60-galbi-loop-noprobe.rules"

do_install:append:galbi-halium() {
    # As on the Nexus 5: libdroidmedia (gst-droid, on the host) links the media APEXes' codec libraries.
    install -d ${D}${sysconfdir}
    install -m 0644 ${UNPACKDIR}/android-host-apexes ${D}${sysconfdir}/android-host-apexes
    install -d ${D}${nonarch_base_libdir}/udev/rules.d
    install -m 0644 ${UNPACKDIR}/60-galbi-loop-noprobe.rules ${D}${nonarch_base_libdir}/udev/rules.d/
}

FILES:${PN}:append:galbi-halium = " ${sysconfdir}/android-host-apexes ${nonarch_base_libdir}/udev/rules.d/60-galbi-loop-noprobe.rules"
