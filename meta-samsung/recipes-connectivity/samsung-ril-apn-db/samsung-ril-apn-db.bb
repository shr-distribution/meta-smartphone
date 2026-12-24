SUMMARY = "APN table for Samsung's libsec-ril, from mobile-broadband-provider-info"
DESCRIPTION = "libsec-ril reads the APN to attach with from Android's telephony.db (the carriers \
table of the telephony provider), which nothing creates under Halium. This builds that table from \
mobile-broadband-provider-info and installs it into Android's data partition before the container \
starts."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = " \
    file://mbpi-to-telephony-db.py \
    file://75-samsung-ril-apn-db \
"

S = "${UNPACKDIR}"

PR = "r1"

DEPENDS = "mobile-broadband-provider-info"

inherit allarch python3native

do_compile() {
    rm -f ${B}/telephony.db
    ${PYTHON} ${S}/mbpi-to-telephony-db.py \
        ${STAGING_DATADIR}/mobile-broadband-provider-info/serviceproviders.xml ${B}/telephony.db
}

do_install() {
    install -d ${D}${datadir}/${BPN}
    install -m 0644 ${B}/telephony.db ${D}${datadir}/${BPN}/
    install -d ${D}${localstatedir}/lib/lxc/android/pre-start.d
    install -m 0755 ${S}/75-samsung-ril-apn-db ${D}${localstatedir}/lib/lxc/android/pre-start.d/
}

FILES:${PN} = " \
    ${datadir}/${BPN} \
    ${localstatedir}/lib/lxc/android/pre-start.d/75-samsung-ril-apn-db \
"
