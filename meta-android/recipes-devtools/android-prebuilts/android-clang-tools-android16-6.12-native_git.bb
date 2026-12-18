# Google's clang-tools prebuilts (platform/prebuilts/clang-tools, linux-x86/),
# for bin/bindgen: a CONFIG_RUST=y kernel generates its Rust bindings with it.
# Tip of main-kernel-2025, which the common-android16-6.12 kernel manifest
# follows (cubs). Staged whole: bin/ runs against lib64/ through $ORIGIN.
SUMMARY = "Prebuilt Android clang-tools (AOSP prebuilts/clang-tools), for bindgen"
HOMEPAGE = "https://android.googlesource.com/platform/prebuilts/clang-tools/"
# bindgen is BSD-3-Clause; the bundle carries no licence file of its own and
# nothing from it is installed on the target.
LICENSE = "BSD-3-Clause"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/BSD-3-Clause;md5=550794465ba0ec5312d6919e203a55f9"

ANDROID_CLANG_TOOLS_NAME = "android16-6.12"
PV = "0+git"
SRCREV = "c03d5bc912878cdcbdc38fcb003e94116b978956"

SRC_URI = "git://android.googlesource.com/platform/prebuilts/clang-tools;protocol=https;nobranch=1;subpath=linux-x86;destsuffix=linux-x86"
S = "${UNPACKDIR}/linux-x86"

BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"

inherit native

COMPATIBLE_HOST = "x86_64.*-linux"
INHIBIT_DEFAULT_DEPS = "1"
EXCLUDE_FROM_WORLD = "1"

do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
    install -d ${D}${libdir}/android-clang-tools
    cp -R --no-dereference --preserve=mode,links,timestamps ${S} \
        ${D}${libdir}/android-clang-tools/${ANDROID_CLANG_TOOLS_NAME}
    rm -rf ${D}${libdir}/android-clang-tools/${ANDROID_CLANG_TOOLS_NAME}/.git
}

INHIBIT_SYSROOT_STRIP = "1"
SYSROOT_PREPROCESS_FUNCS:remove = "relocatable_binaries_preprocess"
