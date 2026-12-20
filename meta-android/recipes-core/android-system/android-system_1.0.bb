DESCRIPTION = "System configuration and startup scripts for the Android compatibility layer"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-only;md5=c79ff39f19dfec6d293b95dea7b07891"

PR = "r29"

PACKAGE_ARCH = "${MACHINE_ARCH}"

# For some of the operations inside our setup script we need "real" sed!
# parse-android-dynparts + dmsetup are what map the Android "super" partition;
# mandatory from Android 10 and needed by mount-android.sh.
# python3-core/-misc: mount-apexes.py. Only reached on Android 10+ images,
# but the interpreter has to be present for it to run at all.
RDEPENDS:${PN} = "sed parse-android-dynparts libdevmapper python3-core python3-misc"
# binder-ping (start-android-hals.sh composer readiness probe, replacing lshal)
RDEPENDS:${PN} += "libgbinder-tools"
# modprobe/depmod, for the 45-vendor-modules pre-start hook
RDEPENDS:${PN} += "kmod"

# MediaTek combo-chip connectivity (WLAN/BT/GPS) bring-up. The recipe is generic
# and self-gating: its systemd units only start when the MTK connectivity kernel
# modules are actually present (ConditionPathExists), so pulling it in on every
# halium device is a no-op on non-MTK hardware.
# Halium only, matching mtk-connectivity's own COMPATIBLE_MACHINE: on mainline
# machines that recipe is skipped, and an unconditional RDEPENDS left
# android-system unbuildable there (it broke world for tissot).
RDEPENDS:${PN}:append:halium = " mtk-connectivity"

# For running the container we're using lxc (>= 1.0 required)
# we use this with lxc from meta-luneos:
# https://github.com/webOS-ports/meta-webos-ports/tree/master/meta-luneos/recipes-containers/lxc
# because we don't want to include whole meta-virtualization
# https://github.com/webOS-ports/meta-webos-ports/commit/000ba06e2075e14ce9939f38e8dae9f4eea5824b
# But the one form meta-virtualization should work as well.
#
# Not adding the runtime dependency here to keep yocto-check-layer happy
# without this layer depending on whole meta-virtualization
# RDEPENDS:${PN} += "lxc"

# We're the former android-initscripts package
RPROVIDES:${PN} = "android-initscripts"
RREPLACES:${PN} = "android-initscripts"
RCONFLICTS:${PN} = "android-initscripts"

inherit systemd useradd

# LXC uses Debian-style architecture names, Yocto does not. Kept as a function
# rather than an inline dict literal: bitbake expands ${@...} up to the first
# closing brace, so a dict inside one would be cut short.
def lxc_arch(d):
    mapping = {"aarch64": "arm64", "arm": "armhf", "x86_64": "x86_64", "i686": "i686"}
    target = d.getVar("TARGET_ARCH") or ""
    return mapping.get(target, target)

LXC_ARCH = "${@lxc_arch(d)}"

# Nothing but local files, so nothing ever lands in the default
# S = "${UNPACKDIR}/${BP}" and do_unpack warns about it.
S = "${UNPACKDIR}"

SRC_URI = " \
    file://android-system.service \
    file://wait-for-android.sh \
    file://start-android-hals.sh \
    file://mount-android.sh \
    file://mount-apexes.py \
    file://lxc-config \
    file://pre-start.sh \
    file://post-stop.sh \
    file://10-boot-marker \
    file://30-mount-nothing \
    file://40-rootfs-rw \
    file://45-vendor-modules \
    file://35-prop-halium \
    file://50-stub-services \
    file://stub-exit \
    file://stub-sleep \
    file://55-vintf-no-software-keymaster \
    file://60-camerahalserver-eager \
    file://65-extra-init \
    file://70-fpdata-dirs \
    file://mem-sleep.service \
    file://cpuidle-deep.service \
    file://mnt.mount \
"

# Create additional android users we need (need to have same UIDs as in android)
USERADD_PACKAGES = "${PN}"
USERADD_PARAM:${PN} = " \
                       -u 1000 -M system; \
                       -u 1001 -M radio; \
                       -u 1002 -M bluetooth; \
                       -u 1003 -M graphics; \
                       -u 1006 -M camera; \
                       -u 1007 -M log; \
                       -u 1008 -M compass; \
                       -u 1010 -M wifi; \
                       -u 1011 -M adb; \
                       -u 1012 -M install; \
                       -u 1013 -M media; \
                       -u 1014 -M dhcp; \
                       -u 1015 -M sdcard_rw; \
                       -u 1016 -M vpn; \
                       -u 1017 -M keystore; \
                       -u 1018 -M usb; \
                       -u 1019 -M drm; \
                       -u 1020 -M mdnsr; \
                       -u 1021 -M gps; \
                       -u 1023 -M media_rw; \
                       -u 1024 -M mtp; \
                       -u 1026 -M drmrpc; \
                       -u 1027 -M nfc; \
                       -u 1028 -M sdcard_r; \
                       -u 1029 -M clat; \
                       -u 1030 -M loop_radio; \
                       -u 1031 -M mediadrm; \
                       -u 1032 -M package_info; \
                       -u 1033 -M sdcard_pics; \
                       -u 1034 -M sdcard_av; \
                       -u 1035 -M sdcard_all; \
                       -u 1036 -M logd; \
                       -u 1037 -M shared_relro; \
                       -u 1038 -M dbus; \
                       -u 1039 -M tlsdate; \
                       -u 1040 -M mediaex; \
                       -u 1041 -M audioserver; \
                       -u 1042 -M metrics_coll; \
                       -u 1043 -M metricsd; \
                       -u 1044 -M webserv; \
                       -u 1045 -M debuggerd; \
                       -u 1046 -M mediacodec; \
                       -u 1047 -M cameraserver; \
                       -u 1048 -M firewall; \
                       -u 1049 -M trunks; \
                       -u 1050 -M nvram; \
                       -u 1051 -M dns; \
                       -u 1052 -M dns_tether; \
                       -u 1053 -M webview_zygote; \
                       -u 1054 -M vehicle_network; \
                       -u 1055 -M media_audio; \
                       -u 1056 -M media_video; \
                       -u 1057 -M media_image; \
                       -u 1058 -M tombstoned; \
                       -u 1059 -M media_obb; \
                       -u 1060 -M ese; \
                       -u 1061 -M ota_update; \
                       -u 1062 -M automotive_evs; \
                       -u 1063 -M lowpan; \
                       -u 1064 -M hsm; \
                       -u 1065 -M reserved_disk; \
                       -u 1066 -M statsd; \
                       -u 1067 -M incidentd; \
                       -u 1068 -M secure_element; \
                       -u 1069 -M lmkd; \
                       -u 1070 -M llkd; \
                       -u 1071 -M iorapd; \
                       -u 1072 -M gpu_service; \
                       -u 1073 -M network_stack; \
                       -u 1074 -M gsid; \
                       -u 1075 -M fsverity_cert; \
                       -u 1076 -M credstore; \
                       -u 1077 -M external_storage; \
                       -u 1078 -M ext_data_rw; \
                       -u 1079 -M ext_obb_rw; \
                       -u 1080 -M context_hub; \
                       -u 1081 -M virtmanager; \
                       -u 1082 -M artd; \
                       -u 1083 -M uwb; \
                       -u 1084 -M thread_network; \
                       -u 1085 -M diced; \
                       -u 1086 -M dmesgd; \
                       -u 1087 -M jc_weaver; \
                       -u 1088 -M jc_strongbox; \
                       -u 1089 -M jc_identitycred; \
                       -u 1090 -M sdk_sandbox; \
                       -u 1091 -M security_log_writer; \
                       -u 1092 -M prng_seeder; \
                       -u 2000 -M shell; \
                       -u 2001 -M cache; \
                       -u 2002 -M diag; \
                       -u 2901 -M oem_2901; \
                       -u 2902 -M oem_2902; \
                       -u 2903 -M oem_2903; \
                       -u 2904 -M oem_2904; \
                       -u 2905 -M oem_2905; \
                       -u 2906 -M oem_2906; \
                       -u 3001 -M net_bt_admin; \
                       -u 3002 -M net_bt; \
                       -u 3003 -M inet; \
                       -u 3004 -M net_raw; \
                       -u 3005 -M net_admin; \
                       -u 3006 -M net_bw_stats; \
                       -u 3007 -M net_bw_acct; \
                       -u 3008 -M net_bt_stack; \
                       -u 3009 -M readproc; \
                       -u 3010 -M wakelock; \
                       -u 3011 -M uhid; \
                       -u 3012 -M readtracefs; \
                       -u 9997 -M everybody; \
                       -u 9998 -M misc; \
                       -u 9999 -M nobody; "

# Namespaces the container does not unshare, see lxc-config. "net" gives it the host's interfaces.
ANDROID_LXC_KEEP_NS ?= "ipc user"

do_install() {
    install -d ${D}${systemd_unitdir}/system
    install -m 0644 ${UNPACKDIR}/android-system.service ${D}${systemd_unitdir}/system

    install -d ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/wait-for-android.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/mount-android.sh ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/mount-apexes.py ${D}${bindir}
    install -m 0755 ${UNPACKDIR}/start-android-hals.sh ${D}${bindir}

    install -d ${D}${localstatedir}/lib/lxc/android
    install -m 0644 ${UNPACKDIR}/lxc-config ${D}${localstatedir}/lib/lxc/android/config
    sed -i -e "s|@LXC_ARCH@|${LXC_ARCH}|" ${D}${localstatedir}/lib/lxc/android/config
    sed -i -e "s|@LXC_KEEP_NS@|${ANDROID_LXC_KEEP_NS}|" ${D}${localstatedir}/lib/lxc/android/config
    install -m 0755 ${UNPACKDIR}/pre-start.sh ${D}${localstatedir}/lib/lxc/android/
    install -m 0755 ${UNPACKDIR}/post-stop.sh ${D}${localstatedir}/lib/lxc/android/

    install -d ${D}${localstatedir}/lib/lxc/android/pre-start.d
    install -m 0755 ${UNPACKDIR}/10-boot-marker ${D}${localstatedir}/lib/lxc/android/pre-start.d/
    install -m 0755 ${UNPACKDIR}/30-mount-nothing ${D}${localstatedir}/lib/lxc/android/pre-start.d/
    install -m 0755 ${UNPACKDIR}/40-rootfs-rw ${D}${localstatedir}/lib/lxc/android/pre-start.d/
    install -m 0755 ${UNPACKDIR}/45-vendor-modules ${D}${localstatedir}/lib/lxc/android/pre-start.d/
    install -m 0755 ${UNPACKDIR}/35-prop-halium ${D}${localstatedir}/lib/lxc/android/pre-start.d/
    install -m 0755 ${UNPACKDIR}/50-stub-services ${D}${localstatedir}/lib/lxc/android/pre-start.d/

    # Per-codename opt-in for 45-vendor-modules. Empty here: force-loading the
    # stock vendor modules is a per-device decision (see the hook), so a device
    # layer drops a file named after its codename in to ask for it.
    install -d ${D}${localstatedir}/lib/lxc/android/vendor-modules.d

    # Per-codename stub lists. 50-stub-services picks the one matching the
    # phone, so a device with no rootfs of its own can still have a list.
    install -d ${D}${localstatedir}/lib/lxc/android/stubbed-services.d

    install -d ${D}${localstatedir}/lib/lxc/android/stubs
    install -m 0755 ${UNPACKDIR}/stub-exit ${D}${localstatedir}/lib/lxc/android/stubs/
    install -m 0755 ${UNPACKDIR}/stub-sleep ${D}${localstatedir}/lib/lxc/android/stubs/
    install -m 0755 ${UNPACKDIR}/55-vintf-no-software-keymaster ${D}${localstatedir}/lib/lxc/android/pre-start.d/
    install -m 0755 ${UNPACKDIR}/60-camerahalserver-eager ${D}${localstatedir}/lib/lxc/android/pre-start.d/
    install -m 0755 ${UNPACKDIR}/65-extra-init ${D}${localstatedir}/lib/lxc/android/pre-start.d/

    # Per-codename init scripts for 65-extra-init; a device layer adds a directory named after its codename.
    install -d ${D}${localstatedir}/lib/lxc/android/extra-init.d
    install -m 0755 ${UNPACKDIR}/70-fpdata-dirs ${D}${localstatedir}/lib/lxc/android/pre-start.d/

    install -d ${D}${localstatedir}/lib/lxc/android/rootfs

    # Deep suspend rather than s2idle; see the unit for why it waits.
    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${UNPACKDIR}/mem-sleep.service ${D}${systemd_system_unitdir}/mem-sleep.service
    install -m 0644 ${UNPACKDIR}/cpuidle-deep.service ${D}${systemd_system_unitdir}/cpuidle-deep.service

    # /mnt in memory; see the unit. Enabled by hand like android-system.service,
    # and for a stronger reason: the systemd class would restart it on every
    # upgrade, and a fresh tmpfs over /mnt on a running phone hides every
    # /mnt/vendor mount underneath the container.
    install -m 0644 ${UNPACKDIR}/mnt.mount ${D}${systemd_system_unitdir}/mnt.mount
    install -d ${D}${sysconfdir}/systemd/system/local-fs.target.wants
    ln -sf ${systemd_system_unitdir}/mnt.mount \
        ${D}${sysconfdir}/systemd/system/local-fs.target.wants/mnt.mount

    # Mount points mount-android.sh and the initramfs mount onto. They were
    # made at the first boot by mkdir, which a read-only rootfs refuses, and
    # without /vendor_dlkm the vendor's modules do not load.
    install -d ${D}/android ${D}/userdata ${D}/apex ${D}/odm ${D}/vendor_dlkm

    # What the Halium initramfs mounts its kernel modules overlay on
    # (mount_kernel_modules). A rootfs without packaged kernel modules - the
    # generic halium-arm64 one - has no /usr/lib/modules otherwise, and the
    # initramfs then falls back to copying into the rootfs, which a read-only
    # rootfs refuses (seen on q25: "cannot create /rfs/lib/modules/<kver>").
    install -d ${D}${nonarch_base_libdir}/modules

    # The host's libprocessgroup (every hybris client) reads these from /etc;
    # see link_cgroup_descriptions in mount-android.sh, which made the links at
    # the first boot. An Android too old to ship them leaves them dangling,
    # which reads the same as missing.
    for f in cgroups.json task_profiles.json; do
        ln -sf /android/system/etc/$f ${D}${sysconfdir}/$f
    done

    # Compatibility symlinks for the Android filesystem layout.
    #
    # These live here rather than in android-system-image because they describe
    # where the container mounts things, not what is mounted. A machine whose GSI
    # is a separate artifact installs no android-system-image at all, and without
    # /system the GSI's own /android/system_ext -> /system/system_ext (an absolute
    # symlink, resolved in the host's namespace) points nowhere. mount-apexes.py
    # then finds no VNDK APEX, and every vendor library fails with
    # 'library "libcutils.so" not found'.
    #
    # /vendor is always /android/vendor: whether it came from a vendor.img or from
    # the device's own partition, mount-android.sh puts it there.
    for i in cache data factory firmware persist system vendor; do
        ln -sf /android/$i ${D}/$i
    done

    # Somehow during post installation the link for android-system.service isn't created
    install -d ${D}${sysconfdir}/systemd/system/basic.target.requires
    ln -sf ${systemd_unitdir}/system/android-system.service \
        ${D}${sysconfdir}/systemd/system/basic.target.requires/android-system.service
}

FILES:${PN} += "/cache /data /factory /firmware /persist /system /vendor /android /userdata /apex /odm /vendor_dlkm ${nonarch_base_libdir}/modules"
FILES:${PN} += "${sysconfdir}/cgroups.json ${sysconfdir}/task_profiles.json"

# The stubs are shebanged "#!/system/bin/sh": they are bind-mounted over Android
# service binaries and only ever run inside the container's mount namespace,
# where that is Android's mksh. Nothing on the host rootfs provides it, so the
# file-rdeps scanner flags them. Split them into their own package so the check
# stays on for the rest of the recipe, which does depend on host interpreters.
PACKAGE_BEFORE_PN = "${PN}-stubs"
FILES:${PN}-stubs = "${localstatedir}/lib/lxc/android/stubs"
INSANE_SKIP:${PN}-stubs += "file-rdeps"
RDEPENDS:${PN} += "${PN}-stubs"

# Deliberately NOT in SYSTEMD_SERVICE, and enabled by hand below.
#
# systemd.bbclass generates a postinst that runs "systemctl --no-block restart"
# for every unit in SYSTEMD_SERVICE whenever the package is upgraded on a
# running system, and a prerm that stops it. For this package that unit is the
# entire Android container: an upgrade therefore tears down lxc and with it
# every vendor HAL - display, WiFi, modem, audio - underneath a live session.
# Measured on sargo (2026-09-19): two upgrades over the network, two hard
# downs, the first ending in androidboot.bootreason=kernel_panic.
#
# There is no class knob to keep the enable and drop the restart, so do the
# enablement here. An upgrade then only lays the new container files down and
# the next boot picks them up, which is the only point at which they can take
# effect anyway: pre-start.d hooks, the stub lists and the lxc config are all
# read when the container starts.
SYSTEMD_SERVICE:${PN} = ""

# With the unit out of SYSTEMD_SERVICE the class no longer adds it to the
# package, so name it here.
FILES:${PN} += "${systemd_system_unitdir}/android-system.service"
FILES:${PN} += "${systemd_system_unitdir}/mem-sleep.service"
FILES:${PN} += "${systemd_system_unitdir}/cpuidle-deep.service"
FILES:${PN} += "${systemd_system_unitdir}/mnt.mount"

pkg_postinst:${PN}() {
    if type systemctl >/dev/null 2>/dev/null; then
        OPTS=""
        if [ -n "$D" ]; then
            OPTS="--root=$D"
        fi
        systemctl $OPTS enable android-system.service
        systemctl $OPTS enable mem-sleep.service
        systemctl $OPTS enable cpuidle-deep.service
        if [ -z "$D" ]; then
            systemctl daemon-reload
        fi
    fi
}

# Android property overrides for the Halium 16 GSI itself, bind-mounted over its
# /system/etc/prop.halium by lxc-config: bpf.progs_loaded, which the GSI never
# sets and every Pixel Android 17 health HAL waits for (no sound, stalled
# sensors without it). See the file.
#
# On every Halium machine, not only halium-arm64: the Pixels (bluejay, panther,
# tokay, tegu, cubs) build their own luneos-dev-image for the fastboot package,
# and a MACHINE_ARCH package built for them never sees the halium-arm64
# override. A machine with its own prop.halium-<device> (meta-samsung's sm-t220
# and a3-2015-halium, meta-xiaomi's tissot-halium and mido-halium) still gets
# only its own file: those bbappends' do_install:append run after this one and
# write the same path, as before.
# ro.fstype.data, which depends on the phone's userdata, is added at container
# start by the 35-prop-halium pre-start hook, on every machine.
SRC_URI:append:halium = " file://prop.halium-halium-arm64"

do_install:append:halium() {
    install -d ${D}${libdir}/droid-system-overlay/etc
    install -m 0644 ${UNPACKDIR}/prop.halium-halium-arm64 \
        ${D}${libdir}/droid-system-overlay/etc/prop.halium
}

FILES:${PN}:append:halium = " ${libdir}/droid-system-overlay"
