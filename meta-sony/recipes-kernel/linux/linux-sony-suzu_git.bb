require recipes-kernel/linux/linux.inc
# Options every Halium target needs; see the file for what and why.
require recipes-kernel/linux/halium-kernel.inc
# Binder nodes, veth, overlayfs and the rest of what Waydroid needs.
require recipes-kernel/linux/waydroid-kernel.inc

SECTION = "kernel"

# Mark archs/machines that this kernel supports
COMPATIBLE_MACHINE = "^suzu$"

DESCRIPTION = "Linux kernel for the Sony Xperia X (suzu, MSM8956), the CAF msm-4.9 \
tree of the unofficial LineageOS 20 for the loire platform"

# The official LineageOS trees for loire stop at lineage-18.1, whose kernel is 3.10.
# Chippa-a's lineage-20 is a CAF msm-4.9 tree (4.9.337), the kernel the vendor
# image this port runs (built from Chippa-a's lineage-20 device trees) was made
# with. Last pushed 25 May 2024.
SRC_URI = "git://github.com/Chippa-a/android_kernel_sony_msm8956.git;branch=lineage-20;protocol=https \
           file://0001-hybris-always-boot-to-initramfs.patch \
           file://0002-kbuild-Use-ls-1-instead-of-stat-1-to-obtain-file-siz.patch \
           file://0003-techpack-don-t-inject-current-timestamp-and-fix-buil.patch \
           file://0004-techpack-Fix-incorrect-if-statements-detected-with-g.patch \
           file://0005-lib-build-OID-registry-don-t-embed-the-build-path-in.patch \
           file://0006-scripts-conmakehash-don-t-embed-the-build-path-in-ou.patch \
           file://0007-ASoC-msm-audio-effects-clear-the-whole-enable-comman.patch \
           file://0008-ASoC-msm-q6afe-test-the-response-pointer-not-the-add.patch \
           file://0009-techpack-audio-do-not-fail-on-GCC-s-maybe-uninitiali.patch \
           file://0010-ASoC-msm-pcm-routing-v2-fix-the-warnings-GCC-15-turn.patch \
           file://0011-msm-fix-three-bugs-that-GCC-15-warns-about.patch \
           file://0012-treewide-give-parameterless-functions-a-void-prototy.patch \
           file://0013-msm-camera-isp-VFE40-UB-size-for-msm8956-msm8976.patch \
           file://luneos.cfg \
"
SRCREV = "402cadb6172e5542c518d1b14fece0a2a281af33"

FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

LINUX_VERSION = "4.9.337"
PV = "${LINUX_VERSION}+git"
# for bumping PR bump MACHINE_KERNEL_PR in the machine config
inherit machine_kernel_pr

DEPENDS += "dtc-native openssl-native"

inherit kernel_android pkgconfig

# kernel.bbclass sets S = "${STAGING_KERNEL_DIR}", and do_symlink_kernsrc only
# moves the unpacked tree there when the recipe points S somewhere else.
S = "${UNPACKDIR}/${BP}"

#-----------------------------------------------------------------------------
# Built with OE's GCC, as tissot (msm-4.9, working) and sargo (msm-4.9, full UI)
# are. The register-pinned SCM call GCC got wrong on sunfish is in this tree's
# drivers/soc/qcom/scm.c too, but that miscompile was found on msm-4.14; on the
# msm-4.9 trees GCC has run on hardware. If PIL, the zap shader or kgsl fail on
# the first boot ("scm_call failed", no /dev/kgsl-3d0), the compiler is the
# first suspect: kmi-crc-matching.md § Step 4.
#-----------------------------------------------------------------------------

#-----------------------------------------------------------------------------
# Boot image: header v0, Image.gz-dtb with the appended loire dtbs, no dtbo.
# From device/sony/loire-common/BoardConfigCommon.mk (lineage-20):
#   BOARD_KERNEL_BASE 0x20000000, BOARD_KERNEL_PAGESIZE 4096,
#   BOARD_RAMDISK_OFFSET 0x02000000, BOARD_KERNEL_TAGS_OFFSET 0x01E00000.
#-----------------------------------------------------------------------------
ANDROID_BOOTIMG_HEADER_VERSION = "0"
ANDROID_BOOTIMG_PAGESIZE = "4096"
# The v0 path drives abootimg, which ignores ANDROID_BOOTIMG_PAGESIZE and
# defaults to 2048 byte pages (athena).
ANDROID_BOOTIMG_EXTRA_ABOOTIMG_ARGS = "-c pagesize=4096"
ANDROID_BOOTIMG_KERNEL_RAM_BASE = "0x20008000"
ANDROID_BOOTIMG_RAMDISK_RAM_BASE = "0x22000000"
ANDROID_BOOTIMG_SECOND_RAM_BASE = "0x00000000"
ANDROID_BOOTIMG_TAGS_RAM_BASE = "0x21e00000"

# loire-common's BOARD_KERNEL_CMDLINE (lineage-20) without
# lpm_levels.sleep_disabled=1, which keeps every core out of the deep idle states
# (see linux-xiaomi-tissot-halium), plus the LuneOS bring-up tokens: permissive
# SELinux for the container, and the modem partition's firmware, which the vendor
# fstab mounts at /vendor/firmware_mnt.
ANDROID_BOOTIMG_CMDLINE = "androidboot.hardware=qcom printk.devkmsg=on msm_rtb.filter=0x237 ehci-hcd.park=3 androidboot.bootdevice=7824900.sdhci cgroup.memory=nokmem loop.max_part=7 androidboot.usbconfigfs=true androidboot.selinux=permissive firmware_class.path=/vendor/firmware_mnt/image"

#-----------------------------------------------------------------------------
# Config: the two fragments LineageOS selects (TARGET_KERNEL_CONFIG in
# loire-common's BoardConfigCommon.mk and suzu's BoardConfig.mk), then the
# LuneOS delta. Later lines win when kconfig reads the concatenation.
#
# LUNEOS_KERNEL_FRAGMENT = "0" builds LineageOS's config verbatim - the control
# for "is it our delta?" (sunfish, bramble, pioneer).
#-----------------------------------------------------------------------------
LUNEOS_KERNEL_FRAGMENT ?= "1"

do_configure:prepend() {
    cat ${S}/arch/arm64/configs/vendor/sony/loire_defconfig \
        ${S}/arch/arm64/configs/vendor/sony/suzu.config > ${WORKDIR}/defconfig
    if [ "${LUNEOS_KERNEL_FRAGMENT}" = "1" ]; then
        cat ${UNPACKDIR}/luneos.cfg >> ${WORKDIR}/defconfig
    fi
}

do_configure:append() {
    kernel_conf_variable_fixup() {
        sed -i "/CONFIG_$1[ =]/d" ${B}/.config
        kernel_conf_variable $1 $2 ${B}/.config
    }

    # USB gadget functions that oldconfig turns from y to m on these 4.9 msm trees,
    # which breaks the configfs gadget the initramfs and adb rely on. As on sargo,
    # fajita and vince.
    kernel_conf_variable_fixup USB_LIBCOMPOSITE y
    kernel_conf_variable_fixup USB_F_ACM y
    kernel_conf_variable_fixup USB_U_SERIAL y
    kernel_conf_variable_fixup USB_U_ETHER y
    kernel_conf_variable_fixup USB_F_SERIAL y
    kernel_conf_variable_fixup USB_F_RNDIS y
    kernel_conf_variable_fixup USB_F_MASS_STORAGE y
    kernel_conf_variable_fixup USB_F_FS y
    kernel_conf_variable_fixup USB_F_MIDI y
    kernel_conf_variable_fixup USB_F_HID y
    kernel_conf_variable_fixup USB_F_MTP y
    kernel_conf_variable_fixup USB_F_PTP y
    kernel_conf_variable_fixup USB_F_AUDIO_SRC y
    kernel_conf_variable_fixup USB_F_ACC y
    kernel_conf_variable_fixup USB_CONFIGFS y

    oe_runmake olddefconfig
}

# The initramfs debug shell (init.sh stops in its adbd shell when /proc/cmdline
# has enable_adb). Built into CONFIG_CMDLINE rather than the boot image's
# command line, as on sargo, bullhead and goyavewifi. For a `fastboot boot`
# test image:
#   CONF=$(mktemp --suffix=.conf); echo 'LUNEOS_ENABLE_ADB = "1"' > $CONF
#   MACHINE=suzu bitbake -R $CONF linux-sony-suzu
LUNEOS_ENABLE_ADB ??= "0"
do_configure:append() {
    if [ "${LUNEOS_ENABLE_ADB}" = "1" ]; then
        halium_kernel_add_cmdline "enable_adb"
    fi
}

do_install:append () {
    # make headers_install leaves kbuild's ..install.cmd bookkeeping behind, and
    # linux.inc ships everything under ${exec_prefix}/src/linux* as kernel-headers.
    # Those files record absolute command lines, which wrynose rejects as
    # "contains reference to TMPDIR [buildpaths]".
    find ${D}${exec_prefix}/src -name '..install.cmd' -delete 2>/dev/null || true
    rm -rf ${D}/usr/src/usr
}

# scripts/unifdef.c declares "static bool constexpr;", which C23 made a keyword,
# and this host GCC defaults to -std=gnu23. See the tissot recipe.
BUILD_CFLAGS:append = " -std=gnu17"

# The header, asserted rather than trusted: nothing in bitbake complains about a
# dropped *_RAM_BASE (it silently becomes 0, athena). A postfunc, not
# do_deploy:append: kernel_android writes the .fastboot image in its own do_deploy
# postfunc, after any :append has run (see pioneer). The expected values are what
# loire-common's mkbootimg arguments give (base 0x20000000, mkbootimg's default
# kernel offset 0x8000, ramdisk 0x02000000, tags 0x01E00000, 4096 byte pages,
# header v0). No second stage, so its address is not compared.
do_deploy[postfuncs] += "suzu_check_bootimg"
python suzu_check_bootimg() {
    import os, struct
    path = os.path.join(d.getVar("DEPLOYDIR"), d.getVar("KERNEL_IMAGETYPE") + ".fastboot")
    with open(path, "rb") as f:
        h = f.read(44)
    if h[:8] != b"ANDROID!":
        bb.fatal("%s: not an Android boot image" % path)
    ks, ka, rs, ra, ss, sa, ta, ps, hv = struct.unpack("<9I", h[8:44])
    bb.note("header v%d; kernel %d B at 0x%08x; ramdisk %d B at 0x%08x; tags 0x%08x; page %d"
            % (hv, ks, ka, rs, ra, ta, ps))
    if (hv, ka, ra, ta, ps) != (0, 0x20008000, 0x22000000, 0x21e00000, 4096):
        bb.fatal("boot header differs from loire-common's mkbootimg arguments - see the line above")
    if rs == 0:
        bb.fatal("boot image has no ramdisk")
    if ss != 0:
        bb.fatal("boot image has a second stage; loire's has none")
}
