FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

# prima-wlan.service replaced wifi-module-load.service on these three, with the WLAN driver built in.
PR:append:mido-halium = ".1"
PR:append:tissot-halium = ".1"
PR:append:vince-halium = ".1"

# The machine appends below add nothing but local files, so nothing lands in
# the default S = "${UNPACKDIR}/${BP}" and do_qa_unpack warns about it.
# Scoped per machine rather than set outright: this bbappend is parsed for
# every build, and a bare S here would also apply to MACHINEs that get no
# SRC_URI from this layer at all.
S:mido-halium = "${UNPACKDIR}"
S:oxygen = "${UNPACKDIR}"
S:sagit = "${UNPACKDIR}"
S:tissot-halium = "${UNPACKDIR}"
S:vince-halium = "${UNPACKDIR}"

SRC_URI:append:mido-halium = " \
    file://droid-get-bt-address.sh \
    file://wifi-macaddr-persister.service \
    file://prima-wlan.service \
    file://persist-wifi-mac-addr.sh \
    file://hciattach.service \
    file://hciattach.sh \
    file://50-hybris-prefer-vndk.conf \
    file://fingerprint-hal-fixup.service \
    file://fingerprint-hal-fixup.sh \
"

SRC_URI:append:oxygen = " \
    file://wifi-macaddr-persister.service \
    file://wifi-module-load.service \
    file://persist-wifi-mac-addr.sh \
    file://hciattach.service \
    file://hciattach.sh \
"

SRC_URI:append:sagit = " \
    file://wifi-macaddr-persister.service \
    file://wifi-module-load.service \
    file://persist-wifi-mac-addr.sh \
    file://hciattach.service \
    file://hciattach.sh \
"

SRC_URI:append:tissot-halium = " \
    file://droid-get-bt-address.sh \
    file://wifi-macaddr-persister.service \
    file://prima-wlan.service \
    file://persist-wifi-mac-addr.sh \
    file://50-hybris-prefer-vndk.conf \
    file://fingerprint-hal-fixup.service \
    file://fingerprint-hal-fixup.sh \
"

SRC_URI:append:vince-halium = " \
    file://droid-get-bt-address.sh \
    file://wifi-macaddr-persister.service \
    file://prima-wlan.service \
    file://persist-wifi-mac-addr.sh \
    file://fingerprint-hal-fixup.service \
    file://fingerprint-hal-fixup.sh \
"

do_install:append:mido-halium() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/hciattach.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/prima-wlan.service ${D}${systemd_unitdir}/system

    install -m 0644 ${UNPACKDIR}/fingerprint-hal-fixup.service ${D}${systemd_unitdir}/system

    install -d ${D}${systemd_unitdir}/system/pulseaudio.service.d
    install -m 0644 ${UNPACKDIR}/50-hybris-prefer-vndk.conf \
        ${D}${systemd_unitdir}/system/pulseaudio.service.d/

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/hciattach.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/fingerprint-hal-fixup.sh ${D}${bindir}

    # The hook bluebinder_post.sh runs before it looks for an address itself.
    install -d ${D}${bindir}/droid
    install -m 0755 ${UNPACKDIR}/droid-get-bt-address.sh ${D}${bindir}/droid
}

do_install:append:oxygen() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/hciattach.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-module-load.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/hciattach.sh ${D}${bindir}
}

do_install:append:sagit() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/hciattach.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-module-load.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/hciattach.sh ${D}${bindir}
}

do_install:append:tissot-halium() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/prima-wlan.service ${D}${systemd_unitdir}/system

    install -m 0644 ${UNPACKDIR}/fingerprint-hal-fixup.service ${D}${systemd_unitdir}/system

    install -d ${D}${systemd_unitdir}/system/pulseaudio.service.d
    install -m 0644 ${UNPACKDIR}/50-hybris-prefer-vndk.conf \
        ${D}${systemd_unitdir}/system/pulseaudio.service.d/

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/fingerprint-hal-fixup.sh ${D}${bindir}

    # The hook bluebinder_post.sh runs before it looks for an address itself.
    install -d ${D}${bindir}/droid
    install -m 0755 ${UNPACKDIR}/droid-get-bt-address.sh ${D}${bindir}/droid
}

do_install:append:vince-halium() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/wifi-macaddr-persister.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/prima-wlan.service ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/fingerprint-hal-fixup.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/persist-wifi-mac-addr.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/fingerprint-hal-fixup.sh ${D}${bindir}

    # The hook bluebinder_post.sh runs before it looks for an address itself.
    install -d ${D}${bindir}/droid
    install -m 0755 ${UNPACKDIR}/droid-get-bt-address.sh ${D}${bindir}/droid
}

SYSTEMD_SERVICE:${PN}:mido-halium = " \
    wifi-macaddr-persister.service \
    prima-wlan.service \
    hciattach.service \
    fingerprint-hal-fixup.service \
"

SYSTEMD_SERVICE:${PN}:oxygen = " \
    wifi-macaddr-persister.service \
    wifi-module-load.service \
    hciattach.service \
"

SYSTEMD_SERVICE:${PN}:sagit = " \
    wifi-macaddr-persister.service \
    wifi-module-load.service \
    hciattach.service \
"

SYSTEMD_SERVICE:${PN}:tissot-halium = " \
    wifi-macaddr-persister.service \
    prima-wlan.service \
    fingerprint-hal-fixup.service \
"

SYSTEMD_SERVICE:${PN}:vince-halium = " \
    wifi-macaddr-persister.service \
    prima-wlan.service \
    fingerprint-hal-fixup.service \
"

# The base recipe's FILES only covers unit files directly under
# ${systemd_unitdir}/system, so the drop-in directory would be installed but
# unpackaged, which is a fatal QA error.
FILES:${PN}:append:mido-halium = " ${systemd_unitdir}/system/pulseaudio.service.d ${bindir}/droid"
FILES:${PN}:append:tissot-halium = " ${systemd_unitdir}/system/pulseaudio.service.d ${bindir}/droid"
FILES:${PN}:append:vince-halium = " ${bindir}/droid"
