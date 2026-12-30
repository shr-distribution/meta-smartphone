require recipes-core/android-system-image/android-system-image-legacy-gsi.inc

# Boots on the tablet (29 Dec 2026). See conf/machine/gts28vewifi-STATUS.md.
COMPATIBLE_MACHINE = "^gts28vewifi$"

# The arm64 GSI, not the 32-bit one the include picks: the vendor is arm64 with a 32-bit second
# architecture.
HALIUM_LUNEOS_GSI_ARCH = "halium_arm64"

# The vendor is the one of retiredtab's LineageOS 18.1 for the SM-T713, from
# lineage-18.1-20260804-UNOFFICIAL-gts28vewifi.zip (sha256
# 03157d16287ca4c16ed7375726ee7f4cffd0e8f6323aa5500ed7d36ebde47d26). The "device" tarball is its
# system.img, unpacked from the block OTA and packed unchanged. The image is system-as-root with the
# vendor under /system/vendor, the layout halium-legacy-vendor converts.
# Both have to be set in local.conf until the tarball is hosted somewhere.
GTS28VEWIFI_DEVICE_TARBALL ?= ""
GTS28VEWIFI_DEVICE_SHA256 ?= ""
HALIUM_LEGACY_DEVICE_URL = "${GTS28VEWIFI_DEVICE_TARBALL}"
HALIUM_LEGACY_DEVICE_SHA256 = "${GTS28VEWIFI_DEVICE_SHA256}"

# Android 11.
HALIUM_LEGACY_VNDK = "30"

# The init files are in /vendor/etc/init/hw already, and ueventd.rc in /vendor.
HALIUM_LEGACY_INIT_FILES = ""
HALIUM_LEGACY_GSI_AUTODETECT = "0"

# zram is the host's business.
HALIUM_LEGACY_SKIP_COMMANDS = "^\s*swapon_all\b"

# The manifest declares the composer and allocator hwbinder already. The camera provider is passthrough, for
# LineageOS's cameraserver to load; here it is a service (see "Cameras" below).
HALIUM_LEGACY_BINDERIZED_HALS = "android.hardware.camera.provider"

# TARGET_LD_SHIM_LIBS of msm8976-common, for the one library a GPS service here loads.
HALIUM_LEGACY_LD_SHIMS = "libizat_core.so|libshims_get_process_name.so"

# The composer HAL links libmedia for three functions, and that library cannot load here (no
# libandroidicu). Our shim has the three and takes its place; see gts28vewifi-vendor-shims.
DEPENDS += "gts28vewifi-vendor-shims"
# perfd and msm_irqbalance use liblog without naming it as a dependency; the Android 16 linker refuses that.
HALIUM_LEGACY_LD_SHIMS += "perfd|liblog.so msm_irqbalance|liblog.so"
HALIUM_LEGACY_LD_SHIMS += "hwcomposer.msm8952.so|libgts28vewifi_hwc_shim.so|libmedia.so"

# halium-legacy-shim is 32-bit only (it relies on the ARM return convention), so no
# HALIUM_LEGACY_SHIM_TARGETS here, and the class's dependency on it goes; patchelf stays for the shim above.
DEPENDS:remove = "halium-legacy-shim"
HALIUM_LEGACY_EXTRA_LIBS = "libft2.so"

# Tuning LineageOS keeps in the system build.prop, which the GSI replaces; ro.bt.bdaddr_path names
# /efs/bluetooth/bt_addr.
HALIUM_LEGACY_SYSTEM_PROP_PREFIXES += "ro.bt. ro.bluetooth. ro.opengles. ro.sf. persist.hwc. persist.vendor. \
    audio. audio_hal. af. vidc. media."

# Bluetooth is on the QCA6174 (UART), like Wi-Fi. Without vendor.qcom.bluetooth.soc=rome libbt-vendor starts the
# processor's own WCNSS: hci0 comes up and answers, but hears nothing, and wcnss_filter spins at 100% of a core.
HALIUM_LEGACY_SYSTEM_PROP_PREFIXES += "vendor.qcom.bluetooth. qcom.bluetooth."
# Its firmware: LineageOS links /bt_firmware/image/btfw32.tlv and btnv32.bin to /system/etc/firmware from the root
# directory, which the GSI replaces. Name /vendor///firmware/ instead, where the files are.
HALIUM_LEGACY_BYTE_PATCHES = " \
    /lib/libbt-vendor.so:2536:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
    /lib/libbt-vendor.so:26fb:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
    /lib/libbt-vendor.so:329a:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
    /lib/libbt-vendor.so:3d21:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
    /lib64/libbt-vendor.so:2e4a:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
    /lib64/libbt-vendor.so:300f:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
    /lib64/libbt-vendor.so:3bae:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
    /lib64/libbt-vendor.so:4635:2f62745f6669726d776172652f696d6167652f:2f76656e646f722f2f2f6669726d776172652f \
"
# The camera's sensor library reads its XML files from /system/etc/camera/; name /vendor/etc/camera/, where
# HALIUM_LEGACY_COPY_FILES puts them.
HALIUM_LEGACY_BYTE_PATCHES += " \
    /lib/libmmcamera2_sensor_modules.so:4d7cb:2f73797374656d2f6574632f63616d6572612f:2f76656e646f722f6574632f63616d6572612f \
"
# The camera HAL tells display.qservice that a camera starts (setCameraLaunchStatus). The function keeps two binder
# Parcels of Android 7's size, 52 bytes, on its stack; the VNDK's are larger and overwrite the stack guard, so the
# provider died at every open ("stack corruption detected"). Return 0 at once (movs r0, #0; bx lr): only the
# display's idle and refresh handling used it. Nothing else in the library makes a Parcel.
HALIUM_LEGACY_BYTE_PATCHES += " \
    /lib/hw/camera.vendor.msm8952.so:3aea0:2de9f04f9fb0384d:002070479fb0384d \
"
# libmemalloc turns gralloc usage bits into ION heaps (IonController::allocate: heaps = 0x500000 & (usage >> 2)). Bit
# 0x400000 is VIDEO_DECODER in the GSI, but the camera heap here, which this kernel does not have ("ION_IOC_ALLOC failed
# with error - No such device"): droidvdec got no buffer for the display. Leave the camera heap out (mov w9, #0x400000);
# with no heap left the library takes the system heap. The allocator service is 64-bit.
HALIUM_LEGACY_BYTE_PATCHES += " \
    /lib64/libmemalloc.so:47bc:090aa0522909550a:0908a0522909550a \
"
# The audio policy gives the built-in microphone to the "surround_sound" input only. LuneOS records from "primary
# input", which then had headset, Bluetooth and FM radio to choose from, and took the radio. Put the microphone in
# place of the radio (in the XML: Built-In Mic,Wired Headset Mic,BT SCO Headset Mic).
HALIUM_LEGACY_BYTE_PATCHES += " \
    /etc/audio_policy_configuration.xml:4372:73696e6b3d227072696d61727920696e707574220a2020202020202020202020202020202020202020202020736f75726365733d2257697265642048656164736574204d69632c42542053434f2048656164736574204d69632c464d2054756e6572222f3e:73696e6b3d227072696d61727920696e707574220a20202020202020202020202020202020202020736f75726365733d224275696c742d496e204d69632c57697265642048656164736574204d69632c42542053434f2048656164736574204d6963222f3e \
"

# Our Bluetooth file has its own name: the shared Android 9 services have one called
# android.hardware.bluetooth@1.0-service.rc, and their directory is searched first.
FILESEXTRAPATHS:prepend := "${THISDIR}/gts28vewifi:"
SRC_URI += "file://fstab.qcom file://init.qcom.usb.rc file://gts28vewifi-bluetooth.rc \
    file://android.hardware.gnss@1.0-service.rc"
HALIUM_LEGACY_EXTRA_FILES = " \
    fstab.qcom:/etc/fstab.qcom:644:replace \
    init.qcom.usb.rc:/etc/init/hw/init.qcom.usb.rc:644:replace \
    gts28vewifi-bluetooth.rc:/etc/init/android.hardware.bluetooth@1.0-service.rc:644:replace \
    android.hardware.gnss@1.0-service.rc:/etc/init/android.hardware.gnss@1.0-service.rc:644:replace \
    ${STAGING_LIBDIR}/gts28vewifi-vendor-shims/libgts28vewifi_hwc_shim.so:/lib64/libgts28vewifi_hwc_shim.so:644 \
"

# Cameras (32-bit): the vendor has the HAL and the provider's implementation, but not the provider service. That is
# the shared one of the Android 9 services, started once the camera daemon is stable; without the daemon the HAL
# finds no cameras. libshims_camera.so is what LineageOS's linker loads with the HAL (TARGET_LD_SHIM_LIBS). For
# the daemon see gts28vewifi-camera.rc and camera_android_shim.c.
require recipes-core/android-system-image/android-system-image-legacy-a9-shim.inc
SRC_URI += "file://camera-provider-wait.sh file://android.hardware.camera.provider@2.4-service.rc \
    file://gts28vewifi-camera.rc file://gts28vewifi-omx.rc file://gts28vewifi-boot.rc"
HALIUM_LEGACY_EXTRA_FILES += " \
    a9/halium-legacy-a9-services/bin/hw/android.hardware.camera.provider@2.4-service:/bin/hw/android.hardware.camera.provider@2.4-service:755 \
    camera-provider-wait.sh:/bin/camera-provider-wait.sh:755 \
    android.hardware.camera.provider@2.4-service.rc:/etc/init/android.hardware.camera.provider@2.4-service.rc:644 \
    gts28vewifi-camera.rc:/etc/init/gts28vewifi-camera.rc:644 \
    gts28vewifi-boot.rc:/etc/init/gts28vewifi-boot.rc:644 \
    gts28vewifi-omx.rc:/etc/init/android.hardware.media.omx@1.0-service.rc:644:replace \
    ${STAGING_LIBDIR}/gts28vewifi-vendor-shims/camera/libandroid.so:/lib/gts28vewifi-camera/libandroid.so:644 \
"
HALIUM_LEGACY_LD_SHIMS += "camera.vendor.msm8952.so|libshims_camera.so"

# Gatekeeper: the fingerprint trustlet only enrols with a token signed with the secure world's key, and the vendor's
# software Gatekeeper makes up its own ("BAuth_Hat_OP fail rv : 28"). gatekeeper.msm8952.so, Qualcomm's, is in the
# vendor without the generic service that loads it. Take that from the Nexus 5X's published vendor image
# (LineageOS 21, arm64; plain AOSP code): it needs nothing the VNDK 30 does not have.
SRC_URI += "https://github.com/webOS-ports/halium-images/releases/download/halium-luneos-20261005/bullhead-halium-vendor.img;name=bullhead;unpack=0;subdir=bullhead"
SRC_URI[bullhead.sha256sum] = "f62c1ad3540dc385c70a0ffe9dbdcf5b9b54ad03fc7da2d5f1f869e1dcecd983"
HALIUM_LEGACY_EXTRA_FILES += " \
    bullhead/service:/bin/hw/android.hardware.gatekeeper@1.0-service:755 \
    bullhead/impl.so:/lib64/hw/android.hardware.gatekeeper@1.0-impl.so:644 \
    bullhead/service.rc:/etc/init/android.hardware.gatekeeper@1.0-service.rc:644 \
"
python gts28vewifi_gatekeeper() {
    import os
    import subprocess

    out = os.path.join(d.getVar("UNPACKDIR"), "bullhead")
    img = os.path.join(out, "bullhead-halium-vendor.img")
    for name, path in (("service", "/bin/hw/android.hardware.gatekeeper@1.0-service"),
                       ("impl.so", "/lib64/hw/android.hardware.gatekeeper@1.0-impl.so"),
                       ("service.rc", "/etc/init/android.hardware.gatekeeper@1.0-service.rc")):
        data = subprocess.run(["debugfs", "-R", "cat " + path, img], capture_output=True, check=True).stdout
        if not data:
            bb.fatal("no %s in %s" % (path, img))
        with open(os.path.join(out, name), "wb") as f:
            f.write(data)
}
do_halium_legacy_vendor[prefuncs] += "gts28vewifi_gatekeeper"

# vendor_flash_recovery writes this build's recovery.img over the recovery partition. It is disabled in
# the rc, but start-android-hals.sh starts disabled services, so the service and its files go.
HALIUM_LEGACY_SKIP_SERVICES += "vendor_flash_recovery"

# LineageOS's colour service, without its library: it cannot link, and init restarted it every five seconds.
# loc_launcher has the same trouble, but is in init/hw/init.qcom.rc, which this setting does not cover; it is in the android-system recipe's stubbed-services-gts28vewifi.
HALIUM_LEGACY_SKIP_SERVICES += "vendor.livedisplay-hal-2-0-samsung-qcom"
HALIUM_LEGACY_DROP_FILES = "/bin/install-recovery.sh /etc/recovery.img /etc/init/vendor_flash_recovery.rc \
    /bin/hw/android.hardware.gatekeeper@1.0-service.software /etc/init/android.hardware.gatekeeper@1.0-service.software.rc"

# Audio calibration, which this build keeps directly in /system/etc. libacdbloader opens
# /etc/acdbdata, which the include links to /vendor/etc/acdbdata.
# It takes them from a directory of the board type's name, MTP here (/sys/devices/soc0/hw_platform), else from /etc.
GTS28VEWIFI_ACDB = "Bluetooth_cal General_cal Global_cal Handset_cal Hdmi_cal Headset_cal Speaker_cal"
# The cameras' descriptions; without them the daemon finds no sensor.
GTS28VEWIFI_CAMERA_XML = "msm8976_camera_tabs2 s5k4h5yc_dw9807_chromatix s5k6b2yx_chromatix"
HALIUM_LEGACY_COPY_FILES = " \
    ${@' '.join('/system/etc/%s.acdb:/etc/acdbdata/MTP/%s.acdb' % (n, n) for n in d.getVar('GTS28VEWIFI_ACDB').split())} \
    /system/lib64/hw/sensors.msm8952.so:/lib64/hw/sensors.msm8952.so \
    /system/lib64/hw/gps.default.so:/lib64/hw/gps.default.so \
    /system/lib64/libshims_get_process_name.so:/lib64/libshims_get_process_name.so \
    /system/lib/libshims_camera.so:/lib/libshims_camera.so \
    ${@' '.join('/system/etc/camera/%s.xml:/etc/camera/%s.xml' % (n, n) for n in d.getVar('GTS28VEWIFI_CAMERA_XML').split())} \
"
# Sensors: the HAL above is 64-bit only and declared passthrough, and this build has no 64-bit
# android.hardware.sensors@1.0-service; sensorfw needs one on hwbinder. TODO: build it.

# Opened as /system/etc or /etc by the audio and GPS libraries.
HALIUM_LEGACY_GSI_FILES = "/system/etc/aanc_tuning_mixer.txt /system/etc/gps.conf /system/etc/izat.conf \
    /system/etc/flp.conf /system/etc/xtwifi.conf /system/etc/sap.conf"

# What the converter does not carry over, put into the finished vendor.img:
#  - pm-service's file capability, CAP_NET_BIND_SERVICE as in the LineageOS image (the only file there with
#    one). Without it the IPC router refuses its bind and it retries in a tight loop.
#  - the directory of the audio DSP's firmware for ueventd, which otherwise does not look on the modem
#    partition; without it the DSP stays off and there is no sound card.
#  - a link to a library of the media.swcodec APEX. libdroidmedia, which gst-droid loads on the host for the camera
#    app, needs it, and hybris looks in the system, vendor and odm directories only. The APEX is on the host through
#    /etc/android-host-apexes (systemd-machine-units). Other ports put the link in /odm/lib64 of the root filesystem;
#    here /odm is this image's own odm directory.
# Reads both back, as debugfs reports failures only as text.
python gts28vewifi_vendor_finish() {
    import os
    import subprocess

    img = os.path.join(d.getVar("UNPACKDIR"), "vendor.img")
    tmp = os.path.join(d.getVar("WORKDIR"), "gts28vewifi-finish")
    bb.utils.mkdirhier(tmp)

    def debugfs(*requests, write=False):
        script = os.path.join(tmp, "cmds")
        with open(script, "w") as f:
            f.write("\n".join(requests) + "\n")
        return subprocess.run(["debugfs"] + (["-w"] if write else []) + ["-f", script, img],
                              capture_output=True, check=True).stdout

    def cat(path):
        return subprocess.run(["debugfs", "-R", "cat " + path, img], capture_output=True, check=True).stdout

    cap = bytes.fromhex("0100000200040000000000000000000000000000")
    capfile = os.path.join(tmp, "cap")
    with open(capfile, "wb") as f:
        f.write(cap)

    old = cat("/ueventd.rc")
    if not old:
        bb.fatal("no /ueventd.rc in vendor.img")
    new = old.rstrip(b"\n") + b"\n\nfirmware_directories /vendor/firmware-modem/image/\n"
    rc = os.path.join(tmp, "ueventd.rc")
    with open(rc, "wb") as f:
        f.write(new)

    lib = "libcom.android.media.swcodec.apexcodecs.so"
    target = "/apex/com.android.media.swcodec/lib64/" + lib

    debugfs("ea_set -f %s /bin/pm-service security.capability" % capfile,
            "symlink /lib64/%s %s" % (lib, target),
            "rm /ueventd.rc", "write %s /ueventd.rc" % rc,
            "sif /ueventd.rc mode 0100644", "sif /ueventd.rc uid 0", "sif /ueventd.rc gid 0", write=True)

    back = os.path.join(tmp, "cap.back")
    debugfs("ea_get -f %s /bin/pm-service security.capability" % back)
    with open(back, "rb") as f:
        if f.read() != cap:
            bb.fatal("pm-service: the capability did not read back")
    if cat("/ueventd.rc") != new:
        bb.fatal("ueventd.rc did not read back")
    if cat("/lib64/" + lib).decode() != target:
        bb.fatal("the link to %s did not read back" % lib)
    if subprocess.run(["e2fsck", "-fn", img], capture_output=True).returncode != 0:
        bb.fatal("e2fsck rejects vendor.img")
}
do_halium_legacy_vendor[postfuncs] += "gts28vewifi_vendor_finish"
