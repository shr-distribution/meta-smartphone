SUMMARY = "Symbols the Galaxy Tab S2 8.0's vendor libraries expect from older Android libraries"
DESCRIPTION = "Small shared libraries that android-system-image-gts28vewifi puts into the vendor image, so \
that the composer HAL loads without the Android 11 libmedia, and the camera daemon without the Android 11 \
libandroid. See the comments in the sources."
LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/Apache-2.0;md5=89aea4e17d99a7cacdbeed46a0096b10"

COMPATIBLE_HOST = "aarch64.*-linux"

SRC_URI = "file://hwc_media_shim.c file://camera_android_shim.c"

# The camera daemon is 32-bit, which our arm64 compiler cannot target; clang can.
DEPENDS += "clang-native lld-native"

S = "${UNPACKDIR}"

# As m6t-vendor-shims: it runs on bionic, so there is no libc and no C++ runtime of ours to link.
do_compile() {
    ${CC} ${CFLAGS} -O2 -fPIC -ffreestanding -fno-stack-protector -fvisibility=hidden \
        -nostdlib -shared -Wl,-soname,libgts28vewifi_hwc_shim.so -Wl,--hash-style=both -Wl,-z,noexecstack \
        -o ${B}/libgts28vewifi_hwc_shim.so ${UNPACKDIR}/hwc_media_shim.c

    ${STAGING_BINDIR_NATIVE}/clang --target=armv7a-linux-androideabi29 -fuse-ld=lld \
        -O2 -fPIC -ffreestanding -fno-stack-protector -fvisibility=hidden -Wall -Wextra -Werror \
        -nostdlib -shared -Wl,-soname,libandroid.so -Wl,--hash-style=both -Wl,-z,noexecstack \
        -o ${B}/libandroid.so ${UNPACKDIR}/camera_android_shim.c
}

# Out of the usual library directory and out of every image: only the vendor image recipe reads it, from
# the sysroot.
do_install() {
    install -d ${D}${libdir}/gts28vewifi-vendor-shims
    install -m 0644 ${B}/libgts28vewifi_hwc_shim.so ${D}${libdir}/gts28vewifi-vendor-shims/
    install -D -m 0644 ${B}/libandroid.so ${D}${libdir}/gts28vewifi-vendor-shims/camera/libandroid.so
}

# Our strip does not know 32-bit ARM.
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
INHIBIT_SYSROOT_STRIP = "1"

FILES:${PN} = "${libdir}/gts28vewifi-vendor-shims"
FILES:${PN}-dev = ""
INSANE_SKIP:${PN} = "ldflags dev-so file-rdeps arch"
EXCLUDE_FROM_SHLIBS = "1"
