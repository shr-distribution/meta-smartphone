SUMMARY = "Symbols the Meizu M6T's vendor libraries expect from older Android libraries"
DESCRIPTION = "Small shared libraries that android-system-image-m6t-halium-gsi puts into the vendor image, so \
that the MT6750 graphics, picture-quality, audio, radio and GPS libraries (Android 7) load against the VNDK 28 snapshot \
of the GSI. See the comments in the sources for which library needs what."
LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/Apache-2.0;md5=89aea4e17d99a7cacdbeed46a0096b10"

# Mangled names, structure layouts and run-time ABI helpers of 32-bit ARM.
COMPATIBLE_HOST = "arm.*-linux"

SRC_URI = " \
    file://mtk_hwc_shim.c \
    file://mtk_compat.c \
    file://permcache_shim.c \
    file://ril_net_shim.c \
    file://gps_shim.c \
"

S = "${UNPACKDIR}"

# They run on bionic: no libc and no C++ runtime of ours to link, what they import (memcpy, dlopen) is
# resolved by the vendor's own loader. libgcc only has the 64-bit shifts, kept local.
build_shim() {
    lib=$1
    shift
    ${CC} ${CFLAGS} -O2 -fPIC -ffreestanding -fno-stack-protector -fvisibility=hidden \
        -nostdlib -shared -Wl,-soname,$lib -Wl,--hash-style=both -Wl,-z,noexecstack \
        -o ${B}/$lib "$@" -lgcc -Wl,--exclude-libs,ALL
}

do_compile() {
    build_shim libmtk_hwc_shim.so ${UNPACKDIR}/mtk_hwc_shim.c ${UNPACKDIR}/mtk_compat.c
    build_shim libmali_compat.so ${UNPACKDIR}/mtk_compat.c
    build_shim libpermcache_shim.so ${UNPACKDIR}/permcache_shim.c
    build_shim libm6t_ril_shim.so ${UNPACKDIR}/ril_net_shim.c
    build_shim libm6t_gps_shim.so ${UNPACKDIR}/gps_shim.c
}

# Out of the usual library directory and out of every image: only the vendor image recipe reads them, from
# the sysroot.
do_install() {
    install -d ${D}${libdir}/m6t-vendor-shims
    for lib in libmtk_hwc_shim.so libmali_compat.so libpermcache_shim.so libm6t_ril_shim.so libm6t_gps_shim.so; do
        install -m 0644 ${B}/$lib ${D}${libdir}/m6t-vendor-shims/$lib
    done
}

FILES:${PN} = "${libdir}/m6t-vendor-shims"
FILES:${PN}-dev = ""
INSANE_SKIP:${PN} = "ldflags dev-so file-rdeps"
EXCLUDE_FROM_SHLIBS = "1"
