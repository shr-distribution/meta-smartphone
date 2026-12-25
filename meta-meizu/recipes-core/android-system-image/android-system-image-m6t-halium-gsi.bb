# The 16.0 GSI on the Meizu M6T, whose Halium 9 build predates Treble.
#
# The M6T never had a /vendor partition: its Halium 9 build (LineageOS 16.0, built
# from source in /media/herrie/HaliumDisk/9.0) is one monolithic system-as-root
# system.img with the MT6750 vendor payload under /system/vendor. This recipe derives
# a Treble vendor.img from that image (see android-system-image-legacy-gsi.inc and
# lib/halium/legacy_vendor.py) and ships it beside the plain 16.0 GSI.
require recipes-core/android-system-image/android-system-image-legacy-gsi.inc
require recipes-core/android-system-image/android-system-image-legacy-a9-services.inc

COMPATIBLE_MACHINE = "m6t-halium"

# No vendor.img has been published for the M6T yet, so it is derived here from the
# device system.img. The image is a local from-source build; point at it directly.
HALIUM_LEGACY_DEVICE_URL = "file:///media/herrie/HaliumDisk/9.0/M6T-halium-device.tar.gz"
HALIUM_LEGACY_DEVICE_SHA256 = "6e9481cd45e0064f7b9f138c150979f1c2f3cc655da6e708942ca977bdbc1416"

# A from-source Android 9 build links its vendor against VNDK 28.
HALIUM_LEGACY_VNDK = "28"

# The 32-bit GSI (the android-system-image-legacy-gsi.inc default, halium_arm).
# The M6T is a pre-Treble Android-9 device, so its derived vendor is the A9
# 32-bit HAL stack and the LuneOS userland (the m6t-halium machine) is 32-bit to
# match; the arm64 kernel (m6t-halium-kernel) runs it via CONFIG_COMPAT. An
# earlier arm64 GSI attempt failed: a 64-bit compositor cannot use the A9 32-bit
# hwcomposer/gralloc or the 32-bit a9 composer service, and loading the HAL in
# process hit a libgui ABI clash. Every working A9 legacy-gsi device is 32-bit.

# The M6T's monolithic Halium 9 build ran gralloc as a service of its own (its
# vendor ships android.hardware.graphics.allocator@2.0-service) but let
# SurfaceFlinger load the hwcomposer passthrough (hwcomposer.mt6750.so) in
# process - it never ran a composer service. Under the Android 16 GSI there is
# no SurfaceFlinger, and surface-manager (libhwc2_compat_layer) expects a served
# IComposer, so it died with "failed to get hwcomposer service". The required
# android-system-image-legacy-a9-services supplies the A9 composer@2.1-service
# wrapper and the permissioncache shim it needs; binderising the graphics HALs
# flips their /vendor manifest entries from passthrough to hwbinder so
# getService() finds them. Same arrangement as mako-halium.
#
# But legacy_vendor.py's adapt_vintf only flips entries in an existing
# /vendor/etc/vintf/manifest.xml, and this monolithic A9 vendor has none - it
# kept its HIDL manifest at the pre-Treble flat path /vendor/manifest.xml, which
# Android 16 VINTF ignores. So nothing was declared in the manifest VINTF reads,
# hwservicemanager refused the composer and allocator services ("must be in VINTF
# manifest in order to register/get") and they exited. We ship a proper
# /vendor/etc/vintf/manifest.xml below (the flat manifest plus a composer@2.1
# hwbinder entry the A9 build never had) so both services can register.
HALIUM_LEGACY_BINDERIZED_HALS = "android.hardware.graphics.composer android.hardware.graphics.allocator"

# The device system.img is an external from-source build referenced by absolute
# file:// path, not content committed into a layer; the srcuri-private-key scanner
# flags the Android test signing keys inside it (testkey.x509.pem and the like),
# which are a normal part of any AOSP system image, not a leaked secret.
ERROR_QA:remove = "srcuri-private-key"
WARN_QA:remove = "srcuri-private-key"

# The MT6750 board init and its ueventd rules. init.mt6755.usb.rc is left out on
# purpose: the container's init must not drive the USB gadget the host's adbd owns.
HALIUM_LEGACY_INIT_FILES = "init.mt6755.rc ueventd.mt6755.rc"

FILESEXTRAPATHS:prepend := "${THISDIR}/android-system-image-m6t-halium-gsi:"

# The VINTF device manifest and the HAL-suffix properties the monolithic A9 build
# never shipped (see the HALIUM_LEGACY_BINDERIZED_HALS note above):
#   m6t-vintf-manifest.xml  the flat /vendor/manifest.xml plus a composer@2.1
#                           hwbinder entry, installed where Android 16 VINTF reads it
#   m6t-gfx-props.rc        points hw_get_module() at hwcomposer.mt6750.so /
#                           gralloc.mt6750.so (ro.board.platform is mt6755, the HALs mt6750)
SRC_URI += " \
    file://m6t-vintf-manifest.xml \
    file://m6t-gfx-props.rc \
    file://m6t-bt-props.rc \
    file://audio_device.xml \
    file://m6t-allocator.rc \
    file://m6t-composer.rc \
    file://m6t-modem.rc \
    file://m6t-gps.rc \
    file://m6t-camera.rc \
    file://media_profiles.xml \
    file://20-hybris-sphal.conf \
"

# The old image is a 64-bit build and the GSI is 32-bit only, so the services the vendor brings along as
# 64-bit binaries (allocator, configstore, vndservicemanager) cannot start. They are replaced with 32-bit
# ones, and the graphics services get the shims the MT6750 libraries need.
DEPENDS += "m6t-vendor-shims"
M6T_SHIMS = "${STAGING_LIBDIR}/m6t-vendor-shims"
HALIUM_LEGACY_EXTRA_FILES += " \
    ${HALIUM_LEGACY_A9_CONFIGSTORE} \
    ${HALIUM_LEGACY_A9_VNDSERVICEMANAGER} \
    ${HALIUM_LEGACY_A9_NATIVEHELPER} \
    ${HALIUM_LEGACY_A9_BIN}/bin/hw/android.hardware.graphics.allocator@2.0-service:/bin/hw/android.hardware.graphics.allocator@2.0-service:755:replace \
    m6t-allocator.rc:/etc/init/android.hardware.graphics.allocator@2.0-service.rc:644:replace \
    m6t-composer.rc:/etc/init/android.hardware.graphics.composer@2.1-service.rc:644:replace \
    ${M6T_SHIMS}/libmtk_hwc_shim.so:/lib/libmtk_hwc_shim.so:644 \
    ${M6T_SHIMS}/libmali_compat.so:/lib/libmali_compat.so:644 \
    ${M6T_SHIMS}/libpermcache_shim.so:/lib/libpermcache_shim.so:644 \
    ${M6T_SHIMS}/libm6t_ril_shim.so:/lib/libm6t_ril_shim.so:644 \
    ${M6T_SHIMS}/libm6t_gps_shim.so:/lib/libm6t_gps_shim.so:644 \
"
HALIUM_LEGACY_LD_SHIMS = " \
    libGLES_mali.so|libmali_compat.so \
    gralloc.mt6750.so|libmali_compat.so \
    libpqservice.so|libpermcache_shim.so \
    libmedia.so|libpermcache_shim.so \
"
# These daemons call liblog without linking it, so the Android 16 linker refuses to start them.
HALIUM_LEGACY_LD_SHIMS += " \
    fuelgauged|liblog.so \
    fuelgauged_nvram|liblog.so \
    nvram_daemon|liblog.so \
    thermal_manager|liblog.so \
    mnld|liblog.so \
    mnld|libm6t_gps_shim.so \
    gsm0710muxd|liblog.so \
"

# The radio. mtk-ril.so runs in the rild of HALIUM_LEGACY_A9_MTK_RIL, and wants two calls that only
# MediaTek's libnetutils had. ccci_fsd looks for the modem's protected files in /protect_f and /protect_s.
HALIUM_LEGACY_RENAME_LIBS = "librilmtk.so:librilimp.so"
HALIUM_LEGACY_LD_SHIMS += "mtk-ril.so|libm6t_ril_shim.so"
HALIUM_LEGACY_GSI_LINKS = " \
    /protect_f:/mnt/vendor/protect_f \
    /protect_s:/mnt/vendor/protect_s \
"
# Nothing may start stop_modem: it is a service that waits for a property, and start-android-hals.sh starts those.
HALIUM_LEGACY_SKIP_SERVICES += "ril-daemon start_modem stop_modem audio-daemon"

# The old tree has 64-bit copies of these ICU and liblogwrap libraries in /vendor/lib, where they hide the
# 32-bit ICU 60 of /system/lib that libmedia.so is built against. Its 32-bit libxml2.so wants ICU 56, which
# exists in no 32-bit form; without it libaudio_param_parser.so gets the one of the VNDK, which needs no ICU.
# The seccomp policy of configstore is the one of the 64-bit service and kills the 32-bit one with SIGSYS;
# the service runs without a filter when it finds no policy.
HALIUM_LEGACY_DROP_FILES = " \
    /lib/libicuuc.so \
    /lib/libicui18n.so \
    /lib/liblogwrap.so \
    /lib/libxml2.so \
    /etc/seccomp_policy/configstore@1.1.policy \
"

# MediaTek's picture-quality daemon has only ever crash-looped here for want of the PermissionCache that
# libpqservice.so now gets. The display is set up without it, so leave it out rather than start it.
HALIUM_LEGACY_SKIP_SERVICES += "pq"

# Vendor services that can do nothing here. init restarts each of them every five seconds for ever, which
# kept the load of the idle phone above 10.
# 64-bit programs; the GSI is 32-bit only:
HALIUM_LEGACY_SKIP_SERVICES += " \
    aal akmd09911 batterywarning ifaad program_binary teei_daemon thermald vendor.fps_hal \
    vendor.health-hal-1-0 vendor.thermal-hal-1-0 vendor.wifi_hal_legacy \
"
# Calibration daemons of magnetometers the M6T does not have (it has an MMC3630X):
HALIUM_LEGACY_SKIP_SERVICES += " \
    akmd8963 akmd8975 ami304d bmm050d geomagneticd mc6420d msensord orientationd s62xd \
"
# Programs that exit at once, for want of libraries or services of the Flyme framework.
HALIUM_LEGACY_SKIP_SERVICES += " \
    MtkCodecService NvRAMAgent ThermalIndicator agpsd epdg_wod ged_srv mobile_log_d slpd thermal \
    thermalloadalgod vtservice \
"
# Loggers for MediaTek's desktop tools, the IMS stack, and the boot logo writer:
HALIUM_LEGACY_SKIP_SERVICES += " \
    bootlogoupdater emdlogger1 emdlogger2 emdlogger3 emdlogger5 mal-daemon mdlogger netdiag \
"

# The camera HAL (camera.mt6750.so, of Android 7). Its libraries want things that only Flyme or Android 7 has;
# see camera_shim.c of m6t-vendor-shims.
HALIUM_LEGACY_EXTRA_FILES += " \
    ${HALIUM_LEGACY_A9_CAMERA_IMPL} \
    ${HALIUM_LEGACY_A9_BIN}/bin/hw/android.hardware.camera.provider@2.4-service:/bin/hw/android.hardware.camera.provider@2.4-service:755:replace \
    m6t-camera.rc:/etc/init/android.hardware.camera.provider@2.4-service.rc:644:replace \
    ${M6T_SHIMS}/libm6t_camera_shim.so:/lib/libm6t_camera_shim.so:644 \
    media_profiles.xml:/etc/media_profiles.xml:644:replace \
    media_profiles.xml:/etc/media_profiles_V1_0.xml:644:replace \
"
HALIUM_LEGACY_LD_SHIMS += " \
    libcam.utils.sensorlistener.so|libm6t_camera_shim.so \
    libcam_utils.so|libm6t_camera_shim.so \
    libcam_utils.so|libutilscallstack.so \
    libmtk_mmutils.so|libm6t_camera_shim.so \
    libeffecthal.base.so|libm6t_camera_shim.so \
    libvfb_render.so|libm6t_camera_shim.so \
    camera.mt6750.so|libm6t_camera_shim.so|libmeizucamera.so \
    libcam.camnode.so|libm6t_camera_shim.so|libcamera_bokehutils.so \
    libcam.client.so|libm6t_camera_shim.so|libcamera_bokehutils.so \
    libcam.paramsmgr.so|libm6t_camera_shim.so|libcamera_bokehutils.so \
    libcam.camadapter.so|libm6t_camera_shim.so|libskia.so|libarcsoft_high_dynamic_range.so|libarcsoft_beautyshot.so \
    libcam.common.meizu.so|libm6t_camera_shim.so|libandroid_runtime.so|libjnigraphics.so|libandroid.so \
    libphoto_timestamp.so|libm6t_camera_shim.so|libjnigraphics.so|libandroid.so \
    libmpbase.so|libm6t_camera_shim.so|libandroid.so \
"

# The vendor's libraries allocate the 136 bytes that a GraphicBuffer of Android 7 took and have libui construct
# one there. Android 9's takes 144. Each of these is the "mov r0, #136" before such an operator new.
HALIUM_LEGACY_BYTE_PATCHES = " \
    /lib/libMtkOmxVenc.so:1159a:4ff08800:4ff09000 \
    /lib/libMtkOmxVenc.so:141aa:8820:9020 \
    /lib/libcam.camnode.so:42336:8820:9020 \
    /lib/libcam.camnode.so:451a8:8820:9020 \
    /lib/libcam.client.so:1d516:8820:9020 \
    /lib/libcam.common.meizu.so:11bae:8820:9020 \
    /lib/libcam.common.meizu.so:11c14:8820:9020 \
    /lib/libcam.common.meizu.so:11c7c:8820:9020 \
    /lib/libcam.common.meizu.so:11dd4:8820:9020 \
    /lib/libcam.common.meizu.so:11f58:8820:9020 \
    /lib/libcam.common.meizu.so:11fbc:8820:9020 \
    /lib/libcam.common.meizu.so:12016:8820:9020 \
    /lib/libcam.common.meizu.so:120da:8820:9020 \
    /lib/libcam_utils.so:11cac:8820:9020 \
    /lib/libcam_utils.so:120de:8820:9020 \
    /lib/libeffecthal.base.so:1516e:8820:9020 \
    /lib/libeffecthal.base.so:158f8:8820:9020 \
    /lib/libgui_ext.so:b76a:8820:9020 \
    /lib/libmtk_mmutils.so:1b5a:8820:9020 \
    /lib/libui_ext.so:51cc:8820:9020 \
    /lib/libui_ext.so:5298:8820:9020 \
"
# The camera HAL says that the front camera (S5K4H7) is mounted at 90 degrees, which turns its picture upside
# down; the interface of the older Android versions says 270, and that is right. "movs r0, #90; add r1, sp, #640;
# str r0, [sp, #640]; mov r0, r5" becomes "movw r3, #270; add r1, sp, #640; str r3, [r1]": r0 already is the
# object, which the constructor called before this returns.
HALIUM_LEGACY_BYTE_PATCHES += " \
    /lib/libcam.halsensor.so:2f514:5a20a0a9a0902846:40f20e13a0a90b60 \
"
# libbwc.so, which the Mali driver needs in the end, names libnetutils.so as a dependency and uses nothing of it. Waydroid
# runs Android 17 on that driver, and its image has no libnetutils for the vendor's libraries. (liblog.so it has already.)
HALIUM_LEGACY_LD_SHIMS += "libbwc.so|liblog.so|libnetutils.so"

# The Mali driver allocates its damage regions with the 20 bytes of Android 7's Region and reads the fields. In the
# Android 17 of Waydroid a Region is bigger and begins differently, so the driver gets the one of libmali_compat.so:
# "Region" becomes "Regio7" in the names of the seven functions it imports. The offsets are those of the file as
# HALIUM_LEGACY_LD_SHIMS leaves it.
HALIUM_LEGACY_BYTE_PATCHES += " \
    /lib/egl/libGLES_mali.so:17ab8b9:526567696f6e:526567696f37 \
    /lib/egl/libGLES_mali.so:17ab8d5:526567696f6e:526567696f37 \
    /lib/egl/libGLES_mali.so:17ab932:526567696f6e:526567696f37 \
    /lib/egl/libGLES_mali.so:17abb0d:526567696f6e:526567696f37 \
    /lib/egl/libGLES_mali.so:17abb27:526567696f6e:526567696f37 \
    /lib/egl/libGLES_mali.so:17abb8e:526567696f6e:526567696f37 \
    /lib/egl/libGLES_mali.so:17abbbb:526567696f6e:526567696f37 \
"

do_install:append() {
    install -d ${D}${sysconfdir}/systemd/system.conf.d
    install -m 0644 ${UNPACKDIR}/20-hybris-sphal.conf ${D}${sysconfdir}/systemd/system.conf.d/20-hybris-sphal.conf
}
# The Halium 9 build has an empty audio_device.xml, so the audio HAL knows no way to
# switch the speaker, earpiece or microphone on. Ship the one from the stock firmware
# (Flyme 6.3.4.1Q), in place of the empty one.
HALIUM_LEGACY_EXTRA_FILES += " \
    ${HALIUM_LEGACY_A9_BT} \
    ${HALIUM_LEGACY_A9_SENSORS} \
    ${HALIUM_LEGACY_A9_GNSS} \
    ${HALIUM_LEGACY_A9_MTK_RIL} \
    m6t-modem.rc:/etc/init/m6t-modem.rc:644 \
    m6t-gps.rc:/etc/init/m6t-gps.rc:644 \
    m6t-bt-props.rc:/etc/init/m6t-bt-props.rc:644 \
    audio_device.xml:/etc/audio_device.xml:644:replace \
    m6t-vintf-manifest.xml:/etc/vintf/manifest.xml:644 \
    m6t-gfx-props.rc:/etc/init/m6t-gfx-props.rc:644 \
"

# The MT6750 audio HAL (audio.primary.mt6750.so, via libmedia -> libgui) hard-links three
# HIDL leaf libraries - android.hardware.configstore@1.0 / @1.1 / -utils. The Android 16
# GSI provides those only from its com.android.vndk.v28 APEX, which lives in /system_ext/apex
# and is NOT auto-activated in the LuneOS container, so at runtime they are unresolvable and
# the custom hybris linker fails the HAL's dlopen with an empty reason (droid-util EINVAL).
# The device's own Android-9 /system/lib still carries them as plain 32-bit libraries (they
# were VNDK-apex-only from Android 10), so pull them into /vendor/lib; extra_libs pulls a
# library even when the platform "provides" it.
HALIUM_LEGACY_EXTRA_LIBS += " \
    android.hardware.configstore@1.0.so \
    android.hardware.configstore@1.1.so \
    android.hardware.configstore-utils.so \
"
