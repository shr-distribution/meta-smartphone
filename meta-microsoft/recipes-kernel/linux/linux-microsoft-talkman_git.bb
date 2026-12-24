DESCRIPTION = "Mainline kernel for the Lumia 950 (talkman): the Android4Lumia950 fork with the patches of this port, from shr-distribution/linux"
LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"
SECTION = "kernel"

inherit kernel
require recipes-kernel/linux/linux-yocto.inc

# Mark archs/machines that this kernel supports
COMPATIBLE_MACHINE = "talkman"

LINUX_VERSION ?= "7.3-rc2"
LINUX_VERSION_EXTENSION = "-luneos"
LINUX_KMETA_BRANCH = "yocto-6.18"
KMETA = "kernel-meta"

# shr-distribution/linux talkman/7.3-rc2/mainline: Android4Lumia950's 7.3-rc2
# (UC120, PMI8994 charger and fuel gauge, display, sound) with the MSM8992 and
# talkman patches of this port and talkman_defconfig on top.
SRCREV_machine = "d1ff950ca52519aae11e4eefa82fd28a418d868e"
SRCREV_meta = "03eefba5e2b51af531fee31cf9705613a45d3688"
SRCREV_FORMAT = "machine"

SRC_URI = " \
    git://github.com/shr-distribution/linux.git;branch=talkman/7.3-rc2/mainline;protocol=https;name=machine \
    git://git.yoctoproject.org/yocto-kernel-cache;type=kmeta;name=meta;branch=${LINUX_KMETA_BRANCH};destsuffix=${KMETA} \
"

KBUILD_DEFCONFIG:talkman = "talkman_defconfig"
KCONFIG_MODE = "alldefconfig"

# do_kernel_configcheck runs symbol_why.py, which parses the tree with the
# kconfiglib of kern-tools-native. That one does not know "depends on A if B"
# (drivers/usb/cdns3/Kconfig in 7.3) and fails; the audit only reports, so
# skip it, as linux-lg-hammerhead does.
KMETA_AUDIT = ""

PV = "${LINUX_VERSION}+git"
# for bumping PR bump MACHINE_KERNEL_PR in the machine config
inherit machine_kernel_pr
