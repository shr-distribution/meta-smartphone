SUMMARY = "Lumia 950 (talkman) device configuration"
DESCRIPTION = "LuneOS adaptation data, factory Wi-Fi and Bluetooth \
addresses (read from the DPP partition, read-only), the sound card bring-up and \
mixer state, call audio routing (earpiece, speaker, microphones) and the \
vibration motor's device node."
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-or-later;md5=1c76c4cc354acaac30ed4d5eefea7245"

COMPATIBLE_MACHINE = "talkman"
PACKAGE_ARCH = "${MACHINE_ARCH}"

SRC_URI = " \
    file://deviceinfo \
    file://70-talkman-macs.rules \
    file://70-talkman-sensors.rules \
    file://talkman-bt-mac.service \
    file://talkman-wlan-mac.service \
    file://talkman-macs.sh \
    file://bt-public-addr.c \
    file://asound.state \
    file://10-talkman-card.conf \
    file://talkman-growfs.sh \
    file://talkman-growfs.service \
    file://talkman-audio.sh \
    file://talkman-audio.service \
    file://talkman-call-route \
    file://talkman-callrouted \
    file://talkman-callrouted.service \
    file://90-talkman-vibrator.rules \
    file://luna-haptics-talkman.conf \
    file://talkman-usb-dhcp.service \
"

S = "${UNPACKDIR}"

inherit systemd
SYSTEMD_SERVICE:${PN} = "talkman-growfs.service talkman-audio.service talkman-callrouted.service talkman-usb-dhcp.service"

do_compile() {
    ${CC} ${CFLAGS} ${LDFLAGS} -o bt-public-addr ${S}/bt-public-addr.c
}

do_install() {
    install -D -m 0644 ${S}/deviceinfo ${D}${datadir}/luneos/adaptations/talkman/deviceinfo
    install -D -m 0644 ${S}/70-talkman-macs.rules ${D}${nonarch_base_libdir}/udev/rules.d/70-talkman-macs.rules
    install -D -m 0644 ${S}/70-talkman-sensors.rules ${D}${nonarch_base_libdir}/udev/rules.d/70-talkman-sensors.rules
    install -D -m 0644 ${S}/talkman-bt-mac.service ${D}${systemd_system_unitdir}/talkman-bt-mac.service
    install -D -m 0644 ${S}/talkman-wlan-mac.service ${D}${systemd_system_unitdir}/talkman-wlan-mac.service
    install -D -m 0755 ${S}/talkman-macs.sh ${D}${sbindir}/talkman-macs.sh
    install -D -m 0755 bt-public-addr ${D}${sbindir}/bt-public-addr
    install -D -m 0644 ${S}/asound.state ${D}${datadir}/talkman/asound.state
    install -D -m 0644 ${S}/10-talkman-card.conf ${D}${systemd_system_unitdir}/pulseaudio.service.d/10-talkman-card.conf
    install -D -m 0755 ${S}/talkman-growfs.sh ${D}${sbindir}/talkman-growfs.sh
    install -D -m 0644 ${S}/talkman-growfs.service ${D}${systemd_system_unitdir}/talkman-growfs.service

    install -D -m 0755 ${S}/talkman-audio.sh ${D}${sbindir}/talkman-audio.sh
    install -D -m 0644 ${S}/talkman-audio.service ${D}${systemd_system_unitdir}/talkman-audio.service
    install -D -m 0755 ${S}/talkman-call-route ${D}${sbindir}/talkman-call-route
    install -D -m 0755 ${S}/talkman-callrouted ${D}${sbindir}/talkman-callrouted
    install -D -m 0644 ${S}/talkman-callrouted.service ${D}${systemd_system_unitdir}/talkman-callrouted.service
    install -D -m 0644 ${S}/90-talkman-vibrator.rules ${D}${nonarch_base_libdir}/udev/rules.d/90-talkman-vibrator.rules
    install -D -m 0644 ${S}/luna-haptics-talkman.conf ${D}${systemd_system_unitdir}/luna-haptics.service.d/talkman.conf
    install -D -m 0644 ${S}/talkman-usb-dhcp.service ${D}${systemd_system_unitdir}/talkman-usb-dhcp.service
}

FILES:${PN} += " \
    ${datadir}/luneos ${datadir}/talkman \
    ${nonarch_base_libdir}/udev/rules.d \
    ${systemd_system_unitdir} \
"

RDEPENDS:${PN} = "alsa-utils-alsactl alsa-utils-amixer pulseaudio-misc python3-core python3-json python3-terminal bluez5 iproute2 util-linux-hexdump e2fsprogs-resize2fs e2fsprogs-e2fsck util-linux-findfs"
