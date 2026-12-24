#-----------------------------------------------------------------------------
# LG G2 (board name galbi, MSM8974), Halium: what its model variants share.
#
# The G2 was sold as a number of models (D800, D801, D802, D803, LS980, VS980,
# ...) that differ in modem, NFC controller and a few board details. The
# bootloader and LineageOS call the board galbi (TARGET_BOOTLOADER_BOARD_NAME in
# android_device_lge_g2-common) and init knows it as g2
# (androidboot.hardware=g2). Each model has its own kernel configuration and
# device tree (lineageos_<model>_defconfig, CONFIG_DTS_TARGET) and its own
# vendor blobs, so each is a machine of its own that requires this file and sets
#
#   GALBI_MODEL             the LineageOS device name: d802, ls980
#   GALBI_KERNEL_DEFCONFIG  its defconfig in android_kernel_lge_msm8974
#
# Everything here is read from LineageOS' 18.1 trees (android_device_lge_g2-common,
# android_device_lge_<model>, android_kernel_lge_msm8974, branch lineage-18.1) or
# from the phone's published specifications. Nothing has been run on a phone yet.
#-----------------------------------------------------------------------------

require conf/machine/include/meta-android-halium.inc

# What both models share in recipes: :galbi-halium applies to either machine.
MACHINEOVERRIDES =. "galbi-halium:"

# 32-bit kernel and userland: MSM8974 (Snapdragon 800), four Krait 400 cores,
# armeabi-v7a only.
TARGET_ARCH = "arm"

PREFERRED_PROVIDER_virtual/kernel ?= "linux-lg-galbi-halium"
MACHINE_KERNEL_PR = "r0"

# From g2.mk of the Lineage device tree (the permissions and packages it lists):
#
#   wifi, bluetooth  a Broadcom BCM4335 (bcmdhd built into the kernel; the
#                    Bluetooth half on a UART, behind Broadcom's libbt-vendor).
#   gps              gps.msm8974.so through the vendor's GNSS HAL.
#   nfc              a Broadcom BCM2079x on the D802 (CONFIG_NFC_BCM2079X), an
#                    NXP PN544 on the LS980 (CONFIG_LGE_NFC_PN544_C3).
#   phone            the MSM8974's modem, qcril behind rild.
#   camera-rear/     a 13 MP rear and a 2.1 MP front camera, both behind
#   camera-front     camera.msm8974.so and mm-qcamera-daemon.
MACHINE_FEATURES = "kernel26 apm alsa bluetooth gps usbgadget usbhost phone wifi vfat ext2 touchscreen nfc"
MACHINE_FEATURES += "camera-rear camera-front"

# A 5.2" 1080x1920 panel, native portrait (TARGET_SCREEN_WIDTH 1080 and
# TARGET_SCREEN_HEIGHT 1920 in g2.mk): sqrt(1080^2 + 1920^2) / 5.2 = 423.6 ppi.
MACHINE_DISPLAY_WIDTH_PIXELS = "1080"
MACHINE_DISPLAY_HEIGHT_PIXELS = "1920"
MACHINE_DISPLAY_ORIENTATION = "0"
MACHINE_DISPLAY_PPI = "424"

# The vendor is the one of LineageOS 18.1 (Android 11, VNDK 30), made
# Treble-shaped by classes/halium-legacy-vendor.bbclass, and paired with the
# GSI. The headers follow the GSI, not the vendor, as on the other
# 32-bit machines.
PREFERRED_VERSION_android-headers-halium = "${HALIUM_GSI_HEADERS_VERSION}"
VIRTUAL-RUNTIME_android-system-image = "android-system-image-${MACHINE}"

# HALIUM_LEGACY_GSI is deliberately not set. It only makes halium-kernel-3.4.inc
# add meta-android's renameat2 patch, which the galbi/3.4/lineage-18.1 branch
# already carries as a commit (this tree's syscall table has memfd_create at 385).

PREFERRED_PROVIDER_virtual/xserver = "xserver-xorg"
XSERVER = " \
    xserver-xorg \
    xf86-input-evdev \
    xf86-video-fbdev \
"

# bcmdhd and every other driver are built into the kernel.
MACHINE_EXTRA_RDEPENDS = " \
    android-kernel-bootimg \
    dosfstools \
"

# The device trees do not ride on the kernel image: the bootloader takes them
# from a QCDT table in the boot image (BOARD_KERNEL_SEPARATED_DT), which the
# kernel recipe adds.
KERNEL_IMAGETYPE = "zImage"
IMAGE_FSTYPES += "tar.gz"
IMAGE_ROOTFS_EXTRA_SPACE = "200000"

# fstab.g2: the eMMC is behind msm_sdcc.1, partitions by name. The boot
# partition is where luneos-package's installer writes the boot image.
ANDROID_BOARD_BOOTIMAGE_PARTITION = "/dev/block/platform/msm_sdcc.1/by-name/boot"
ANDROID_BOARD_FLASH_BLOCK_SIZE = "131072"

SERIAL_CONSOLE = "115200 ttyHSL0"

require conf/machine/include/arm/armv7a/tune-cortexa8.inc
