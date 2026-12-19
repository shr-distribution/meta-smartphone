SUMMARY = "Android 17 builds of GSI libraries, for an Android 17 vendor under the Halium 16 GSI"
DESCRIPTION = "Binds Android 17's libcamera_metadata.so over the Halium 16 GSI's \
before the Android container starts, when the vendor is Android 17 or newer and \
the GSI older. Without it the Pixel camera HAL of an Android 17 vendor reports \
no camera. See 47-gsi-library-overrides."
HOMEPAGE = "https://android.googlesource.com/platform/system/media/+/refs/tags/android-17.0.0_r2/camera/"
LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/Apache-2.0;md5=89aea4e17d99a7cacdbeed46a0096b10"

# libcamera_metadata.so is bionic code, prebuilt with the Android NDK from AOSP
# android-17.0.0_r2 (system/media db3f396719824a3a68b3722767f1d6682b5355d5) by
# build-libcamera_metadata.sh next to it, which gives the same file:
# sha256 d3a28a94fffc5e03633a52ecfcf5750454b8673e825de3e31f78643aa3315fd9.
# It exports the Android 16 library's 48 functions and needs only the GSI's
# liblog, libc and libdl. Drop this recipe once the GSI is rebuilt with
# Android 17's camera metadata.
SRC_URI = " \
    file://libcamera_metadata.so \
    file://47-gsi-library-overrides \
"

S = "${UNPACKDIR}"

COMPATIBLE_HOST = "aarch64.*-linux.*"

OVERRIDES_DIR = "${libdir}/android-gsi-overrides"

do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
    install -d ${D}${OVERRIDES_DIR}/37/system/lib64
    install -m 0644 ${UNPACKDIR}/libcamera_metadata.so ${D}${OVERRIDES_DIR}/37/system/lib64/

    install -d ${D}${localstatedir}/lib/lxc/android/pre-start.d
    sed 's|@OVERRIDES@|${OVERRIDES_DIR}|' ${UNPACKDIR}/47-gsi-library-overrides \
        > ${D}${localstatedir}/lib/lxc/android/pre-start.d/47-gsi-library-overrides
    chmod 0755 ${D}${localstatedir}/lib/lxc/android/pre-start.d/47-gsi-library-overrides
}

FILES:${PN} = "${OVERRIDES_DIR} ${localstatedir}/lib/lxc/android/pre-start.d"
RDEPENDS:${PN} = "android-system"

# A bionic library for the Android container, not for anything on the host:
# keep it as built, out of the host's shared-library provides and dependencies.
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"
INHIBIT_SYSROOT_STRIP = "1"
PRIVATE_LIBS = "libcamera_metadata.so"
SKIP_FILEDEPS:${PN} = "1"
INSANE_SKIP:${PN} += "already-stripped ldflags libdir"
