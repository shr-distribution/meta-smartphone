require recipes-kernel/linux/linux-yocto.inc

SECTION = "kernel"

DESCRIPTION = "Linux kernel for HP Touchpad"

# Mark archs/machines that this kernel supports
COMPATIBLE_MACHINE = "tenderloin"

LIC_FILES_CHKSUM = "file://COPYING;md5=6bc538ed5bd9a7fc9398086aedcd7e46"

# Note: cmdline is given via our DTS

inherit kernel

LINUX_VERSION_EXTENSION = "-luneos"
LINUX_KMETA_BRANCH = "yocto-7.2"
KMETA = "kernel-meta"
KBUILD_DEFCONFIG:tenderloin = "tenderloin_debug_defconfig"
KCONFIG_MODE = "alldefconfig"

SRCREV_machine = "b26fe9d28fe60d6b7063e9e6e4989c5245059561"
SRCREV_meta = "1e30524e9d3f3de02c4288271f747f7351647c6c"

SRC_URI = " \
    git://github.com/shr-distribution/linux.git;branch=tenderloin/linux-next;protocol=https;name=machine \
    git://git.yoctoproject.org/yocto-kernel-cache;type=kmeta;name=meta;branch=${LINUX_KMETA_BRANCH};destsuffix=${KMETA} \
"

LINUX_VERSION = "7.1-rc1"
PV = "${LINUX_VERSION}+git"
# for bumping PR bump MACHINE_KERNEL_PR in the machine config
inherit machine_kernel_pr

do_deploy[depends] += "initramfs-uboot-image:do_image_complete"
DEPENDS += "u-boot-mkimage-native libyaml-native python3-yamllint-native coreutils-native python3-dtschema-native"
KERNEL_OUTPUT ?= "${KERNEL_OUTPUT_DIR}/${KERNEL_IMAGETYPE}"

INITRAMFS_UIMAGE = "initramfs-uboot-image-${MACHINE}.cpio.gz.u-boot"

#EXTRA_OEMAKE += "CHECK_DTBS=y"

#do_compile:prepend() {
#    oe_runmake dtbs_check
#}

do_recompile_dtb() {
    cd ${B}
    oe_runmake ${KERNEL_DEVICETREE}
}
addtask recompile_dtb before do_compile after do_configure

do_deploy:append() {
    if [ ! -e ${DEPLOY_DIR_IMAGE}/${INITRAMFS_UIMAGE} ] ; then
        bbfatal "Required initramfs uImage ${DEPLOY_DIR_IMAGE}/${INITRAMFS_UIMAGE} is not available!"
    fi

    # pack kernel+dtb as uboot image
    echo "pack kernel+dtb as uboot image..."
    cat ${DEPLOYDIR}/${KERNEL_IMAGETYPE} ${B}/${KERNEL_OUTPUT_DIR}/dts/${KERNEL_DEVICETREE} > ${B}/${KERNEL_OUTPUT}-dtb

    # Pad kernel+dtb so the kernel sub-image ends up 16-byte aligned in the multi-image
    # packed below. A u-boot multi-image pads each sub-image to a uint32 boundary but
    # stores unpadded sizes in its size table; bootie's extractor (like moboot before
    # commit ef1095f5) does not round the running offset up, so an unaligned kernel
    # component makes it read the initramfs from the wrong offset and memboot fails.
    # Trailing zeros after the appended DTB are ignored (zImage and DTB are read by
    # their own declared sizes), so this is harmless for moboot and bootie alike.
    ksz=`stat -c%s ${B}/${KERNEL_OUTPUT}-dtb`
    rem=`expr $ksz % 16`
    if [ "$rem" -ne 0 ]; then
        pad=`expr 16 - $rem`
        dd if=/dev/zero bs=1 count=$pad >> ${B}/${KERNEL_OUTPUT}-dtb 2>/dev/null
    fi

	ENTRYPOINT=${UBOOT_ENTRYPOINT}
	if [ -n "${UBOOT_ENTRYSYMBOL}" ]; then
		ENTRYPOINT=`${HOST_PREFIX}nm ${B}/vmlinux | \
			awk '$3=="${UBOOT_ENTRYSYMBOL}" {print "0x"$1;exit}'`
	fi

    echo "ENTRYPOINT = $ENTRYPOINT"
    uboot-mkimage -A arm -O Linux -T kernel -C none -a ${UBOOT_LOADADDRESS} -e ${ENTRYPOINT} \
                  -n "${DISTRO_NAME}/${PV}/${MACHINE}" \
                  -d ${B}/${KERNEL_OUTPUT}-dtb ${B}/arch/${ARCH}/boot/uImage

    # now pack kernel and initramfs together
    echo "now pack kernel and initramfs together..."
    uboot-mkimage  -A arm -O Linux -T multi -n 'HP Touchpad boot' -C none \
        -e 0 -a 0 -d ${B}/arch/${ARCH}/boot/uImage:${DEPLOY_DIR_IMAGE}/${INITRAMFS_UIMAGE} \
        ${DEPLOYDIR}/uImage-dtb-${KERNEL_IMAGETYPE}
}
