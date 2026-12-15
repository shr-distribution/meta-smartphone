# Google's prebuilt Rust toolchain (platform/prebuilts/rust, linux-x86/<ver>),
# pinned by commit, for Android kernels built with CONFIG_RUST=y (android16-6.12
# onwards). Like android-clang.inc, and for the same reason: Rust objects go into
# the GKI image, and the KMI was built with this compiler, not OE's rust-native.
# The bundle also carries lib/rustlib/src/rust/library, the core/alloc sources
# the kernel builds itself from (RUST_LIB_SRC).
#
# Shallow, by commit, checking out only linux-x86/<ver>. x86-64 build hosts only.

SUMMARY = "Prebuilt Android Rust ${ANDROID_RUST_VERSION} (AOSP prebuilts/rust)"
HOMEPAGE = "https://android.googlesource.com/platform/prebuilts/rust/"
LICENSE = "Apache-2.0 | MIT"
# md5s checked against the files at 5c78b1e6 (8 Dec 2026).
LIC_FILES_CHKSUM = "file://share/doc/rustc/LICENSE-APACHE;md5=22a53954e4e0ec258dfce4391e905dac \
                    file://share/doc/rustc/LICENSE-MIT;md5=b377b220f43d747efdec40d69fcaa69d"

# Set by the version recipe: the linux-x86/<ver> directory and a commit of the
# prebuilts repository that has it.
ANDROID_RUST_VERSION ?= ""

SRC_URI = "git://android.googlesource.com/platform/prebuilts/rust;protocol=https;nobranch=1;subpath=linux-x86/${ANDROID_RUST_VERSION};destsuffix=rust-${ANDROID_RUST_VERSION}"
S = "${UNPACKDIR}/rust-${ANDROID_RUST_VERSION}"

BB_GIT_SHALLOW = "1"
BB_GIT_SHALLOW_DEPTH = "1"

inherit native

COMPATIBLE_HOST = "x86_64.*-linux"
INHIBIT_DEFAULT_DEPS = "1"
EXCLUDE_FROM_WORLD = "1"

do_configure[noexec] = "1"
do_compile[noexec] = "1"

# ${STAGING_LIBDIR_NATIVE}/android-rust/<ver>, where lib/halium/gkiclang.py looks.
do_install() {
    install -d ${D}${libdir}/android-rust
    cp -R --no-dereference --preserve=mode,links,timestamps ${S} \
        ${D}${libdir}/android-rust/${ANDROID_RUST_VERSION}
    rm -rf ${D}${libdir}/android-rust/${ANDROID_RUST_VERSION}/.git
}

INHIBIT_SYSROOT_STRIP = "1"
SYSROOT_PREPROCESS_FUNCS:remove = "relocatable_binaries_preprocess"
