SUMMARY = "Android Common Kernel (GKI) android16-6.12, with the LuneOS config fragment"
DESCRIPTION = "\
One kernel per KMI, not per device: android16-6.12 serves every device whose \
vendor modules were built against that KMI - the Google Pixel 11 (cubs, \
Tensor G6) today. \
\
The android16-6.12 sibling of linux-halium-gki_6.1.bb; read that recipe for \
why this is built with Google's pinned toolchain and plain kbuild rather than \
the OE cross toolchain. Two things are new on this KMI: the kernel has Rust \
in it (CONFIG_RUST=y), so Google's rustc and bindgen are pinned as well, and \
the exported symbols' CRCs come from DWARF (CONFIG_GENDWARFKSYMS) instead of \
genksyms. \
\
KMI checked on 14 Dec 2026: against the stock 4 KiB-page modules of \
cp4a.261205.008.b2 and of cp4a.261105.040.d1 (vendor_kernel_boot 199, \
vendor_dlkm 122 outside 16k-mode/, system_dlkm 71; 391 names, zsmalloc.ko \
in two places) plus our hci_vhci.ko, \
this recipe's Module.symvers gives 0 CRC mismatches and 0 unresolved \
symbols (24,980 symbol uses). Not yet booted on a device. \
"
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"

# The toolchain the stock cubs kernel was built with. Its version string reads
# "Android (14043575, +pgo, +bolt, +lto, +mlgo, based on r536225) clang version
# 19.0.1 (https://android.googlesource.com/toolchain/llvm-project
# b3a530ec6537146650e42be89f1089e9a3588460)"; build.config.constants at the
# stock commit says CLANG_VERSION=r536225 and RUSTC_VERSION=1.82.0.p2, and its
# IKCONFIG CONFIG_PAHOLE_VERSION=125. do_configure checks all three.
GKI_CLANG_VERSION ?= "r536225"
GKI_CLANG_LLVM_SHA = "b3a530ec6537146650e42be89f1089e9a3588460"
GKI_BUILD_TOOLS ?= "android16-6.12"
GKI_REQUIRE_PAHOLE = "1"
GKI_RUST_VERSION ?= "1.82.0.p2"
GKI_CLANG_TOOLS ?= "android16-6.12"

# The fragment is per KMI, so it lives in its own directory ahead of the 6.1
# recipe's files/.
FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-6.12:"

SRC_URI = "\
    git://android.googlesource.com/kernel/common;protocol=https;nobranch=1;name=kernel \
    file://luneos_defconfig \
"
KMI_BRANCH ?= "android16-6.12"
# The exact commit of the stock cubs kernel in cp4a.261205.008.b2:
# 6.12.81-android16-6-gda51e9e59a3c-ab16583845-4k (2026-10-13). No release tag
# contains it yet (8 Dec 2026), hence nobranch=1, as in the 6.1 and 6.6
# recipes. cp4a.261105.040.d1 runs f5369e7496cb on the same KMI generation.
SRCREV_kernel = "da51e9e59a3c22ef95609bd38cbf50064ae62f45"
SRCREV_FORMAT = "kernel"

PV = "6.12.81+git"
B = "${WORKDIR}/build"

# "0" builds gki_defconfig verbatim - the stock configuration - as the control
# experiment for a failing KMI check.
LUNEOS_KERNEL_FRAGMENT ?= "1"

DEPENDS = "elfutils-native openssl-native bc-native bison-native flex-native lz4-native python3-native"

inherit deploy gki-clang

COMPATIBLE_MACHINE = "^(cubs)$"
PACKAGE_ARCH = "${MACHINE_ARCH}"
INHIBIT_DEFAULT_DEPS = "1"
EXCLUDE_FROM_WORLD = "1"

gki_clear_oe_env() {
    unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS RUSTFLAGS
    unset CC CXX CPP LD AR NM STRIP OBJCOPY OBJDUMP RANLIB READELF
    unset HOSTCC HOSTCXX BUILD_CC BUILD_CXX MACHINE
    unset RUSTC RUST_TARGET_PATH CARGO CARGO_HOME
    export LIBCLANG_PATH="${@gki_libclang_path(d)}"
    # Two settings Kleaf exports for every GKI build (kernel/build at
    # main-kernel-2025: _setup_env.sh and kleaf/impl/kernel_env.bzl), without
    # which the stock modules do not load. Measured on cubs:
    #  - the kABI rules in android_kabi.h (reserved padding, declonly, ...)
    #    only count with gendwarfksyms --stable; without it 2606 of the 3848
    #    vmlinux symbols the stock modules use had a different CRC.
    #  - rustc hashes its version string into every crate's symbol names;
    #    Kleaf pins it, so without this all of rust_binder.ko's imports from
    #    the kernel and core crates were unresolved.
    export KBUILD_GENDWARFKSYMS_STABLE=1
    export RUSTC_FORCE_RUSTC_VERSION=rustc-android
}

KERNEL_MAKE = "make -C ${S} O=${B} LLVM=1 LLVM_IAS=1 ARCH=arm64 ${@gki_rust_make_args(d)}"

do_configure() {
    gki_clear_oe_env
    export PATH="${@gki_clang_bin(d)}:$PATH"

    # The right Clang release is not enough: Android rebuilds a release with
    # cherry-picks, and the stock kernel names the exact llvm-project commit.
    clang --version | grep -q "${GKI_CLANG_LLVM_SHA}" || \
        bbfatal "clang is not the stock cubs kernel's (llvm-project ${GKI_CLANG_LLVM_SHA}): $(clang --version | head -1)"

    mkdir -p ${B}
    # Rust is enabled by Kconfig only when the toolchain is usable
    # (RUST_IS_AVAILABLE); say why here rather than let it drop out.
    ${KERNEL_MAKE} rustavailable
    ${KERNEL_MAKE} gki_defconfig
    if [ "${LUNEOS_KERNEL_FRAGMENT}" = "1" ]; then
        ${S}/scripts/kconfig/merge_config.sh -m -O ${B} \
            ${B}/.config ${UNPACKDIR}/luneos_defconfig
    else
        bbwarn "LUNEOS_KERNEL_FRAGMENT=0: building the stock gki_defconfig (KMI baseline), not a LuneOS kernel"
    fi
    ${KERNEL_MAKE} olddefconfig

    # kconfig drops toolchain-probed symbols silently. Each of these changes
    # the KMI if it goes missing: struct module without BTF_MODULES, every
    # Rust export without RUST, every CRC without GENDWARFKSYMS.
    for want in CONFIG_DEBUG_INFO_BTF_MODULES=y CONFIG_RUST=y CONFIG_GENDWARFKSYMS=y \
                CONFIG_CLANG_VERSION=190001 CONFIG_RUSTC_VERSION=108200 CONFIG_PAHOLE_VERSION=125; do
        grep -qx "$want" ${B}/.config || \
            bbfatal "$want is not in .config ($(grep "^${want%%=*}=" ${B}/.config || echo unset)); the stock cubs kernel has it"
    done
    if [ "${LUNEOS_KERNEL_FRAGMENT}" = "1" ]; then
        missing=$(grep -E '^(# )?CONFIG_[A-Za-z0-9_]+[= ]' ${UNPACKDIR}/luneos_defconfig | \
            while read -r line; do
                grep -qxF "$line" ${B}/.config || echo "$line"
            done)
        [ -z "$missing" ] || \
            bbfatal "luneos_defconfig lines that did not survive into .config: $missing"
        # A derived option, so the line check above cannot see it: with it on,
        # the stock (unsigned, to us) vendor modules may fail with -EACCES.
        ! grep -q '^CONFIG_MODULE_SIG_PROTECT=y$' ${B}/.config || \
            bbfatal "CONFIG_MODULE_SIG_PROTECT is on; the stock vendor modules count as unsigned against this kernel"
    fi
}

# Optional initramfs debug shell that the kernel always stops in, off by
# default; see linux-halium-gki_6.1.bb.
#
#   CONF=$(mktemp --suffix=.conf); echo 'LUNEOS_ENABLE_ADB = "1"' > $CONF
#   MACHINE=<machine> bitbake -R $CONF luneos-bootimg-gki
LUNEOS_ENABLE_ADB ??= "0"

do_configure:append() {
    if [ "${LUNEOS_ENABLE_ADB}" = "1" ]; then
        cmdline=$(sed -n 's/^CONFIG_CMDLINE="\(.*\)"$/\1/p' ${B}/.config)
        ${S}/scripts/config --file ${B}/.config --set-str CMDLINE "${cmdline:+$cmdline }enable_adb"
        ${KERNEL_MAKE} olddefconfig
        grep -q '^CONFIG_CMDLINE=".*enable_adb"$' ${B}/.config || \
            bbfatal "LUNEOS_ENABLE_ADB=1 but enable_adb is not in CONFIG_CMDLINE"
    fi
}

do_compile() {
    gki_clear_oe_env
    export PATH="${@gki_clang_bin(d)}:$PATH"
    # Host tools (resolve_btfids, gendwarfksyms) build against elfutils from
    # the native sysroot; -idirafter so it cannot shadow tools/include.
    ${KERNEL_MAKE} -j${@oe.utils.cpu_count()} \
        HOSTCFLAGS="-idirafter ${STAGING_INCDIR_NATIVE} -Wno-incompatible-pointer-types-discards-qualifiers" \
        HOSTLDFLAGS="-L${STAGING_LIBDIR_NATIVE} -Wl,-rpath,${STAGING_LIBDIR_NATIVE}" \
        Image.lz4 modules
}

do_install[noexec] = "1"

do_deploy() {
    install -d ${DEPLOYDIR}
    # LZ4, like the stock cubs boot.img kernel.
    install -m 0644 ${B}/arch/arm64/boot/Image.lz4 ${DEPLOYDIR}/Image.lz4
    # The input to the KMI check; keep it next to the image.
    install -m 0644 ${B}/Module.symvers ${DEPLOYDIR}/Module.symvers
    install -m 0644 ${B}/.config ${DEPLOYDIR}/kernel-config
    install -m 0644 ${B}/include/config/kernel.release ${DEPLOYDIR}/kernel.release
    # The one module LuneOS needs that stock system_dlkm lacks (gki-hci-vhci).
    if grep -q '^CONFIG_BT_HCIVHCI=m$' ${B}/.config; then
        install -d ${DEPLOYDIR}/modules
        install -m 0644 ${B}/drivers/bluetooth/hci_vhci.ko ${DEPLOYDIR}/modules/hci_vhci.ko
    fi
}
addtask deploy after do_compile before do_build
