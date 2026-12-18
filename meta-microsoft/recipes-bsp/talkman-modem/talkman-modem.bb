SUMMARY = "Lumia 950 (talkman) modem bring-up"
DESCRIPTION = "Starts the MSM8992 modem with rmtfs serving copies of the phone's \
MODEM_FS partitions (which stay untouched for Windows 10 Mobile), activates the \
SIM (subscription confirmation and active-subscription mask this firmware waits \
for), and opens the IP accelerator data port for oFono."
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-or-later;md5=1c76c4cc354acaac30ed4d5eefea7245"

COMPATIBLE_MACHINE = "talkman"
PACKAGE_ARCH = "${MACHINE_ARCH}"

SRC_URI = " \
    file://talkman-modem-fs.sh \
    file://modem-up.sh \
    file://modem-sim.sh \
    file://modem-setup.sh \
    file://modem-dpm.sh \
    file://talkman-modem-fs.service \
    file://modem-setup.service \
    file://rmtfs-talkman.conf \
    file://ofono-talkman.conf \
    file://60-talkman-ofono.rules \
    file://modem-recover.sh \
    file://modem-recover.service \
    file://61-talkman-modem-recover.rules \
    file://qmisend.c \
    file://qmuxcmd.c \
    file://modem-netreg-watch.sh \
    file://modem-netreg-watch.service \
"

S = "${UNPACKDIR}"

inherit systemd

SYSTEMD_SERVICE:${PN} = "talkman-modem-fs.service modem-setup.service modem-netreg-watch.service"
SYSTEMD_AUTO_ENABLE = "enable"

do_compile() {
    ${CC} ${CFLAGS} ${LDFLAGS} -o qmisend ${S}/qmisend.c
    ${CC} ${CFLAGS} ${LDFLAGS} -o qmuxcmd ${S}/qmuxcmd.c
}

do_install() {
    install -d ${D}${sbindir}
    for f in talkman-modem-fs.sh modem-up.sh modem-sim.sh modem-setup.sh modem-dpm.sh modem-recover.sh modem-netreg-watch.sh; do
        install -m 0755 ${S}/$f ${D}${sbindir}/$f
    done
    install -m 0755 qmisend qmuxcmd ${D}${sbindir}/

    install -D -m 0644 ${S}/talkman-modem-fs.service ${D}${systemd_system_unitdir}/talkman-modem-fs.service
    install -D -m 0644 ${S}/modem-setup.service ${D}${systemd_system_unitdir}/modem-setup.service
    install -D -m 0644 ${S}/modem-netreg-watch.service ${D}${systemd_system_unitdir}/modem-netreg-watch.service
    install -D -m 0644 ${S}/rmtfs-talkman.conf ${D}${systemd_system_unitdir}/rmtfs.service.d/talkman.conf
    install -D -m 0644 ${S}/ofono-talkman.conf ${D}${systemd_system_unitdir}/ofono.service.d/talkman.conf
    install -D -m 0644 ${S}/60-talkman-ofono.rules ${D}${nonarch_base_libdir}/udev/rules.d/60-talkman-ofono.rules
    # Not enabled: udev starts it when the modem comes back after a crash
    install -D -m 0644 ${S}/modem-recover.service ${D}${systemd_system_unitdir}/modem-recover.service
    install -D -m 0644 ${S}/61-talkman-modem-recover.rules ${D}${nonarch_base_libdir}/udev/rules.d/61-talkman-modem-recover.rules
}

FILES:${PN} += "${systemd_system_unitdir} ${nonarch_base_libdir}/udev/rules.d"

RDEPENDS:${PN} = "rmtfs qrtr ofono libqmi connman-client dbus"
