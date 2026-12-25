SUMMARY = "Secure world, fingerprint and gatekeeper services of the Meizu M6T"
DESCRIPTION = "\
The M6T's Goodix fingerprint sensor (GF3258) is only reachable from the Microtrust \
secure world, whose daemon and fingerprint library exist as 64-bit programs of \
Android 7 only. The Android container is 32-bit, so they run outside it, in a small \
64-bit Android runtime of their own, and register their HIDL services with the \
container's hwservicemanager for biomd to use. \
\
Not redistributable, and not checked into the layer: the runtime is made from the \
phone's own firmware and its Halium 9 build by build-runtime.py, next to the units. \
"
# The vendor's binaries; the Android 9 half is Apache-2.0.
LICENSE = "CLOSED"

# Next to the device tarball of android-system-image-m6t-halium-gsi, and local for the same reason.
M6T_FINGERPRINT_RUNTIME ?= "/media/herrie/HaliumDisk/9.0/M6T-fingerprint-runtime.tar.gz"
SRC_URI = " \
    file://${M6T_FINGERPRINT_RUNTIME};subdir=runtime \
    file://m6t-teei.service \
    file://m6t-gatekeeper-hal.service \
    file://m6t-fingerprint-hal.service \
    file://m6t-teei-wait.sh \
    file://m6t-fingerprint.conf \
"
SRC_URI[sha256sum] = "4525551054122c548f19b62879804a2f89cfd8158c169291c389c883c5fd6cd5"

COMPATIBLE_MACHINE = "^(m6t-halium)$"
PACKAGE_ARCH = "${MACHINE_ARCH}"

inherit systemd

S = "${UNPACKDIR}"
SYSTEMD_SERVICE:${PN} = "m6t-teei.service m6t-gatekeeper-hal.service m6t-fingerprint-hal.service"

# Prebuilt 64-bit bionic programs in a 32-bit glibc image: nothing to strip or split, and their libraries are not
# for anybody else.
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
INHIBIT_SYSROOT_STRIP = "1"
EXCLUDE_FROM_SHLIBS = "1"
SKIP_FILEDEPS = "1"
INSANE_SKIP:${PN} += "already-stripped arch dev-so file-rdeps ldflags libdir"

do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
    install -d ${D}${libdir}/m6t-fingerprint
    cp -R --no-preserve=ownership ${UNPACKDIR}/runtime/. ${D}${libdir}/m6t-fingerprint/
    chmod -R u=rwX,go=rX ${D}${libdir}/m6t-fingerprint

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${UNPACKDIR}/m6t-teei.service ${UNPACKDIR}/m6t-gatekeeper-hal.service \
        ${UNPACKDIR}/m6t-fingerprint-hal.service ${D}${systemd_system_unitdir}/
    install -D -m 0755 ${UNPACKDIR}/m6t-teei-wait.sh ${D}${libexecdir}/m6t-teei-wait.sh
    install -D -m 0644 ${UNPACKDIR}/m6t-fingerprint.conf ${D}${nonarch_libdir}/tmpfiles.d/m6t-fingerprint.conf
}

FILES:${PN} = " \
    ${libdir}/m6t-fingerprint \
    ${libexecdir}/m6t-teei-wait.sh \
    ${nonarch_libdir}/tmpfiles.d/m6t-fingerprint.conf \
"
