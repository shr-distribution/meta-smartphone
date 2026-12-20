FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

# The BraX3's list of container services to stub out, under the per-codename
# directory 50-stub-services reads. The hook runs before the property service
# exists and takes the codename from the vendor build.prop, where
# ro.product.vendor.device is "brax3" on iodeOS 7.x and "BraX3" on 6.x, so the
# list is installed under both names.
SRC_URI:append:brax3 = " file://stubbed-services-brax3"

# The health HAL without its 10-minute wake alarm, under the per-codename
# directory 65-extra-init reads (see the file itself), under both codenames.
SRC_URI:append:brax3 = " file://health-no-wake-alarm-brax3.rc"

# The Codec2 service of the BraX3's vendor image allocates its ComponentStore
# 24 bytes short (see the file itself); a container hook, run before the
# container starts, makes it ask for the whole object.
SRC_URI:append:brax3 = " file://62-c2-store-size-brax3"

# PACKAGE_ARCH is MACHINE_ARCH, so this bumps the revision of the brax3
# package alone.
PR:append:brax3 = ".3"

do_install:append:brax3() {
    install -d ${D}${localstatedir}/lib/lxc/android/stubbed-services.d
    install -m 0644 ${UNPACKDIR}/stubbed-services-brax3 \
        ${D}${localstatedir}/lib/lxc/android/stubbed-services.d/brax3
    ln -sfn brax3 ${D}${localstatedir}/lib/lxc/android/stubbed-services.d/BraX3
    install -d ${D}${localstatedir}/lib/lxc/android/extra-init.d/brax3
    install -m 0644 ${UNPACKDIR}/health-no-wake-alarm-brax3.rc \
        ${D}${localstatedir}/lib/lxc/android/extra-init.d/brax3/health-no-wake-alarm.rc
    ln -sfn brax3 ${D}${localstatedir}/lib/lxc/android/extra-init.d/BraX3
    install -d ${D}${localstatedir}/lib/lxc/android/pre-start.d
    install -m 0755 ${UNPACKDIR}/62-c2-store-size-brax3 \
        ${D}${localstatedir}/lib/lxc/android/pre-start.d/62-c2-store-size
}
