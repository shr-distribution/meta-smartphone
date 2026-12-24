FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

COMPATIBLE_MACHINE:m6t-halium-kernel = "^m6t-halium-kernel$"

# Bring-up: authorise this developer host's adb key so the M6T is reachable
# over adb headlessly. The M6T has no working display yet, and the rootfs adbd
# keeps key authorisation on (a host is normally approved via devmode, on
# screen). init.sh merges /adb_keys.seed into the data partition's
# /var/lib/adbd/adb_keys on every boot. Developer convenience - drop before
# release.
SRC_URI:append:m6t-halium-kernel = " file://adb_keys.seed"
FILES:${PN}:append:m6t-halium-kernel = " /adb_keys.seed"

do_install:append:m6t-halium-kernel() {
    install -m 0644 ${UNPACKDIR}/adb_keys.seed ${D}/adb_keys.seed
}

