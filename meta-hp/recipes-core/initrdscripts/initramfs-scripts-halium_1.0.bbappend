FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI:append:tenderloin-halium = "\
    file://0001-tenderloin-Fix-userdata-mount-options.patch \
    file://S01-mount-boot.sh \
    file://K99-move-boot.sh \
"

COMPATIBLE_MACHINE:tenderloin-halium = "tenderloin-halium"

do_install:append:tenderloin-halium() {
    install -d ${D}/scripts/local-premount
    install -d ${D}/scripts/local-bottom
    install -m 0755 ${UNPACKDIR}/S01-mount-boot.sh ${D}/scripts/local-premount/S01-mount-boot.sh
    install -m 0755 ${UNPACKDIR}/K99-move-boot.sh ${D}/scripts/local-bottom/K99-move-boot.sh
    echo ". /scripts/local-premount/S01-mount-boot.sh" >> ${D}/scripts/local-premount/ORDER
    echo ". /scripts/local-bottom/K99-move-boot.sh" >> ${D}/scripts/local-bottom/ORDER
}

FILES:${PN} += "/scripts/local-premount /scripts/local-bottom"

# S01-mount-boot.sh makes an ext4 userdata in RAM when the TouchPad has no
# store/luneos-data volume.
RDEPENDS:${PN}:append:tenderloin-halium = " e2fsprogs-mke2fs"
