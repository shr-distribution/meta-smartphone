FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

SRC_URI:append:tenderloin = "\
    file://S01-mount-boot.sh \
    file://K99-move-boot.sh \
    file://leia_pm4_470.fw \
    file://leia_pfp_470.fw \
    file://ath6k/AR6003/hw2.1.1/athwlan.bin \
    file://ath6k/AR6003/hw2.1.1/fw-3.bin \
    file://ath6k/AR6003/hw2.1.1/otp.bin \
    file://ath6k/AR6003/hw2.1.1/data.patch.bin \
    file://ath6k/AR6003/hw2.1.1/bdata.bin \
    file://ath6k/AR6003/hw2.1.1/bdata.SD32.bin \
"

COMPATIBLE_MACHINE:tenderloin = "tenderloin"

# The leia (Adreno) GPU and ath6k (AR6003) Wi-Fi blobs installed below are the
# redistributable device firmware from the stock HP webOS / Android images for
# this device, vendored here so the mainline initramfs has them before rootfs is
# mounted.  They apply to MACHINE=tenderloin only (mainline); the Halium machine
# (tenderloin-halium) uses initramfs-android-image and does not pull these in.
# The recipe's MIT LICENSE covers the init scripts; the firmware keeps its
# original vendor terms.

# cfg80211 regulatory database: required for iw scan / wpa_supplicant on
# mainline kernels.  cfg80211 loads /lib/firmware/regulatory.db at module init
# time; on this device ath6kl is built-in and registers wiphy before rootfs is
# mounted, so the db must already be in the initramfs.  Without it, cfg80211
# falls back to the world regulatory domain which on AR6003 + mainline rejects
# iw scan with EBUSY (the chip's WMI command path can't confirm channel
# legality and returns busy).  Pull it in from wireless-regdb (the -static
# package ships /lib/firmware/regulatory.db{,.p7s}) rather than vendoring a copy.
RDEPENDS:${PN}:append:tenderloin = " wireless-regdb-static"

do_install:append:tenderloin() {
    install -d ${D}/scripts/local-premount
    install -d ${D}/scripts/local-bottom
    install -m 0755 ${UNPACKDIR}/S01-mount-boot.sh ${D}/scripts/local-premount/S01-mount-boot.sh
    install -m 0755 ${UNPACKDIR}/K99-move-boot.sh ${D}/scripts/local-bottom/K99-move-boot.sh
    echo ". /scripts/local-premount/S01-mount-boot.sh" >> ${D}/scripts/local-premount/ORDER
    echo ". /scripts/local-bottom/K99-move-boot.sh" >> ${D}/scripts/local-bottom/ORDER

    # Install Adreno 200 (Z180) GPU firmware for early boot.
    # ${nonarch_base_libdir} is /lib normally and /usr/lib under the usrmerge
    # distro feature; either way the kernel firmware loader reaches it through
    # /lib/firmware (a symlink to /usr/lib/firmware on usrmerge rootfses).
    install -d ${D}${nonarch_base_libdir}/firmware
    install -m 0644 ${UNPACKDIR}/leia_pm4_470.fw ${D}${nonarch_base_libdir}/firmware/leia_pm4_470.fw
    install -m 0644 ${UNPACKDIR}/leia_pfp_470.fw ${D}${nonarch_base_libdir}/firmware/leia_pfp_470.fw

    # WiFi firmware for AR6003 - must be in initramfs so it's available at probe time
    # (rootfs not mounted until ~19s after boot; AR6003 BMI bootloader exits at ~30s
    # if no BMI command arrives, and ath6kl_sdio probes at ~t=12s when built-in,
    # so firmware must already be present in initramfs at that moment.)
    install -d ${D}${nonarch_base_libdir}/firmware/ath6k/AR6003/hw2.1.1
    install -m 0644 ${UNPACKDIR}/ath6k/AR6003/hw2.1.1/athwlan.bin ${D}${nonarch_base_libdir}/firmware/ath6k/AR6003/hw2.1.1/athwlan.bin
    install -m 0644 ${UNPACKDIR}/ath6k/AR6003/hw2.1.1/bdata.bin ${D}${nonarch_base_libdir}/firmware/ath6k/AR6003/hw2.1.1/bdata.bin
    install -m 0644 ${UNPACKDIR}/ath6k/AR6003/hw2.1.1/bdata.SD32.bin ${D}${nonarch_base_libdir}/firmware/ath6k/AR6003/hw2.1.1/bdata.SD32.bin
    install -m 0644 ${UNPACKDIR}/ath6k/AR6003/hw2.1.1/otp.bin ${D}${nonarch_base_libdir}/firmware/ath6k/AR6003/hw2.1.1/otp.bin
    install -m 0644 ${UNPACKDIR}/ath6k/AR6003/hw2.1.1/fw-3.bin ${D}${nonarch_base_libdir}/firmware/ath6k/AR6003/hw2.1.1/fw-3.bin
    install -m 0644 ${UNPACKDIR}/ath6k/AR6003/hw2.1.1/data.patch.bin ${D}${nonarch_base_libdir}/firmware/ath6k/AR6003/hw2.1.1/data.patch.bin
    # regulatory.db / regulatory.db.p7s come from wireless-regdb-static (see RDEPENDS above).
}

FILES:${PN} += "/scripts/local-premount /scripts/local-bottom"
# The leia GPU and ath6k Wi-Fi firmware this recipe installs into the initramfs.
# (regulatory.db is shipped by wireless-regdb-static, not this package.)
FILES:${PN} += "${nonarch_base_libdir}/firmware"
