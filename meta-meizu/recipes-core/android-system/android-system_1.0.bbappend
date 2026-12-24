# Meizu M6T: the list of Android services to stub out (see the file for why). 50-stub-services picks it by the
# codename in the vendor build.prop, M6T, from stubbed-services.d.
FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI:append:m6t-halium = " file://stubbed-services-M6T"

do_install:append:m6t-halium() {
    install -d ${D}${localstatedir}/lib/lxc/android/stubbed-services.d
    install -m 0644 ${UNPACKDIR}/stubbed-services-M6T \
        ${D}${localstatedir}/lib/lxc/android/stubbed-services.d/M6T
}

FILES:${PN}:append:m6t-halium = " ${localstatedir}/lib/lxc/android/stubbed-services.d/M6T"
