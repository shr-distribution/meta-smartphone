require recipes-kernel/linux/linux.inc
# Options every Halium target needs; see the file for what and why.
require recipes-kernel/linux/halium-kernel.inc
# GCC 15 / PIE build fixes for 3.4 trees.
require recipes-kernel/linux/halium-kernel-3.4.inc

SECTION = "kernel"

# Mark archs/machines that this kernel supports
COMPATIBLE_MACHINE = "^galbi-(d802|ls980)-halium$"

DESCRIPTION = "Linux kernel for the LG G2 (galbi, MSM8974), built from LineageOS' 18.1 \
kernel for it"

#-----------------------------------------------------------------------------
# Source
#-----------------------------------------------------------------------------
# github.com/shr-distribution/linux, branch galbi/3.4/lineage-18.1: LineageOS' kernel for the
# LG MSM8974 phones (github.com/LineageOS/android_kernel_lge_msm8974, branch lineage-18.1, commit
# 7b9e5575a4de, 2021-05-09), the one its LineageOS 18.1 builds of the G2 use, with what this port
# needs applied as commits, each by its own author and cherry-picked with -x from the branches of
# the other 3.4 machines (flo/3.4/lineage-18.1, herrie/hammerhead-3.4-gsi, sm-t520/3.4/lineage-18.1),
# so that the recipe carries no kernel patches:
#
#   - renameat2 (flags 0), which Android 16's bionic needs, clock_gettime64/clock_getres_time64
#     for the time64 glibc, and the GCC 7/8/15 build fixes;
#   - the pid namespace's setns() support and per-namespace ifindex, for the container;
#   - Linux backports 4.2-rc7 built into the kernel for Bluetooth (the 3.4 stack's management
#     interface never answers bluetoothd's discovery), with the L2CAP shutdown fixes;
#   - the cgroup fixes of the other 3.4 Halium kernels (no RCU grace period in rmdir and attach,
#     the releasable flag on cgroup.procs), an ALSA NULL op check, the two ASoC DPCM fixes and the
#     msm_cpp NULL firmware check of the Nexus 5 (the same SoC), and the V4L2 core bits
#     v4l2loopback 0.15.x needs;
#   - FunctionFS AIO, which adbd 35 needs, and the fixes that came with it; binder: the next
#     oneway transaction queued on the process; skb_set_peeked.
#
# The five loop driver fixes those branches carry are in this tree already. Not taken, because
# each fixes something seen on another device in a driver that differs here, and none has been
# seen on a G2: the Nexus 5's msm buf_mgr stale-entry fix and its two qcrypto hash fixes, and the
# SM-T520's bcmdhd multicast-in-suspend filter; and "shmem: use simple_acl_create() in shmem_tmpfile()",
# which is for trees that have the simple_acl API (this one's shmem_tmpfile() uses generic_acl_init()).
#
# Three commits are this branch's own, each a build fix for this configuration: copy_fs_struct was
# exported twice (an error once CONFIG_MODULES is on); the LGE Bluetooth board support (the chip's
# rfkill switch, the pin setup of its UART, bluesleep) depended on CONFIG_BT and is now also offered with
# BACKPORT_BT; and msm_pm_boot_init()'s prototype said __init where the definition says __devinit.
#
# memfd_create is at 385 in this tree's syscall table, and LG's two media syscalls sit at 378 and
# 379. The tree already has binder with hwbinder and vndbinder, ashmem, seccomp, getrandom and
# memfd_create, which its Android 11 build needs.
SRCREV = "f60af9f964daea4577c59f14fc3bdc99853ccc56"

SRC_URI = "git://github.com/shr-distribution/linux.git;branch=galbi/3.4/lineage-18.1;protocol=https \
           file://luneos.cfg \
           git://github.com/LineageOS/android_system_tools_dtbtool.git;branch=lineage-18.1;protocol=https;name=dtbtool;destsuffix=dtbtool \
           "
SRCREV_FORMAT = "default_dtbtool"
SRCREV_dtbtool = "ffd4bcb0e07a135e9bb65b07e33f6c8f5f1c47b9"

LINUX_VERSION = "3.4.113"
PV = "${LINUX_VERSION}+git"
# for bumping PR bump MACHINE_KERNEL_PR in the machine config
inherit machine_kernel_pr

#-----------------------------------------------------------------------------
# Boot image
#-----------------------------------------------------------------------------
# From g2-common's BoardConfigCommon.mk: BOARD_KERNEL_BASE 0x00000000, page size 2048,
# --ramdisk_offset 0x05000000 and --tags_offset 0x00000100, the kernel and second stage at
# mkbootimg's default offsets (0x8000, 0x00f00000); header version 0. BOARD_KERNEL_CMDLINE is
# androidboot.hardware=g2, which the vendor's init.g2.rc is named for.
#
# The two systemd flags have to be here and not only in CONFIG_CMDLINE (which halium-kernel.inc
# also sets): this kernel boots from a device tree, and in 3.4 the DT path uses CONFIG_CMDLINE
# only when the bootloader passes no command line at all (found on the Nexus 5, the same SoC
# and kernel generation).
ANDROID_BOOTIMG_CMDLINE = "androidboot.hardware=g2 systemd.unified_cgroup_hierarchy=0 SYSTEMD_CGROUP_ENABLE_LEGACY_FORCE=1"
ANDROID_BOOTIMG_KERNEL_RAM_BASE = "0x00008000"
ANDROID_BOOTIMG_RAMDISK_RAM_BASE = "0x05000000"
ANDROID_BOOTIMG_SECOND_RAM_BASE = "0x00f00000"
ANDROID_BOOTIMG_TAGS_RAM_BASE = "0x00000100"

inherit kernel_android

# kernel.bbclass sets S = "${STAGING_KERNEL_DIR}", and do_symlink_kernsrc only
# moves the unpacked tree there when the recipe points S somewhere else.
S = "${UNPACKDIR}/${BP}"

FILESEXTRAPATHS:prepend := "${THISDIR}/linux-lg-galbi-halium:"

# lineageos_<model>_defconfig (GALBI_KERNEL_DEFCONFIG, from the machine configuration) is the
# config the LineageOS 18.1 build of that model uses. luneos.cfg is the LuneOS/Halium delta on
# top: later lines win over earlier ones when kconfig reads the concatenation (it warns about
# each override).
do_configure:prepend() {
    [ -f ${S}/arch/arm/configs/${GALBI_KERNEL_DEFCONFIG} ] || bbfatal "no ${GALBI_KERNEL_DEFCONFIG} in this tree"
    cat ${S}/arch/arm/configs/${GALBI_KERNEL_DEFCONFIG} \
        ${UNPACKDIR}/luneos.cfg > ${WORKDIR}/defconfig
}

# The backports' Bluetooth options are not visible to kconfig until BACKPORT_LINUX is set, so the oldconfig
# pass that sets it drops them. Put them back and run oldconfig again until they stay.
do_configure:append() {
    for pass in 1 2 3; do
        grep -E '^(# CONFIG_BT is not set|CONFIG_BACKPORT|CONFIG_CRYPTO_CMAC|CONFIG_LGE_BLUE|CONFIG_BT_MSM_SLEEP)' ${UNPACKDIR}/luneos.cfg >> ${B}/.config
        yes '' | oe_runmake_call -C ${S} O=${B} oldconfig > /dev/null
    done
    grep -q '^CONFIG_BACKPORT_BT_HCIVHCI=y' ${B}/.config || bbfatal "the backports Bluetooth options did not stay in .config"
    grep -q '^CONFIG_LGE_BLUETOOTH=y' ${B}/.config || bbfatal "the Bluetooth board support (LGE_BLUETOOTH) was lost from .config"
    grep -q '^CONFIG_USB_G_ANDROID=y' ${B}/.config || bbfatal "the Android gadget was lost from .config"
    grep -q '^CONFIG_MACH_MSM8974_G2=y' ${B}/.config || bbfatal "the G2 board was lost from .config"
}

do_install:append() {
    # make headers_install leaves kbuild's ..install.cmd bookkeeping behind, and
    # linux.inc ships everything under ${exec_prefix}/src/linux* as kernel-headers.
    # Those files record absolute command lines, which wrynose rejects as
    # "contains reference to TMPDIR [buildpaths]".
    find ${D}${exec_prefix}/src -name '..install.cmd' -delete 2>/dev/null || true
}

#-----------------------------------------------------------------------------
# Device tree: a Qualcomm QCDT image in the boot image
#-----------------------------------------------------------------------------
# The bootloader takes the device tree from a QCDT table placed after the kernel, ramdisk and second
# stage of a version 0 boot image, with its size in the header word that later versions use for
# header_version (offset 40), as on fortuna3g-halium and a3-2015-halium. The LineageOS build makes the
# table itself (BOARD_KERNEL_SEPARATED_DT; device/lge/g2-common/releasetools/mkbootimg.mk): it compiles
# every .dts of the model's directory, which is the kernel configuration's CONFIG_DTS_TARGET (three
# per model, for the SoC revisions v1, v2 and v2.2), with
#   dtc -p 1024 -O dtb
# and packs them with
#   dtbToolLineage -o dt.img -s 2048 -p <kernel out>/scripts/dtc/ <dtb directory>/
# The tool is LineageOS' system/tools/dtbtool (BSD-3-Clause, The Linux Foundation), built here for the
# build host only.
do_compile:append() {
    dts_target=$(sed -n 's/^CONFIG_DTS_TARGET="\(.*\)"$/\1/p' ${B}/.config)
    [ -n "$dts_target" ] || bbfatal "no CONFIG_DTS_TARGET in .config"
    rm -rf ${B}/galbi-dtb
    mkdir -p ${B}/galbi-dtb
    n=0
    for dts in ${S}/arch/arm/boot/dts/$dts_target/*.dts; do
        ${B}/scripts/dtc/dtc -p 1024 -O dtb -o ${B}/galbi-dtb/$(basename $dts .dts).dtb $dts
        n=$(expr $n + 1)
    done
    [ $n -gt 0 ] || bbfatal "no device tree sources in arch/arm/boot/dts/$dts_target"
    ${BUILD_CC} ${BUILD_CFLAGS} ${BUILD_LDFLAGS} -o ${B}/dtbToolLineage ${UNPACKDIR}/dtbtool/dtbtool.c
    ${B}/dtbToolLineage -o ${B}/dt.img -s 2048 -p ${B}/scripts/dtc/ ${B}/galbi-dtb/
    [ "$(head -c 4 ${B}/dt.img)" = "QCDT" ] || bbfatal "dtbToolLineage made no QCDT table"
}

do_deploy[postfuncs] += "galbi_qcdt_bootimg"

# The G2's bootloader only boots an image that ends in the "bump" marker: the LineageOS build runs
# releasetools/open_bump.py over every boot image, which appends these sixteen bytes (lg_magic in that
# script) after the last page.
GALBI_BUMP_MAGIC = "41a9e467744d1d1ba429f2ecea655279"
# BOARD_BOOTIMAGE_PARTITION_SIZE of g2-common.
GALBI_BOOT_PARTITION_SIZE = "16777216"

python galbi_qcdt_bootimg() {
    import hashlib, os, struct

    qcdt = open(os.path.join(d.getVar("B"), "dt.img"), "rb").read()
    if qcdt[:4] != b"QCDT":
        bb.fatal("dt.img is not a QCDT table")
    bump = bytes.fromhex(d.getVar("GALBI_BUMP_MAGIC"))
    limit = int(d.getVar("GALBI_BOOT_PARTITION_SIZE"))

    deploydir = d.getVar("DEPLOYDIR")
    for t in d.getVar("KERNEL_IMAGETYPES").split():
        path = os.path.join(deploydir, "%s-%s.fastboot" % (t, d.getVar("KERNEL_IMAGE_NAME")))
        img = bytearray(open(path, "rb").read())
        if img[:8] != b"ANDROID!":
            bb.fatal("%s is not an Android boot image" % path)
        ksize, _, rsize, _, ssize, _, _, page, dtsize = struct.unpack_from("<9I", img, 8)
        if dtsize:
            bb.fatal("%s already has a header version or dt size (%d) at offset 40" % (path, dtsize))
        pages = lambda n: (n + page - 1) // page * page
        end = page + pages(ksize) + pages(rsize) + pages(ssize)
        sections = [bytes(img[page:page + ksize]),
                    bytes(img[page + pages(ksize):page + pages(ksize) + rsize]),
                    bytes(img[page + pages(ksize) + pages(rsize):page + pages(ksize) + pages(rsize) + ssize]),
                    qcdt]
        # The image id is the sha1 over each section and its size, the dt included, as
        # LineageOS' mkbootimg computes it.
        sha = hashlib.sha1()
        for s in sections:
            sha.update(s)
            sha.update(struct.pack("<I", len(s)))
        struct.pack_into("<I", img, 40, len(qcdt))
        img[576:608] = sha.digest() + b"\0" * 12
        out = bytes(img[:end]) + qcdt + b"\0" * (-len(qcdt) % page) + bump
        if len(out) > limit:
            bb.fatal("%s is %d bytes, the boot partition holds %d" % (path, len(out), limit))
        with open(path, "wb") as f:
            f.write(out)
        bb.note("Added the %d byte QCDT table and the bump marker to %s (%d bytes)" % (len(qcdt), path, len(out)))
}
