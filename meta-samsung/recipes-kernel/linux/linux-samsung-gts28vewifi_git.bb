require recipes-kernel/linux/linux.inc
require recipes-kernel/linux/halium-kernel.inc
# The C standard, no-PIE and host tool fixes of the old Halium kernels, as for a3-2015-halium. Its
# renameat2 patch is only for machines that set HALIUM_LEGACY_GSI; this recipe carries its own.
require recipes-kernel/linux/halium-kernel-3.4.inc
# Waydroid's own binder nodes and network options; 3.10 has no binderfs.
require recipes-kernel/linux/waydroid-kernel.inc
# Without the memory cgroup controller the include turns on: mm/memcontrol.c of this tree does not compile
# (mem_cgroup_allow_attach is there twice), and it is for cgroup v2, which 3.10 does not have.
gts28vewifi_no_memcg() {
    sed -i '/CONFIG_MEMCG[_A-Z]*[ =]/d' ${B}/.config
    echo '# CONFIG_MEMCG is not set' >> ${B}/.config
    oe_runmake_call -C ${S} O=${B} olddefconfig || oe_runmake -C ${S} O=${B} oldnoconfig
    ! grep -q '^CONFIG_MEMCG=y' ${B}/.config || bbfatal "CONFIG_MEMCG is still on"
}
do_configure[postfuncs] += "gts28vewifi_no_memcg"

# KERNEL_DEBUG_BOOT_TO_ADB = "1" in conf/local.conf builds a debug kernel that stops every boot in
# the initramfs debug shell.
KERNEL_DEBUG_BOOT_TO_ADB ??= "0"

SECTION = "kernel"
COMPATIBLE_MACHINE = "^gts28vewifi$"

DESCRIPTION = "Linux kernel for the Samsung Galaxy Tab S2 8.0 Wi-Fi 2016 (SM-T713, MSM8976) on Halium"

# As linux-lg-bullhead-halium: the arm64 Makefile of 3.10 links libgcc.a, which a kernel recipe's
# sysroot does not have.
DEPENDS:append:aarch64 = " libgcc"
KERNEL_CC:append:aarch64 = " ${TOOLCHAIN_OPTIONS}"
KERNEL_LD:append:aarch64 = " ${TOOLCHAIN_OPTIONS}"

# GCC 15 merges neighbouring stores into one unaligned store, which faults on Device memory. The first boot
# died of it at 0.46 s, in sec_debug_summary_set_rtb_info(), writing to smem. As linux-meizu-m6t-halium.
# -fno-aggressive-loop-optimizations: GCC 15 drops the end check of a loop that reads past the end of its table,
# and the loop never stops. The second boot died of that at 0.98 s, in the diag driver (patch 0014).
KCFLAGS = "-fno-store-merging -mstrict-align -fno-tree-loop-distribute-patterns -fno-aggressive-loop-optimizations"
EXTRA_OEMAKE:append = ' KCFLAGS="${KCFLAGS}"'

# The tree's dtc defines yylloc twice, which a host GCC from 10 on rejects at link time.
BUILD_CFLAGS:append = " -fcommon"

#-----------------------------------------------------------------------------
# Source
#-----------------------------------------------------------------------------
# github.com/ttabouch12/android_kernel_samsung_msm8976, branch t813-performance: 3.10.108 for the whole
# gts2 family of 2016. Its last commit is tuned on the SM-T813; the undervolt parameters it adds
# (cpr-regulator uv_apc0/uv_apc1, cpr2-gfx-regulator uv_permille) default to 0, and its device tree
# override is included by no SM-T713 device tree. The four SM-T713 device trees come out identical
# to those of LineageOS 18.1 (20260804).
#
# Patches: MemAvailable, nf_conntrack slab names and ptmx (from the a3-2015 branch of
# shr-distribution/linux); ipc_router net_raw, android_usb "ffs", cpuset, the GID capabilities,
# execveat and the two qcacld ones (from its bullhead branch); renameat2.
SRCREV = "3134072240ab4f7f95eda15a3c604aec3cdcc1db"
SRC_URI = "git://github.com/ttabouch12/android_kernel_samsung_msm8976.git;branch=t813-performance;protocol=https \
           file://0001-mm-add-MemAvailable-to-proc-meminfo.patch \
           file://0002-netfilter-nf_conntrack-number-the-per-net-slab-cache.patch \
           file://0003-pty-open-a-ptmx-outside-devpts-on-the-devpts-beside-.patch \
           file://0004-net-ipc_router-let-group-net_raw-bind-without-parano.patch \
           file://0005-usb-gadget-android-treat-ffs-as-the-first-FunctionFS.patch \
           file://0006-cpuset-limit-the-root-s-cpus_requested-to-the-possib.patch \
           file://0007-Introduce-the-SECURITY_ANDROID_GID_CAPABILITIES-opti.patch \
           file://0008-Select-SECURITY_ANDROID_GID_CAPABILITIES-when-enabli.patch \
           file://0009-qcacld-2.0-drop-Werror-from-the-Kbuild.patch \
           file://0010-qcacld-2.0-do-not-advertise-firmware-BSS-selection-t.patch \
           file://0011-vfs-add-renameat2-with-RENAME_NOREPLACE-wire-it-up-o.patch \
           file://0012-fs-add-execveat-through-proc-self-fd.patch \
           file://0013-arm64-mm-spell-the-.text.init-section-flags-the-way-.patch \
           file://0014-diag-stop-the-peripheral-loops-at-NUM_PERIPHERALS.patch \
           file://0015-battery-sm5703_fuelgauge-report-no-data-for-energy_n.patch \
           file://0016-power_supply-do-not-tie-a-failed-property-to-the-dev.patch \
           file://0017-iio-st_lsm6ds3-drop-the-self_test_run-attribute-of-t.patch \
           file://0018-qcacld-2.0-do-not-unload-the-built-in-driver-when-it.patch \
           file://0019-iio-st_lsm6ds3-cm3323-measure-when-a-raw-file-is-rea.patch \
           file://0020-qcacld-2.0-give-the-firmware-a-changed-MAC-address.patch \
           file://0021-Input-tc350k-report-KEY_APPSELECT-take-any-brightnes.patch \
           file://0022-power-reset-msm-restart-with-a-reason-when-none-is-g.patch \
           file://0023-Input-tc350k-offer-the-key-lights-as-a-notification-.patch \
           file://0024-iio-yas539-measure-when-a-raw-file-is-read.patch \
           file://0025-blk-cgroup-skip-the-root-blkg-when-no-policy-is-acti.patch \
           file://0026-fingerprint-vfs7xxx-look-the-HAL-up-in-its-own-PID-n.patch \
           file://0027-binfmt_elf-fix-calculations-for-bss-padding.patch \
           file://0028-msm-mdss-restore-pingpong-split-after-a-power-collap.patch \
           file://0029-msm-mdss-dsi-set-the-PHY-regulator-up-again-when-it-.patch \
           file://0030-msm-mdss-samsung-keep-sending-commands-to-panels-wit.patch \
           file://0031-Input-tc350k-leave-out-LED-commands-that-change-noth.patch \
           file://0032-ARM-dts-msm-AMS801HK01-the-brightest-level-is-255.patch \
           file://luneos.cfg \
           "

LINUX_VERSION = "3.10.108"
PV = "${LINUX_VERSION}+git"
# for bumping PR bump MACHINE_KERNEL_PR in the machine config
inherit machine_kernel_pr

#-----------------------------------------------------------------------------
# Boot image
#-----------------------------------------------------------------------------
# Header version 0, page size 2048 and addresses as in the boot.img of LineageOS 18.1 (20260804).
# Its command line, without console=null, earlyprintk and buildvariant, plus permissive SELinux.
# lpm_levels.sleep_disabled=1 stays for bring-up.
ANDROID_BOOTIMG_CMDLINE = "androidboot.hardware=qcom androidboot.wificountrycode=00 msm_rtb.filter=0x237 ehci-hcd.park=3 androidboot.bootdevice=7824900.sdhci lpm_levels.sleep_disabled=1 androidboot.selinux=permissive loop.max_part=7"
# The os_version word (11.0.0, 2026-08) and the board name of that boot.img. On the SM-T520 an image with
# os_version 0 and no command line never ran (sm-t520-STATUS.md); not known to matter here.
ANDROID_BOOTIMG_OS_VERSION = "0x160001a8"
GTS28VEWIFI_BOOTIMG_NAME = "FPRPG21W000KU"
ANDROID_BOOTIMG_KERNEL_RAM_BASE = "0x80008000"
ANDROID_BOOTIMG_RAMDISK_RAM_BASE = "0x82000000"
ANDROID_BOOTIMG_SECOND_RAM_BASE = "0x00000000"
ANDROID_BOOTIMG_TAGS_RAM_BASE = "0x81e00000"

inherit kernel_android

# kernel.bbclass sets S = "${STAGING_KERNEL_DIR}", and do_symlink_kernsrc only
# moves the unpacked tree there when the recipe points S somewhere else.
S = "${UNPACKDIR}/${BP}"

FILESEXTRAPATHS:prepend := "${THISDIR}/linux-samsung-gts28vewifi:"

# Later lines win when kconfig reads the concatenation.
do_configure:prepend() {
    cat ${S}/arch/arm64/configs/gts28vewifi_defconfig \
        ${UNPACKDIR}/luneos.cfg > ${WORKDIR}/defconfig
}

do_configure:append() {
    if [ "${KERNEL_DEBUG_BOOT_TO_ADB}" = "1" ]; then
        halium_kernel_add_cmdline "enable_adb"
    fi
}

do_compile:append() {
    # Kbuild writes absolute paths into the comments at the top of these generated files, which the -src
    # package ships and wrynose rejects ("contains reference to TMPDIR [buildpaths]"). As a002 and sm-t220.
    for f in drivers/tty/vt/consolemap_deftbl.c lib/oid_registry_data.c; do
        if [ -f ${B}/$f ]; then
            sed -i -e "s|${STAGING_KERNEL_DIR}/||g" -e "s|${B}/||g" ${B}/$f
        fi
    done
    oe_runmake -C ${S} O=${B} dtbs CC="${KERNEL_CC}" LD="${KERNEL_LD}" ${KERNEL_EXTRA_ARGS}
}

do_install:append() {
    # As linux-lg-bullhead-halium: kbuild bookkeeping with absolute paths, and headers no package ships.
    find ${D}${exec_prefix}/src -name '..install.cmd' -delete 2>/dev/null || true
    rm -rf ${D}${exec_prefix}/src/usr
}

#-----------------------------------------------------------------------------
# Device tree: a Qualcomm QCDT table in the boot image
#-----------------------------------------------------------------------------
# As a3-2015-halium: the bootloader takes the device tree from a version 2 QCDT table after the
# kernel, ramdisk and second stage, its size in the header word at offset 40. The table is made from
# this kernel's own device trees: <board subtype>:<revision>, for soc 0x116, platform 8, soc
# revision 0x10001. With these it is byte for byte the table of the LineageOS 18.1 boot.img.
GTS28VEWIFI_DTBS = "0:00 1:01 4:04 5:05"
GTS28VEWIFI_BOOT_SIZE = "33554432"

do_deploy[postfuncs] += "gts28vewifi_qcdt_bootimg"

python gts28vewifi_qcdt_bootimg() {
    import hashlib, os, struct

    def pages(n, page):
        return (n + page - 1) // page * page

    dtbs = []
    for entry in d.getVar("GTS28VEWIFI_DTBS").split():
        subtype, rev = entry.split(":")
        path = os.path.join(d.getVar("B"), "arch/arm64/boot/dts",
                            "msm8976-sec-gts28vewifi-eur-r%s.dtb" % rev)
        with open(path, "rb") as f:
            dtbs.append((int(subtype), f.read()))
    head = struct.pack("<4sII", b"QCDT", 2, len(dtbs))
    offset = pages(len(head) + 24 * len(dtbs) + 4, 2048)
    body = b""
    for subtype, dtb in dtbs:
        size = pages(len(dtb), 2048)
        head += struct.pack("<6I", 0x116, 8, subtype, 0x10001, offset, size)
        body += dtb + b"\0" * (size - len(dtb))
        offset += size
    head += struct.pack("<I", 0)
    qcdt = head + b"\0" * (pages(len(head), 2048) - len(head)) + body

    for t in d.getVar("KERNEL_IMAGETYPES").split():
        path = os.path.join(d.getVar("DEPLOYDIR"), "%s-%s.fastboot" % (t, d.getVar("KERNEL_IMAGE_NAME")))
        with open(path, "rb") as f:
            img = bytearray(f.read())
        if img[:8] != b"ANDROID!":
            bb.fatal("%s is not an Android boot image" % path)
        ksize, _, rsize, _, ssize, _, _, page, dtsize = struct.unpack_from("<9I", img, 8)
        if dtsize:
            bb.fatal("%s already has a header version or dt size (%d) at offset 40" % (path, dtsize))
        if page != 2048:
            bb.fatal("%s has page size %d, not 2048" % (path, page))
        kstart = page
        rstart = kstart + pages(ksize, page)
        sstart = rstart + pages(rsize, page)
        end = sstart + pages(ssize, page)
        sha = hashlib.sha1()
        for s in (bytes(img[kstart:kstart + ksize]), bytes(img[rstart:rstart + rsize]),
                  bytes(img[sstart:sstart + ssize]), qcdt):
            sha.update(s)
            sha.update(struct.pack("<I", len(s)))
        struct.pack_into("<I", img, 40, len(qcdt))
        img[48:64] = d.getVar("GTS28VEWIFI_BOOTIMG_NAME").encode().ljust(16, b"\0")
        img[576:608] = sha.digest() + b"\0" * 12
        out = bytes(img[:end]) + qcdt + b"\0" * (-len(qcdt) % page) + b"SEANDROIDENFORCE"
        limit = int(d.getVar("GTS28VEWIFI_BOOT_SIZE"))
        if len(out) > limit:
            bb.fatal("%s is %d bytes, the boot partition holds %d" % (path, len(out), limit))
        with open(path, "wb") as f:
            f.write(out)
        bb.note("Added the %d byte QCDT table to %s (%d bytes)" % (len(qcdt), path, len(out)))
}
