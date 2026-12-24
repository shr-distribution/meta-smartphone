SUMMARY = "Firmware for the Lumia 950 (talkman)"
DESCRIPTION = "Modem (MBA and MPSS), ADSP, Adreno 420, and QCA6174 Wi-Fi and Bluetooth firmware \
of the Lumia 950 RM-1105, from its Windows 10 Mobile partitions, as hosted for this build \
(like firmware-lg-hammerhead's). TALKMAN_FIRMWARE in local.conf can point to a tarball of a \
phone's own firmware instead (paths as under /lib/firmware), for another variant."
LICENSE = "Proprietary"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/Proprietary;md5=0557f9d92cf58f2ccdd50f62f8ac0b28"

PV = "20261209"
TALKMAN_FIRMWARE ??= ""
TALKMAN_FIRMWARE_URI = "https://github.com/Starkka15/talkman-firmware/raw/060382b0633ead96ee08d44b18a3bece6e9e5a95/talkman-firmware.tar.gz;name=firmware"
SRC_URI = "${@'file://' + d.getVar('TALKMAN_FIRMWARE') if d.getVar('TALKMAN_FIRMWARE') else d.getVar('TALKMAN_FIRMWARE_URI')};subdir=firmware"
SRC_URI[firmware.sha256sum] = "8091fcbbe99f50eccd57abcf5be2bdf7b615a3b3aac048b2fb90ad5984dd95e1"
S = "${UNPACKDIR}/firmware"

COMPATIBLE_MACHINE = "talkman"
PACKAGE_ARCH = "${MACHINE_ARCH}"

do_install() {
    install -d ${D}${nonarch_base_libdir}/firmware
    cp -r --no-preserve=ownership ${S}/. ${D}${nonarch_base_libdir}/firmware/
}

FILES:${PN} = "${nonarch_base_libdir}/firmware"
INSANE_SKIP:${PN} = "arch already-stripped"
