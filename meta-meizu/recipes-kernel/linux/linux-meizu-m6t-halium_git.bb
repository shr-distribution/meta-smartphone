require recipes-kernel/linux/linux.inc
require recipes-kernel/linux/halium-kernel.inc
require recipes-kernel/linux/waydroid-kernel.inc

SECTION = "kernel"

# Mark archs/machines that this kernel supports. The arm64 kernel and the
# boot.img it assembles are built on the m6t-halium-kernel machine; the 32-bit
# userland is the separate m6t-halium machine. See both machine .conf files.
COMPATIBLE_MACHINE = "^m6t-halium-kernel$"

DESCRIPTION = "Linux kernel for the Meizu M6T (MediaTek MT6750, board \
wt6750_66_b_n) - the ReMeizu MT6750 3.18 tree with the M6T boot fixes"

DEPENDS += "openssl-native"
DEPENDS += "libgcc"

# The kernel's own build target emits an appended-DTB image (Image.gz-dtb from
# CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE), so KERNEL_DEVICETREE stays unset - see
# kernel_android.bbclass.
KERNEL_IMAGETYPE = "Image.gz-dtb"

# Boot image geometry read from the stock M6T boot.bin header (header v0).
ANDROID_BOOTIMG_CMDLINE = "bootopt=64S3,32N2,64N2 androidboot.selinux=permissive no_charger_mode initrd_log_fail initrd_log_part=cache"
ANDROID_BOOTIMG_KERNEL_RAM_BASE = "0x40080000"
ANDROID_BOOTIMG_RAMDISK_RAM_BASE = "0x45000000"
ANDROID_BOOTIMG_SECOND_RAM_BASE = "0x40f00000"
ANDROID_BOOTIMG_TAGS_RAM_BASE = "0x44000000"
ANDROID_BOOTIMG_HEADER_VERSION = "0"
ANDROID_BOOTIMG_PAGESIZE = "2048"

inherit kernel_android pkgconfig

# Build straight from the local working tree (not yet pushed to
# shr-distribution/linux); externalsrc avoids committing 156 WIP files.
inherit externalsrc
EXTERNALSRC = "/home/herrie/claude-scratch/meizu-m6t/remeizu/android_kernel_meizu_m6/kernel-3.18"
EXTERNALSRC_BUILD = "${WORKDIR}/build"

# The four boot-enabling fixes. Two are source edits already in the tree
# (ram_console_init field-order; mt_dcm_init skip). Two are compiler flags:
#   -fno-store-merging : GCC 15 merged adjacent stores into an unaligned 64-bit
#                        write to the Device-mapped ram_console buffer.
#   -mstrict-align     : stop GCC emitting any unaligned Device-memory access.
KCFLAGS = "-Wno-error -mno-outline-atomics -fno-tree-loop-distribute-patterns -fno-store-merging -mstrict-align"
EXTRA_OEMAKE:append = ' KCFLAGS="${KCFLAGS}"'

# arch/arm64/Makefile links the target libgcc via
#   LIBGCC := $(shell $(CC) ... -print-libgcc-file-name)
# but the gcc-cross in recipe-sysroot-native does not carry a libgcc.a, and the
# reproducible-build -ffile-prefix-map flags in KERNEL_CC rewrite the path it
# prints anyway. DEPENDS on libgcc stages the target archive into recipe-sysroot;
# override LIBGCC on the make command line (wins over the Makefile's :=) with the
# staged path, resolving the gcc-version directory at task time.
LIBGCC_STAGED = "${@' '.join(__import__('glob').glob(d.getVar('STAGING_LIBDIR') + '/' + d.getVar('TARGET_SYS') + '/*/libgcc.a'))}"
EXTRA_OEMAKE:append = " LIBGCC=${LIBGCC_STAGED}"

LINUX_VERSION = "3.18.140"
PV = "${LINUX_VERSION}+git"
inherit machine_kernel_pr

do_configure:prepend() {
    cp -v -f ${S}/arch/arm64/configs/meizu_m6t_noMMC_defconfig ${WORKDIR}/defconfig
}

do_install:append() {
    # headers_install leaves kbuild's ..install.cmd bookkeeping behind, and
    # linux.inc ships everything under ${exec_prefix}/src/linux* as
    # kernel-headers. Those files record absolute build paths, which wrynose QA
    # rejects as "contains reference to TMPDIR [buildpaths]".
    find ${D}${exec_prefix}/src -name '..install.cmd' -delete 2>/dev/null || true
}
