DESCRIPTION = "Mount the shared vfat store and the webOS cryptofs FUSE (/media/cryptofs) \
on LuneOS, so apps and user files live on the store shared with the dual-booted webOS. \
Bundles the stock soft-float webOS cryptofs/mountcfs binaries in a self-contained loader \
sandbox so they run on this hard-float userspace."
LICENSE = "Proprietary"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/Proprietary;md5=0557f9d92cf58f2ccdd50f62f8ac0b28"

# cryptofs derives its password from the device nduid (/proc/nduid) and shares the
# vfat store with webOS, both of which are specific to the dual-booting TouchPad.
COMPATIBLE_MACHINE = "tenderloin-halium"
PACKAGE_ARCH = "${MACHINE_ARCH}"

SRC_URI = " \
    file://cryptofs-rt \
    file://cryptofs-mount.sh \
    file://cryptofs-wrapper.sh \
    file://luneos-cryptofs.service \
"
S = "${UNPACKDIR}"

inherit systemd

RDEPENDS:${PN} += "lvm2 util-linux-mount"

do_install() {
    # The self-contained soft-float runtime sandbox (loader + libs + binaries).
    # Copy the tree, then set target ownership and sane modes: the vendored files
    # carry the host build user's uid/gid, which do_package rejects as host
    # contamination, and cp must not preserve it.
    install -d ${D}${libdir}/cryptofs-rt
    cp -R --no-preserve=ownership ${UNPACKDIR}/cryptofs-rt/. ${D}${libdir}/cryptofs-rt/
    chown -R root:root ${D}${libdir}/cryptofs-rt
    find ${D}${libdir}/cryptofs-rt -type d -exec chmod 0755 {} +
    find ${D}${libdir}/cryptofs-rt -type f -exec chmod 0644 {} +
    # The loader is invoked directly and the two binaries are executed.
    chmod 0755 ${D}${libdir}/cryptofs-rt/lib/ld-linux.so.3 \
               ${D}${libdir}/cryptofs-rt/usr/bin/cryptofs \
               ${D}${libdir}/cryptofs-rt/usr/bin/mountcfs

    # PATH shim so mountcfs's system()'d "cryptofs" runs through the loader.
    install -d ${D}${libdir}/cryptofs-rt/wrap
    install -m 0755 ${UNPACKDIR}/cryptofs-wrapper.sh ${D}${libdir}/cryptofs-rt/wrap/cryptofs

    # Launcher + service.
    install -d ${D}${sbindir}
    install -m 0755 ${UNPACKDIR}/cryptofs-mount.sh ${D}${sbindir}/luneos-cryptofs-mount

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${UNPACKDIR}/luneos-cryptofs.service ${D}${systemd_system_unitdir}
}

SYSTEMD_SERVICE:${PN} = "luneos-cryptofs.service"

FILES:${PN} += "${libdir}/cryptofs-rt"

# The sandbox is a private, prebuilt, foreign-ABI (soft-float) webOS runtime, not
# native libraries: keep Yocto from stripping or debug-splitting the binaries,
# from registering their SONAMEs in the shared-library provider/dependency
# database, and from running the native-build QA that does not apply to them.
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
EXCLUDE_FROM_SHLIBS = "1"
INSANE_SKIP:${PN} += "arch ldflags textrel file-rdeps libdir"
