DESCRIPTION = "Hybris is a solution that commits hybris, by allowing us to use \
bionic-based HW adaptations in glibc systems"
LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://../LICENSE.Apache2;md5=3b83ef96387f14655fc854ddc3c6bd57"

# TheKit's Android 16 adaptation, cherry-picked onto libhybris master (all six
# applied cleanly). Needed because Android 16 blobs use ELF TLS relocations the
# q linker did not implement, and because hybris never calls
# linker_finalize_static_tls() - it enters through __loader_dlopen, not
# linker_main() - so every Android library with a TLS segment lands in static
# TLS. glibc's exit handlers then dlclose those libraries and the linker's
# CHECK(mod.static_offset == SIZE_MAX) aborts, which on a 16 GSI killed every
# getprop/setprop and with them start-android-hals.sh. Our own fixes for
# vendor blobs from Android 9 to 16 sit on top of it, in the same branch.
SRCREV = "92b4e618cef0b26f38226d1ed00f8a18f853fa03"
PV = "0.1.0+git"
PR = "r17"
PE = "1"

SRC_URI = "git://github.com/webOS-ports/libhybris;branch=herrie/android16-tls;protocol=https \
    file://0001-hwcomposer-window-treat-setBufferCount-0-as-default.patch \
    file://0002-hwcomposer-window-report-gralloc-allocation-failure.patch \
    file://0003-hwcomposer-window-retry-gralloc-allocation-without-HW_FB.patch \
    file://0004-hwcomposer-window-allow-leaving-out-GRALLOC_USAGE_HW_FB.patch \
    file://0005-linker-fall-back-only-to-a-mounted-VNDK-APEX.patch \
    file://0006-hwcomposer-window-ask-for-GRALLOC_USAGE_HW_RENDER.patch \
    file://0007-properties-do-not-ask-init-for-a-property-from-Andro.patch \
    file://0008-hooks-shadow-pthread-keys-for-old-Mali-TLS-scan.patch \
    file://0009-linker-optional-sphal-namespace-for-an-old-vendor.patch \
"

S = "${UNPACKDIR}/${BB_GIT_DEFAULT_DESTSUFFIX}/hybris"

PACKAGE_ARCH = "${MACHINE_ARCH}"

# We need the android headers which are now provided for compatiblity reasons as external
# component. The android-headers are specific for the environment the android-system-image
# is build with and can differ between different machines.
DEPENDS += "virtual/android-headers wayland-native"

# Only MACHINEs which provide virtual/android-headers can build this
COMPATIBLE_MACHINE = "^halium$"

PROVIDES += "virtual/libgles1 virtual/libgles2 virtual/libgles3 virtual/egl virtual/mesa"

# most MACHINEs don't use libhybris and depend on mesa to provide *gl*
# Multiple .bb files are due to be built which each provide virtual/libgles1 (virtual/libgles2, virtual/egl)
EXCLUDE_FROM_WORLD = "1"

# We don't ship any android binaries but depend on someone else doing this
# Your image needs to pull right MACHINE specific implementation
# use VIRTUAL-RUNTIME_android-system-image in some packagegroup
# RDEPENDS cannot be used because this is TUNE_PKGARCH recipe and 
# android-system-image is MACHINE_ARCH
# RDEPENDS:${PN} += "${VIRTUAL-RUNTIME_android-system-image}"

# --enable-mali-quirks gates two #ifdef MALI_QUIRKS blocks that are otherwise
# compiled out entirely:
#
#   - MEOW_get_tls_meow_offset (patch 0007). Mali's libGLES_meow.so hunts for
#     its pthread TLS slot by scanning from the thread pointer. That works on
#     bionic and cannot work on glibc, so it falls back to TLS_SLOT_OPENGL,
#     which it also uses for something else, and clobbers it. On MT6789 this is
#     a hard segfault in egl_display_t::initialize() on every compositor start.
#   - the mali-hist-dump thread workaround.
#
# Enabled for every halium machine rather than per device: the hooks only fire
# when a Mali blob actually asks for them, so they are inert elsewhere, and this
# is what Ubuntu Touch, Sailfish, Droidian and FuriLabs all ship.
#
# One documented cost, accepted by all of the above: the hook needs a static TLS
# slot (tls_model "initial-exec"), so dlopen'ing libhybris-common can fail if
# the process has exhausted its static TLS. glibc reserves slots for this.
EXTRA_OECONF = "--with-android-headers=${STAGING_INCDIR}/android --enable-mali-quirks"

# The hybris linker has no sphal namespace, so a library a vendor HAL asks for
# by its bare name is looked up in the default search path alone. Android 14+
# gralloc (Gralloc5, AIDL mapper 5) loads "mapper.<suffix>.so" that way, and
# that library lives only in /vendor/lib64/hw: on a Pixel 7 (panther, Android
# 17 vendor, no mapper 4 any more) every compositor start ended in
# "Gralloc5: Failed to load mapper.pixel.so", "GraphicBufferMapper:
# gralloc-mapper is missing" and an abort, leaving the boot logo on screen
# (6 Dec 2026). configure's own default for Android 7+, with the vendor's hw
# directory added last, so it is only searched when nothing else has the name.
#
# First of all comes luneos-device-config's hybris-first directory: links to
# the vendor's copies of the libraries an adaptation names in
# deviceinfo_hybris_vendor_first (generators/06-hybris-vendor-first), for a
# vendor newer than the GSI. The Pixel 7's Android 17 mapper.pixel.so and
# libGLES_mali.so need symbols the Halium 16 GSI's libc++.so and
# libdmabufheap.so lack, and with one namespace the first copy of a soname
# wins. On every other device the directory does not exist, and the linker
# drops a missing directory from the path at start, silently.
HYBRIS_LIBDIR = "${@'lib64' if d.getVar('SITEINFO_BITS') == '64' else 'lib'}"
EXTRA_OECONF += "--with-default-hybris-ld-library-path=/run/luneos-device/gen/hybris-first/${HYBRIS_LIBDIR}:/system/${HYBRIS_LIBDIR}:/odm/${HYBRIS_LIBDIR}:/vendor/${HYBRIS_LIBDIR}:/vendor/${HYBRIS_LIBDIR}/hw"

# If you want to enable debugging/tracing functionality add the following to a bbappend
# EXTRA_OECONF += "--enable-debug --enable-trace"

# brokensep because configure creates include/android symlink to with-android-headers in ${S} not ${B}
inherit autotools-brokensep pkgconfig

# --with-android-headers makes configure set ANDROID_HEADERS_CFLAGS to -I$withval
# literally, and every .pc.in ends its Cflags with @ANDROID_HEADERS_CFLAGS@, so the
# absolute recipe-sysroot path is baked into the installed pkgconfig files. wrynose
# makes that fatal:
#   QA Issue: File /usr/lib/pkgconfig/libhardware.pc in package libhybris-dev
#   contains reference to TMPDIR [buildpaths]
# The headers install to ${includedir}/android, so point the .pc files there.
#
# Dropping --with-android-headers would take configure's other branch, which sets
# Requires: android-headers and needs no rewriting - but that branch also skips the
# AM_CONDITIONALs for the libnfc-nxp, hardware_legacy/wifi, hwcomposer2, gralloc1
# and vibrator headers, silently dropping those backends. Not worth it here.
do_install:append() {
    sed -i -e 's|${STAGING_INCDIR}/android|${includedir}/android|g' \
        ${D}${libdir}/pkgconfig/*.pc

    # Enlarge glibc's static TLS surplus for every service on the system.
    #
    # The q linker keeps the bionic DTV pointer in an initial-exec __thread
    # slot - it has to be initial-exec, because the TLSDESC resolvers cannot
    # do a C-level TLS access to find it. An initial-exec variable in a library
    # that arrives through dlopen can only be satisfied out of glibc's static
    # TLS surplus, and the default is small enough that anything reaching
    # libhybris behind a few other dlopens runs out:
    #
    #   Failed to open module module-droid-card.so:
    #   libhybris-common.so.1: cannot allocate memory in static TLS block
    #
    # This is not specific to one consumer. PulseAudio dies outright (no droid
    # card, so no master sink for module-remap-sink, and module-droid-hidl then
    # aborts the daemon from its own pa__done), while nyx-cmd merely reports
    # "module does not exist" for a module that is plainly installed - it uses
    # one error for both a missing file and a failed dlopen. Both are cured by
    # the same tunable, so set it once here, where the requirement originates,
    # rather than per unit.
    install -d ${D}${sysconfdir}/systemd/system.conf.d
    cat > ${D}${sysconfdir}/systemd/system.conf.d/10-hybris-static-tls.conf <<EOF
[Manager]
DefaultEnvironment=GLIBC_TUNABLES=glibc.rtld.optional_static_tls=8192
EOF
}

FILES:${PN} += "${sysconfdir}/systemd/system.conf.d/10-hybris-static-tls.conf"
