require recipes-core/android-system-image/android-system-image-legacy-gsi.inc
# The camera daemon and provider preload the shim that lowers their target SDK; see zz-galbi-camera.rc.
require recipes-core/android-system-image/android-system-image-legacy-a9-shim.inc

FILESEXTRAPATHS:prepend := "${THISDIR}/android-system-image-galbi-halium:"

# The LG G2 (board galbi, MSM8974) on the 32-bit 16.0 GSI every device shares (halium-luneos-gsi-16.inc),
# with a vendor image halium-legacy-vendor makes from a LineageOS 18.1 build of the model. Shared by the
# recipes of the models (android-system-image-galbi-<model>-halium.bb), which set GALBI_MODEL and the
# device tarball: the models differ in their modem, NFC chip and sensor configuration, all of which is
# in the vendor.
#
# No Halium 9 build of this phone exists. The vendor comes from the LineageOS 18.1 trees
# (github.com/LineageOS: android_device_lge_<model>, android_device_lge_g2-common,
# android_kernel_lge_msm8974, android_external_sony_boringssl-compat; github.com/TheMuppets:
# proprietary_vendor_lge; all branch lineage-18.1). That build is Android 11 (VNDK 30) and has no vendor
# partition: it puts the vendor under /system/vendor, so it goes through the same conversion as
# a3-2015-halium and sm-t520, with no init scripts to move (the Android 11 vendor ships init.g2.rc and
# the rest in /vendor/etc/init/hw already). The GSI carries com.android.vndk.v30 for 32-bit ARM.
HALIUM_LEGACY_VNDK = "30"

# No vendor image is published for this phone yet, so it is derived at build time from the device
# tarball (HALIUM_LEGACY_VENDOR_SHA256 empty). A published one has to wait for a GSI that has a /sns
# directory: see HALIUM_LEGACY_GSI_DIRS below.
HALIUM_LEGACY_VENDOR_SHA256 = ""

# sensors.qcom builds the name of its sensor definition files from "/etc/", "sensor_def_" and ".conf"
# (the only directory in the binary; which names it puts in between was not traced). LineageOS installs
# sensor_def_common.conf, and on the D802 sensor_def_variable.conf, in /vendor/etc, where /etc
# (/system/etc) does not lead, and the LS980's sensor_def_variable.conf in /system/etc, which is now
# the GSI's. Both files go in /vendor/etc (the LS980 recipe copies its second one there) and the GSI
# gets a link to each, so the daemon finds them wherever it looks.
HALIUM_LEGACY_GSI_LINKS = "/system/etc/sensor_def_common.conf:/vendor/etc/sensor_def_common.conf \
    /system/etc/sensor_def_variable.conf:/vendor/etc/sensor_def_variable.conf"

# The "device" tarball is the system.img of that build, made as a3-2015-halium's is: lunch
# lineage_<model>-userdebug in the Halium 11 tree, "m -k systemimage" with the three HIDL services named
# below, then "m snod", with /system/lib completed (the Android 11 ICU, libnativehelper, libstatspull
# and libstatssocket in place of the links into /apex, and the HIDL interface libraries of
# /system/system_ext/lib). Scripts: build-system.sh and assemble-device.sh, kept with the port's notes.
# Not published yet: point GALBI_HALIUM_DEVICE_TARBALL at a local copy, or put the file in DL_DIR, until
# it is.
HALIUM_LEGACY_DEVICE_URL = "${GALBI_HALIUM_DEVICE_TARBALL}"

# No device init scripts to move (see above).
HALIUM_LEGACY_INIT_FILES = ""

# Nothing of the old image goes into the GSI. The vendor's fstab.g2 mounts persist on /persist, which the
# GSI has, and four partitions on root folders of the LineageOS build (BOARD_ROOT_EXTRA_FOLDERS) that it
# does not have. The converter moves three of them into the vendor image: modem to /vendor/firmware_mnt,
# which the GSI links /firmware to, and drm and mpt to /vendor/persist-lg and /vendor/mpt, where nothing
# looks for them (no file of this vendor names a path under /persist-lg or /mpt). The fourth has to stay
# where it is: sensors.qcom opens the sensor registry by its path under /sns. One empty directory, which
# fits in the GSI's spare inodes.
HALIUM_LEGACY_GSI_AUTODETECT = "0"
HALIUM_LEGACY_GSI_DIRS = "/sns"

# g2-common's TARGET_LD_SHIM_LIBS, read from the linker of the build (strings on
# /system/apex/com.android.runtime/bin/linker), which the Android 16 linker does not implement, so each
# shim becomes a dependency of its library. libboringssl-compat.so and libaudioclient_shim.so are the
# two shims the build puts in /system/lib; HALIUM_LEGACY_EXTRA_LIBS brings them into the vendor image.
# The seventh pair is for a program, not a library (mpdecision|libshim_atomic.so): see zz-galbi-mpdecision.rc.
HALIUM_LEGACY_LD_SHIMS = " \
    libqomx_jpegenc.so|libboringssl-compat.so \
    libmmcamera2_stats_algorithm.so|libshim_atomic.so \
    camera.vendor.msm8974.so|libshim_atomic.so \
    camera.vendor.msm8974.so|libshim_camera_parameters.so \
    libperipheral_client.so|libshim_binder.so \
    libril-qc-qmi-1.so|libaudioclient_shim.so \
"
SRC_URI += "file://zz-galbi-mpdecision.rc"
HALIUM_LEGACY_EXTRA_FILES += "zz-galbi-mpdecision.rc:/etc/init/zz-galbi-mpdecision.rc:644"

# The composer HAL (hwcomposer.msm8974.so) links libhwui.so and libmedia.so directly, as the Galaxy A3's
# does, so it needs the same two settings as a3-2015-halium: a private libft2.so (the container's vendor
# linker does not hand the LLNDK one to this vendor; the converter pulls it by itself since revision 32,
# named here so that the dependency is on record) and halium-legacy-shim for the framework copies.
HALIUM_LEGACY_EXTRA_LIBS = "libft2.so libboringssl-compat.so libaudioclient_shim.so"
HALIUM_LEGACY_SHIM_TARGETS = "libgui.so libmedia.so libmediautils.so libsensor.so libandroid_runtime.so libmedia_codeclist.so"

# g2-common's manifest.xml declares the camera provider, the sensors HAL and the IR HAL passthrough, for
# LineageOS' cameraserver and system_server to load in-process. Here they are reached over hwbinder
# (droidmedia's minimediaservice, sensorfw), so the device tarball carries the three AOSP services
# (android.hardware.camera.provider@2.4-service, android.hardware.sensors@1.0-service and
# android.hardware.ir@1.0-service, built in the same Halium 11 tree as the vendor, with their rc files)
# and the manifest has to call them hwbinder. The composer and allocator are hwbinder services already.
HALIUM_LEGACY_BINDERIZED_HALS += "android.hardware.camera.provider android.hardware.sensors android.hardware.ir"

# Five libraries of the camera chain have text relocations; the daemon and the provider get a target SDK
# below 23 to load them. See zz-galbi-camera.rc.
SRC_URI += "file://zz-galbi-camera.rc"
HALIUM_LEGACY_EXTRA_FILES += "zz-galbi-camera.rc:/etc/init/zz-galbi-camera.rc:644"

# What g2-common's system_prop.mk sets for the vendor side lands in the old /system/build.prop, which the
# GSI replaces, and the converter's default prefixes miss part of it (read from the build's
# /system/build.prop, 20 Dec 2026):
#  - Bluetooth: bluetooth.chip.vendor=brcm and ro.bt.bdaddr_path=/data/misc/bluetooth/bdaddr, the file
#    the vendor's hwaddrs (service conn_init) writes the address into and the Bluetooth HAL reads;
#  - the RIL and data: the LS980's ro.cdma.* (Sprint's home operator), rild.libpath, ril.subscription.types, ro.use_data_netmgrd, ro.data.large_tcp_window_size,
#    persist.data.*, persist.qcril.*, persist.telephony.*;
#  - the audio HAL's vendor.audio*, vendor.voice.*, ro.vendor.audio.*, audio.offload.* and av.streaming.*;
#  - ro.opengles.version, debug.sf.*, debug.stagefright.*, the GPS and NFC settings,
#    ro.vendor.extension_library and persist.sys.ssr.enable_debug, which init.g2.rc reads.
HALIUM_LEGACY_SYSTEM_PROP_PREFIXES += "ro.bt. bluetooth. ro.cdma. rild. ril. ro.use_data_netmgrd ro.data. persist.data. \
    persist.qcril. persist.telephony. vendor.audio vendor.voice. ro.vendor.audio. audio.offload. av.streaming. \
    ro.opengles. debug.sf. debug.stagefright. persist.gps. ro.gps. nfc. ro.vendor.extension_library \
    persist.sys.ssr."
