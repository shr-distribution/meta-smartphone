#!/bin/sh
# Map and mount the device's own Android partitions before the container starts.
#
# Ported from droidian/lxc-android's usr/sbin/mount-android.sh, adapted to
# LuneOS's layout (everything under /android rather than Droidian's / plus
# BIND_MOUNT_PATH) and rewritten in POSIX sh, since /bin/sh here is busybox and
# the original relies on bash [[ ]] and += .
#
# Why this runs from systemd rather than the initramfs, where
# initramfs-scripts-halium currently does a simpler version of the same job:
# udev is not running in the initramfs, so /dev/disk/by-* does not exist, and
# neither dmsetup nor parse-android-dynparts are available there. Dynamic
# partitions need all three. From Android 10 'super' is mandatory - and sargo
# gets retrofit dynamic partitions from Android 11 - so the initramfs approach
# cannot survive the move off an Android 9 vendor.
#
# The script is idempotent: anything already mounted (e.g. by the initramfs on
# a legacy layout) is left alone.

ANDROID_ROOT="${ANDROID_ROOT:-/android}"

log() { echo "mount-android: $*"; }

[ -d "$ANDROID_ROOT" ] || { log "$ANDROID_ROOT missing, nothing to do"; exit 0; }

# --- room in /dev for the container's property area --------------------------
# The container's init builds one 128K prop_area per SELinux property context
# under /dev/__properties__, which the LXC config bind-mounts from the host, so
# the files land on the host's /dev. systemd caps that at 4M (TMPFS_LIMITS_DEV)
# and an Android 16 GSI has ~557 contexts: the tmpfs runs out of pages part-way
# through PropertyInit and the mmap write takes SIGBUS. init is built with
# REBOOT_BOOTLOADER_ON_PANIC, so its handler turns that into reboot(), which the
# pid namespace delivers as SIGHUP - LXC reports only "ended on signal
# Hangup(1)" and nothing is logged, because this happens before the container
# ever gets a working /dev/kmsg. Android 11 fitted in 4M; 16 does not.
dev_kb=$(df -k /dev 2>/dev/null | awk 'NR==2 {print $2}')
if [ -n "$dev_kb" ] && [ "$dev_kb" -lt 131072 ]; then
    if mount -o remount,size=128m /dev 2>/dev/null; then
        log "grew /dev from ${dev_kb}K to 128M for the container property area"
    else
        log "WARNING: could not grow /dev (${dev_kb}K); container init may take SIGBUS in PropertyInit"
    fi
fi

# A/B slot. Android 12 moved androidboot.* from the kernel cmdline to bootconfig,
# so check both.
ab_slot_suffix=""
if [ -e /proc/bootconfig ]; then
    ab_slot_suffix=$(grep -o 'androidboot\.slot_suffix *= *".."' /proc/bootconfig 2>/dev/null | cut -d '"' -f2)
fi
if [ -z "$ab_slot_suffix" ]; then
    ab_slot_suffix=$(grep -o 'androidboot\.slot_suffix=..' /proc/cmdline 2>/dev/null | cut -d '=' -f2)
fi
[ -n "$ab_slot_suffix" ] && log "A/B slot suffix is $ab_slot_suffix"

# Resolve a partition label to a device node. On A/B systems not every partition
# is duplicated, so try the suffixed name first and fall back to the bare one.
find_partition_path() {
    _label=$1
    _path="/dev/$_label"
    for _dir in by-partlabel by-name by-label by-path by-uuid by-partuuid by-id; do
        if [ -e "/dev/disk/$_dir/$_label$ab_slot_suffix" ]; then
            _path="/dev/disk/$_dir/$_label$ab_slot_suffix"
            break
        elif [ -e "/dev/disk/$_dir/$_label" ]; then
            _path="/dev/disk/$_dir/$_label"
            break
        fi
    done
    echo "$_path"
}

# Drop flags the kernel will reject outside of an SELinux-enforcing Android.
parse_mount_flags() {
    echo "$1" | tr ',' '\n' | grep -vE '^(context|fscontext|defcontext|rootcontext|trusted)' \
        | paste -sd ',' - 2>/dev/null || \
    echo "$1" | tr ',' '\n' | grep -vE '^(context|fscontext|defcontext|rootcontext|trusted)' \
        | tr '\n' ',' | sed 's/,$//'
}

# Try each candidate device until one mounts and looks like the real thing.
try_mount_validated() {
    _target=$1; _marker=$2; shift 2
    mountpoint -q "$_target" 2>/dev/null && return 0
    [ -e "$_target$_marker" ] && return 0
    mkdir -p "$_target"
    for _dev in "$@"; do
        [ -e "$_dev" ] || continue
        log "trying $_dev for $_target"
        if mount -o ro "$_dev" "$_target" 2>/dev/null; then
            if [ -e "$_target$_marker" ]; then
                log "mounted $_dev at $_target"
                return 0
            fi
            log "$_dev is not a valid $_target (no $_marker)"
            umount "$_target" 2>/dev/null
        fi
    done
    return 1
}

# --- binderfs ---------------------------------------------------------------
# From Android 11 (kernel 5.x) the binder nodes come from binderfs rather than
# static /dev/binder* devices. Mount it on the host so the container config's
# optional bind of /dev/binderfs has something to bind. Older kernels have no
# CONFIG_ANDROID_BINDERFS and simply skip this.
if grep -qw binder /proc/filesystems 2>/dev/null; then
    if ! mountpoint -q /dev/binderfs 2>/dev/null; then
        mkdir -p /dev/binderfs
        if mount -t binder binder /dev/binderfs 2>/dev/null; then
            log "mounted binderfs at /dev/binderfs"
        else
            log "WARNING: binder filesystem available but mounting /dev/binderfs failed"
        fi
    fi
    # The container's init symlinks its /dev/binder* into the shared binderfs
    # instance, but host-side hybris (composer, servicemanager clients) opens
    # the plain /dev/hwbinder path. Give the host the same symlinks - without
    # them every hybris HIDL call fails with "failed to get hwcomposer service"
    # while the vendor service is running fine inside the container.
    for n in binder hwbinder vndbinder; do
        [ -e /dev/$n ] || ln -sf /dev/binderfs/$n /dev/$n
    done
else
    log "no binderfs support in this kernel, using static binder nodes"
fi

# --- boot_id-suffixed ashmem node -------------------------------------------
# Android 12 onwards, libcutils does not open /dev/ashmem. It reads
# /proc/sys/kernel/random/boot_id and opens /dev/ashmem<boot_id>, a node the
# container's own init creates inside the container's /dev. Hybris processes
# run on the host, where only the plain /dev/ashmem from our udev rules exists,
# so every ashmem_create_region() there fails:
#
#   E ashmem : Unable to stat ashmem device: No such file or directory
#   E FMQ    : mmap failed: 9
#
# libfmq allocates its ring buffer that way, so the HIDL composer's command
# queue is never created and the compositor sends no display commands at all -
# it starts, composes, reports surfaces and renders nothing, leaving the boot
# splash on screen while the rest of the system runs normally.
#
# A symlink is enough: the check stats the path and compares st_rdev, which
# resolves to the same device. /dev is devtmpfs, so this does not survive a
# reboot and cannot go stale against a new boot_id.
ashmem_boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
if [ -n "$ashmem_boot_id" ] && [ -e /dev/ashmem ]; then
    if ln -sfn /dev/ashmem "/dev/ashmem$ashmem_boot_id" 2>/dev/null; then
        log "created /dev/ashmem$ashmem_boot_id for host-side libcutils"
    else
        log "WARNING: could not create /dev/ashmem$ashmem_boot_id; hybris FMQ will fail"
    fi
else
    log "WARNING: no boot_id or no /dev/ashmem; hybris FMQ will fail"
fi

# --- dynamic partitions -----------------------------------------------------
# From Android 10, system/vendor/product are logical partitions inside 'super',
# described by a custom header rather than LVM. Map them to /dev/mapper/dynpart-*.
# Two layouts to cope with. Devices that launched on Android 10+ have a single
# dedicated "super" partition. Devices that launched earlier and were upgraded
# use *retrofit* dynamic partitions, where the logical partitions are spread
# across the pre-existing physical ones and there is no partition called super
# at all - the Pixel 3a is one of these:
#
#   BOARD_SUPER_PARTITION_METADATA_DEVICE := system
#   BOARD_SUPER_PARTITION_BLOCK_DEVICES   := system vendor
#
# so also try the usual metadata devices. On a pre-dynamic device those hold an
# ordinary filesystem, parse-android-dynparts finds no LP metadata and fails,
# and we simply move on - which makes this self-detecting rather than something
# that has to be configured per device.
if [ -e /dev/mapper/dynpart-vendor ] || [ -e "/dev/mapper/dynpart-vendor$ab_slot_suffix" ]; then
    log "dynamic partitions already mapped"
elif ! command -v parse-android-dynparts >/dev/null 2>&1; then
    log "parse-android-dynparts missing; cannot map dynamic partitions"
else
    # Each A/B slot has its own copy of the metadata, and after an OTA they
    # differ: slot a's copy still places the _b partitions where they were
    # before the update. Read the copy of the slot that booted, as Android's
    # first-stage init does. Without it, a Pixel 7 updated into slot b mapped
    # dynpart-vendor_b onto old extents, no filesystem mounted there, and the
    # container's init aborted without a vendor (5 Dec 2026).
    slot_opt=
    [ -n "$ab_slot_suffix" ] && slot_opt="--slot=$ab_slot_suffix"
    for meta in super "system$ab_slot_suffix" system; do
        metadev=$(find_partition_path "$meta")
        [ -e "$metadev" ] || continue
        # shellcheck disable=SC2086 # slot_opt is one word or nothing
        table=$(parse-android-dynparts $slot_opt "$metadev" 2>/dev/null) || continue
        [ -n "$table" ] || continue
        if dmsetup create --concise "$table"; then
            # The /dev/mapper/dynpart-* nodes are created asynchronously by
            # udev; on mindphone the vendor mount below raced ahead of them
            # and the container failed its first start every boot. mknodes
            # creates them synchronously, settle covers the by-label links.
            dmsetup mknodes
            udevadm settle --timeout=10 2>/dev/null
            log "mapped dynamic partitions from $metadev${ab_slot_suffix:+ (metadata of slot $ab_slot_suffix)}:" \
                "$(echo "$table" | tr ';' '\n' | cut -d, -f1 | sed 's/^dynpart-//' | tr '\n' ' ')"
        else
            log "WARNING: found LP metadata on $metadev but dmsetup failed"
        fi
        break
    done
fi

# --- vendor -----------------------------------------------------------------
# Order matters: whenever a logical vendor has been mapped, it is the right one.
#
# On a retrofit device the physical vendor partition still mounts, because a
# filesystem superblock survives at offset zero from before the conversion. On
# sargo that mount is empty, so the build.prop check below would reject it and
# fall through to the mapper node anyway - but only by luck. A device where
# more of the old filesystem survived would pass the check and silently run the
# previous Android release's vendor against a newer GSI. Ask for the mapper
# node first rather than depend on the validation catching it.
try_mount_validated "$ANDROID_ROOT/vendor" "/build.prop" \
    "/userdata/vendor.img" \
    "/var/lib/lxc/android/vendor.img" \
    "/dev/mapper/dynpart-vendor$ab_slot_suffix" \
    "/dev/mapper/dynpart-vendor" \
    "$(find_partition_path vendor)" \
    || log "no vendor partition found yet"

# Some devices describe vendor only in the devicetree fstab.
sys_vendor="/sys/firmware/devicetree/base/firmware/android/fstab/vendor"
if [ -e "$sys_vendor" ] && ! mountpoint -q "$ANDROID_ROOT/vendor" 2>/dev/null \
   && [ ! -e "$ANDROID_ROOT/vendor/build.prop" ]; then
    label=$(awk -F/ '{print $NF}' "$sys_vendor/dev" 2>/dev/null | tr -d '\0')
    path=$(find_partition_path "$label")
    if [ -e "$path" ]; then
        type=$(tr -d '\0' < "$sys_vendor/type")
        options=$(parse_mount_flags "$(tr -d '\0' < "$sys_vendor/mnt_flags")")
        log "mounting $path as $ANDROID_ROOT/vendor (from devicetree fstab)"
        mount "$path" "$ANDROID_ROOT/vendor" -t "$type" -o "$options"
    fi
fi

# Last resort: the oem partition. Devices that launched without a vendor
# partition and were made Treble by their ROM put the vendor there instead (the
# Sony loire phones under LineageOS 20, suzu: "/dev/block/by-name/oem /vendor"
# in fstab.qcom, with the devicetree fstab node deleted, so neither lookup above
# finds it). It cannot be a per-device setting: the codename that selects an
# adaptation is read from this very vendor's build.prop. It comes after every
# other lookup, so a device with a vendor partition of any kind never gets here,
# and an oem partition holding something else has no /build.prop and is
# unmounted again by the check.
try_mount_validated "$ANDROID_ROOT/vendor" "/build.prop" \
    "$(find_partition_path oem)" \
    || log "no vendor partition found"

# --- vendor_dlkm and odm (Android 10/11+, usually logical) ------------------
# On the host, not under $ANDROID_ROOT, for the same reason as the APEXes:
# $ANDROID_ROOT is the container's rootfs and LXC drops anything mounted there
# before starting. Droidian binds both in from the host with optional entries
# and so do we now. Neither exists on an Android 9 device, and neither exists on
# sargo, so the entries stay optional and this is a no-op where they are absent.
# The _a/_b fallbacks are what Droidian tries too: the device-mapper name comes
# from the super metadata, not the running slot. The MP01 boots slot b and still
# gets dynpart-vendor_dlkm_a, so the suffixed name alone never matched.
try_mount_validated /vendor_dlkm "/etc/build.prop" \
    "/dev/mapper/dynpart-vendor_dlkm$ab_slot_suffix" \
    "/dev/mapper/dynpart-vendor_dlkm" \
    "/dev/mapper/dynpart-vendor_dlkm_a" \
    "/dev/mapper/dynpart-vendor_dlkm_b" \
    >/dev/null 2>&1

try_mount_validated /odm "/etc" \
    "/dev/mapper/dynpart-odm$ab_slot_suffix" \
    "/dev/mapper/dynpart-odm" \
    "/dev/mapper/dynpart-odm_a" \
    "/dev/mapper/dynpart-odm_b" \
    "$(find_partition_path odm)" \
    >/dev/null 2>&1

# --- firmware loader timeout -------------------------------------------------
# The kernel cannot find vendor firmware on its own: it lives in the container's
# /vendor/firmware, which is not on any path the direct loader searches, so
# every request falls through to the ueventd user helper. That works - ueventd
# answers the real ones in 1-4 ms - but a request the vendor genuinely has no
# file for blocks for the full firmware_class timeout, which defaults to 60
# seconds. The modem asks for exactly one of those:
#
#   [23.260] ueventd: firmware: loading 'msadp' ...
#   [83.261] pil-q6v5-mss: Debug policy not present - msadp. Continue.
#
# msadp is an optional debug-policy blob and the kernel says so itself, but the
# modem still takes 60 s longer to boot than it needs to, and everything that
# waits on the modem - the WLAN firmware among them - waits with it.
#
# Ten seconds is still three orders of magnitude more than a real load needs.
if [ -w /sys/class/firmware/timeout ]; then
    echo 10 > /sys/class/firmware/timeout
fi

# --- vndbinder context manager ----------------------------------------------
# A stock Android 11 vendor ships AOSP's vndservicemanager, whose Access
# constructor does CHECK(selinux_status_open(true) >= 0). Halium's init never
# mounts selinuxfs inside the container, so that CHECK fails, the process
# aborts on SIGABRT, and init restarts it forever. Nothing ever becomes the
# context manager for /dev/vndbinder, so every vendor HAL that opens it blocks
# in ProcessState waiting for a context object that never arrives:
#
#     W ProcessState: Not able to get context object on /dev/vndbinder.
#     E ServiceManager: Waiting 1s on context object on /dev/vndbinder.
#
# The display composer is one of those. It never gets far enough to register
# android.hardware.graphics.composer@2.x::IComposer, so the compositor's
# getService() call spins forever, surface-manager times out, and the device
# has no UI at all. This is the whole reason a GSI on a stock Android 11 vendor
# comes up headless.
#
# Halium patches the SELinux checks out of Access.cpp, which vndservicemanager
# is built from, and lists it in PRODUCT_PACKAGES - but the module is
# vendor:true and a system-only GSI build has no vendor image, so the patched
# binary is built and then dropped. android-system-image ships it next to the
# rootfs image and we bind it over the vendor one here.
#
# It has to be exec'd from a /vendor/bin path. libbinder stamps a different
# Parcel header for the vendor and system copies of itself ("VNDR" against
# "SYST"), and which one a process gets is decided by the linker namespace,
# which the linker picks from the executable's path. Pointing the system
# servicemanager at /dev/vndbinder does make it the context manager, but every
# vendor client's ping is then rejected:
#
#     E Parcel: Expecting header 0x53595354 but found 0x564e4452.
#               Mixing copies of libbinder?
#
# so the bind mount, rather than a service override, is the point.
halium_vndservicemanager=/var/lib/lxc/android/vndservicemanager
vendor_vndservicemanager=$ANDROID_ROOT/vendor/bin/vndservicemanager
if [ -x "$halium_vndservicemanager" ] && [ -e "$vendor_vndservicemanager" ]; then
    log "using the Halium vndservicemanager instead of the vendor's"
    mount --bind "$halium_vndservicemanager" "$vendor_vndservicemanager"
fi

# --- a vendor newer than the GSI: its libc++ -----------------------------------
# From Android 15 a vendor carries its own libc++ in /vendor/lib64 instead of
# taking a VNDK copy, and on Android its libraries reach it through the vendor
# linker namespace. libhybris has no namespaces: it loads every soname once, and
# the GSI's own libraries pull in /system/lib64/libc++.so first. When the vendor
# was built with a newer toolchain than the GSI, that copy is too old for it.
# Measured on pioneer (LineageOS 24.0, Android 17 vendor, SDK 37, under the 16.0
# GSI, SDK 36): surface-manager aborted on
#
#   cannot locate symbol "_ZNSt3__113__hash_memoryEPKvm"
#     referenced by "/android/vendor/lib64/libgralloccore.so"
#
# then "Cannot find EGLConfig" / EGL error 0x3001, and no UI. The vendor's own
# libc++.so exports that symbol and the GSI's does not. libc++ keeps one ABI
# (std::__1) and only adds symbols, so the GSI's code runs on the newer copy:
# bind it over the GSI's, here, before the container starts, so host (libhybris)
# and container processes see the same file.
#
# Only when the vendor's SDK is newer than the GSI's: an Android 15 or 16 vendor
# under the 16.0 GSI (athena, sunfish, bramble) worked with the GSI's copy and
# keeps it. LUNEOS_VENDOR_LIBCXX=0 turns this off, =1 forces it.
prop_of() { sed -n "s/^$2=//p" "$1" 2>/dev/null | head -n 1; }
vendor_sdk=$(prop_of "$ANDROID_ROOT/vendor/build.prop" ro.vendor.build.version.sdk)
gsi_sdk=$(prop_of "$ANDROID_ROOT/system/build.prop" ro.build.version.sdk)
[ -n "$gsi_sdk" ] || gsi_sdk=$(prop_of "$ANDROID_ROOT/system/system/build.prop" ro.build.version.sdk)
want_vendor_libcxx=${LUNEOS_VENDOR_LIBCXX:-}
if [ -z "$want_vendor_libcxx" ]; then
    want_vendor_libcxx=0
    case "$vendor_sdk$gsi_sdk" in
        *[!0-9]*|"") ;;
        *) [ "$vendor_sdk" -gt "$gsi_sdk" ] && want_vendor_libcxx=1 ;;
    esac
fi
if [ "$want_vendor_libcxx" = 1 ]; then
    for lib in lib64 lib; do
        v=$ANDROID_ROOT/vendor/$lib/libc++.so
        s=$ANDROID_ROOT/system/$lib/libc++.so
        [ -e "$v" ] && [ -e "$s" ] || continue
        if ! grep -qs " $s " /proc/mounts; then
            mount --bind "$v" "$s" && \
                log "vendor SDK $vendor_sdk > GSI SDK $gsi_sdk: using the vendor's $lib/libc++.so"
        fi
    done
fi

# --- a vendor newer than the GSI: libraries that became LLNDK after it ----------
# A vendor links an LLNDK library from /system and does not ship a copy. When a
# later Android moves a library into LLNDK, a vendor built for that release
# leaves it out of /vendor, but the older GSI's linkerconfig still does not
# export it to the vendor namespace, so every vendor binary that needs it fails
# to link. Measured on pioneer (Android 17 vendor, 16.0 GSI):
#
#   CANNOT LINK EXECUTABLE ".../android.hardware.camera.provider-service_32.lineage":
#     library "libcamera_metadata.so" not found
#
# in a restart loop: no camera provider, so minimediaservice saw no provider and
# the webOS camera service announced "0 droid camera(s)". The vendor's references
# are versioned @LIBCAMERA_METADATA, i.e. it was linked against an LLNDK stub; the
# GSI's /system/lib{,64}/libcamera_metadata.so exports every symbol it uses.
#
# The container's linkerconfig (run at every container start) links a library
# from vendor to system only if it is both in /system/etc/llndk.libraries.txt
# and in the provideLibs of /system/etc/linker.config.pb: tested with
# "linkerconfig --target", either file alone changes nothing. So add it to
# copies of both and bind them over the GSI's. provideLibs is field 3 of the
# LinkerConfig protobuf, a repeated string, so appending one record
# (0x1a, length, name) to the file is a valid edit.
#
# Each candidate is checked: the GSI has it, the vendor and odm do not, the
# GSI's list lacks it, and some vendor file names it. A scan of every pioneer
# vendor ELF's DT_NEEDED found libcamera_metadata.so the only such library.
# Add others with LUNEOS_VENDOR_LLNDK_EXTRA="libfoo.so ..."; LUNEOS_VENDOR_LLNDK=0
# turns this off.
#
# The vendor's APEXes count as users too. A Pixel ships its camera HAL and face
# HAL as vendor APEXes (/vendor/apex/*.apex), and on panther (Android 17,
# cp2a) those are the only files that need libcamera_metadata.so, so with
# vendor/bin and vendor/lib* alone the check found no user and added nothing:
# camera provider and face HAL each failed to link and restarted every 5 s
# (8 Dec 2026). An .apex is a zip with its ext4 payload stored uncompressed, so
# the name shows up in a plain grep of the file. A compressed .capex hides it;
# such a vendor needs LUNEOS_VENDOR_LLNDK_EXTRA.
if [ "${LUNEOS_VENDOR_LLNDK:-1}" = 1 ]; then
    llndk=$ANDROID_ROOT/system/etc/llndk.libraries.txt
    lcpb=$ANDROID_ROOT/system/etc/linker.config.pb
    llndk_add=""
    if [ -f "$llndk" ] && [ -f "$lcpb" ] && ! grep -qs " $llndk " /proc/mounts; then
        for so in libcamera_metadata.so ${LUNEOS_VENDOR_LLNDK_EXTRA:-}; do
            grep -qx "$so" "$llndk" && continue
            [ "${#so}" -lt 128 ] || continue  # one-byte protobuf length below
            [ -e "$ANDROID_ROOT/system/lib64/$so" ] || [ -e "$ANDROID_ROOT/system/lib/$so" ] || continue
            in_vendor=0
            for d in vendor/lib64 vendor/lib odm/lib64 odm/lib; do
                [ -e "$ANDROID_ROOT/$d/$so" ] && in_vendor=1
            done
            [ "$in_vendor" = 0 ] || continue
            grep -qrsF "$so" "$ANDROID_ROOT/vendor/bin/hw" "$ANDROID_ROOT/vendor/lib/hw" \
                "$ANDROID_ROOT/vendor/lib64/hw" "$ANDROID_ROOT/vendor/lib" "$ANDROID_ROOT/vendor/lib64" \
                "$ANDROID_ROOT/vendor/apex" || continue
            llndk_add="$llndk_add $so"
        done
    fi
    if [ -n "$llndk_add" ]; then
        run=/run/luneos-vendor-llndk
        mkdir -p "$run"
        cp "$llndk" "$run/llndk.libraries.txt"
        cp "$lcpb" "$run/linker.config.pb"
        for so in $llndk_add; do
            echo "$so" >> "$run/llndk.libraries.txt"
            grep -qsF "$so" "$lcpb" || \
                printf "\\032\\$(printf '%03o' "${#so}")%s" "$so" >> "$run/linker.config.pb"
        done
        mount --bind "$run/llndk.libraries.txt" "$llndk" && \
            mount --bind "$run/linker.config.pb" "$lcpb" && \
            log "vendor needs LLNDK libraries the GSI does not export, added:$llndk_add"
    fi
fi

# --- QMI over QRTR needs the host's network namespace --------------------------
# QRTR sockets exist only in the kernel's initial network namespace, and LXC 4.0
# clones a new one even with lxc.net.0.type = none unless "net" is in
# lxc.namespace.keep (see the LXC config). A Qualcomm vendor's QMI daemons then
# cannot register at all. Measured on pioneer: rmt_storage logged
# "qmi register failed : 8" and exited, tftp_server asserted, the modem had no
# EFS and took a fatal error every ~42 s, and with it Wi-Fi (WCN3990 runs through
# the modem's icnss) never started. With "net" kept, rmt_storage reached "Done
# with init now waiting for messages!" at once.
#
# Mobile data needs it too, QRTR or not. netmgrd sets up the modem's data
# interfaces (rmnet_ipa0, rmnet_data*), which exist only in the host's namespace.
# In the container's own namespace it sees loopback and nothing else, loops on
# RMNET_IOCTL_EXTENDED -> ENODEV, never reports ready, and qcril fails every
# setupDataCall with "unable to get dsi hndl" (ofono: data call status 4100).
# Measured on sargo (sdm670, CONFIG_IPC_ROUTER, no QRTR): with "net" kept, netmgrd
# creates rmnet_data0.. and mobile data comes up.
#
# MediaTek is the same story with other names. The modem's data interfaces are
# ccmni0.., and the vendor RIL (mtkfusionrild, its NetAgentService) configures
# them itself. In the container's own namespace every SIOCGIFFLAGS on ccmni0
# fails with ENODEV, the RIL logs "updatePdnInformation failed" and every
# setupDataCall fails (ofono: "Unexpected data call status 65535"). Seen on the
# mindphone (MT6739, Android 11 vendor); brax3 and the Titan ship the same RIL.
#
# Samsung's RIL (libsec-ril.so) does without netmgrd and configures rmnet0..
# itself. In the container's own namespace it finds none of them ("Failed to get
# interface index for rmnet0") and fails every setupDataCall with "Connection
# unavailable". Seen on the Galaxy A3 (2015) (MSM8916, no QRTR, no netmgrd);
# with "net" kept it brought up an LTE data call (29 Nov 2026).
#
# Google Tensor (Samsung LSI modem) ships neither: no libsec-ril.so, but
# rild_exynos and cbd. rild_exynos looks up rmnet0.. in
# RilApplication::InitInstance; in the container's own namespace there is none,
# it logs "RIL RESET by RilApplication Init Fail" every two seconds and never
# registers a radio slot, so ofono has no modem. The Goodix fingerprint HAL
# fails the same way on its netlink socket (protocol 25 exists only in the
# host's namespace), and the boot took 77 s instead of 30 s. Found on bluejay
# (Pixel 6a, Android 16 vendor) by the bluejay port (achunt2143): with "net"
# kept, ofono shows /ril_0. The Android 12 vendor ships the same two binaries
# and no libsec-ril.so either.
#
# The config is built once for the generic rootfs, so decide here, per device:
# a kernel that offers QRTR plus a vendor that ships rmt_storage (QMI over QRTR),
# a vendor that ships netmgrd, a MediaTek modem (a mtk*rild in the vendor, or
# ccmni interfaces on the host) or a Samsung RIL (libsec-ril.so, or Tensor's
# rild_exynos / cbd) get the host's network namespace.
# LUNEOS_LXC_KEEP_NET=0/1 overrides.
lxc_config=/var/lib/lxc/android/config
keep_net=${LUNEOS_LXC_KEEP_NET:-}
keep_net_why="LUNEOS_LXC_KEEP_NET=1"
if [ -z "$keep_net" ]; then
    keep_net=0
    if grep -qs '^QIPCRTR' /proc/net/protocols && [ -e "$ANDROID_ROOT/vendor/bin/rmt_storage" ]; then
        keep_net=1
        keep_net_why="QRTR + rmt_storage"
    elif [ -e "$ANDROID_ROOT/vendor/bin/netmgrd" ]; then
        keep_net=1
        keep_net_why="netmgrd"
    elif [ -e "$ANDROID_ROOT/vendor/lib/libsec-ril.so" ] || [ -e "$ANDROID_ROOT/vendor/lib64/libsec-ril.so" ]; then
        keep_net=1
        keep_net_why="Samsung RIL (libsec-ril.so)"
    elif [ -e "$ANDROID_ROOT/vendor/bin/hw/rild_exynos" ] || [ -e "$ANDROID_ROOT/vendor/bin/cbd" ]; then
        keep_net=1
        keep_net_why="Samsung LSI modem (rild_exynos / cbd)"
    else
        for f in "$ANDROID_ROOT"/vendor/bin/hw/mtk*rild "$ANDROID_ROOT"/vendor/bin/mtk*rild \
                 /sys/class/net/ccmni0; do
            if [ -e "$f" ]; then
                keep_net=1
                keep_net_why="MediaTek modem (${f##*/})"
                break
            fi
        done
    fi
fi
# The rootfs is read-only now, and with it the config: edit a copy in /run and
# bind it over the original, as for the LLNDK lists above. A config made
# writable again still takes the edit in place.
set_lxc_keep() {
    if [ -w "$lxc_config" ]; then
        sed -i "s/^lxc\.namespace\.keep *=.*/lxc.namespace.keep = $1/" "$lxc_config"
        return
    fi
    mkdir -p /run/luneos-lxc-android &&
        cp "$lxc_config" /run/luneos-lxc-android/config &&
        sed -i "s/^lxc\.namespace\.keep *=.*/lxc.namespace.keep = $1/" /run/luneos-lxc-android/config &&
        mount --bind /run/luneos-lxc-android/config "$lxc_config"
}
if [ -r "$lxc_config" ]; then
    keep_line=$(sed -n 's/^lxc\.namespace\.keep *= *//p' "$lxc_config" | head -n 1)
    case " $keep_line " in
        *" net "*) has_net=1 ;;
        *) has_net=0 ;;
    esac
    if [ "$keep_net" = 1 ] && [ "$has_net" = 0 ]; then
        if set_lxc_keep "$keep_line net"; then
            log "$keep_net_why: the container keeps the host network namespace"
        else
            log "WARNING: $keep_net_why, but $lxc_config could not be changed: the container gets its own network namespace"
        fi
    elif [ "$keep_net" = 0 ] && [ "$has_net" = 1 ] && [ -n "${LUNEOS_LXC_KEEP_NET:-}" ]; then
        if set_lxc_keep "$(echo " $keep_line " | sed 's/ net / /; s/^ *//; s/ *$//')"; then
            log "LUNEOS_LXC_KEEP_NET=0: the container gets its own network namespace"
        else
            log "WARNING: LUNEOS_LXC_KEEP_NET=0, but $lxc_config could not be changed"
        fi
    fi
else
    log "WARNING: no $lxc_config to set the container's network namespace in"
fi

# --- persist ----------------------------------------------------------------
# NB: /mnt is rbind-mounted into the container straight from the host
# (lxc.mount.entry = /mnt mnt bind rbind), so persist goes to the host path, not
# under $ANDROID_ROOT. $ANDROID_ROOT is a read-only loop mount of the GSI anyway,
# so we could not create the mount point there.
sys_persist="/sys/firmware/devicetree/base/firmware/android/fstab/persist"
if [ -e "$sys_persist" ] && ! mountpoint -q /mnt/vendor/persist 2>/dev/null; then
    label=$(awk -F/ '{print $NF}' "$sys_persist/dev" 2>/dev/null | tr -d '\0')
    path=$(find_partition_path "$label")
    if [ -e "$path" ]; then
        type=$(tr -d '\0' < "$sys_persist/type")
        options=$(parse_mount_flags "$(tr -d '\0' < "$sys_persist/mnt_flags")")
        mkdir -p /mnt/vendor/persist
        log "mounting $path as /mnt/vendor/persist"
        mount "$path" /mnt/vendor/persist -t "$type" -o "$options"
    fi
fi

# --- our own build of the vendor's kernel modules ---------------------------
# Bind our modules over /android/vendor/lib/modules so the container's own
# init.insmod.sh loads them, in the vendor's own order, with the vendor's own
# dependency and softdep data.
#
# Why ours and not the vendor's: the vendor's prebuilt .ko files are built
# against a kernel without the LuneOS config delta, and that delta moves the
# genksyms CRC of most exported symbols - measured on sunfish, 8158 of 12823 - so
# every module fails with "disagrees about version of symbol module_layout".
# Bisected per option, only two do it: FANOTIFY (adds a member to struct
# user_struct, which struct cred points at) and CGROUP_DEVICE (bumps
# CGROUP_SUBSYS_COUNT, which dimensions arrays in struct css_set). The namespace
# options move nothing, contrary to what an earlier version of this comment said.
#
# Removing them is not the fix, for two reasons: the poison sets overlap, so drift
# is a max and not a sum - dropping one while another stays changes nothing - and
# even a fully CRC-clean build still fails 5 of sunfish's 41 vendor modules,
# wlan.ko included. Since we build the kernel from the vendor's own tree and
# config we can build their modules too, and then they match by construction
# instead of by luck - no CONFIG_MODULE_FORCE_LOAD, no CRC archaeology.
#
# The index files come from the vendor and are reused deliberately: modules.dep
# and modules.softdep reference modules by name, not by build, so they stay
# valid for our binaries, and modules.load preserves the load order the vendor
# spent effort on. Any module we do not build keeps the vendor's copy, which
# simply fails to load as it would have anyway.
overlay_kernel_modules() {
    kver=$(uname -r)
    src="/lib/modules/$kver"
    vdir="$ANDROID_ROOT/vendor/lib/modules"

    [ -d "$src" ] || return 0
    [ -d "$vdir" ] || { log "no $vdir to overlay, leaving our modules unused"; return 0; }
    mountpoint -q "$vdir" 2>/dev/null && return 0

    stage=/run/luneos-vendor-modules
    rm -rf "$stage"; mkdir -p "$stage" || return 0

    # the vendor's own files first: .ko plus modules.{load,dep,softdep,alias}
    cp -a "$vdir/." "$stage/" 2>/dev/null

    # then ours on top, flattened - the vendor's layout is flat and its
    # modules.dep names them that way
    n=0
    for ko in $(find "$src" -name '*.ko' 2>/dev/null); do
        cp -f "$ko" "$stage/$(basename "$ko")" 2>/dev/null && n=$((n+1))
    done
    [ "$n" -gt 0 ] || { log "no modules found under $src, skipping overlay"; return 0; }

    if mount --bind "$stage" "$vdir" 2>/dev/null; then
        log "overlaid $n of our own kernel modules on $vdir"
    else
        log "WARNING: could not bind $stage over $vdir"
    fi
}
overlay_kernel_modules

# --- everything else the vendor's own fstab asks for ------------------------
# The vendor is the source of truth for firmware_mnt, dsp, metadata and friends;
# this is the whole reason a device-agnostic GSI can work at all.
# Prefer the SoC's real fstab (fstab.<ro.hardware>) over decorative ones like
# fstab.enableswap that sort earlier under a plain glob. Getting this wrong on
# mt6739 skipped the modem's nvcfg/protect1/protect2 mounts, and the modem came
# up "exception" with no RIL.
# Read EVERY fstab the vendor ships, not one of them. A vendor splits these
# by purpose rather than shipping a single file: the SoC fstab (fstab.<hw>)
# carries firmware_mnt, dsp and the modem's config partitions, while persist
# gets a file of its own and OTA gets fstab.postinstall. Picking one silently
# drops the others.
#
# This used to prefer fstab.$(getprop ro.hardware) and fall back to the first
# glob match that was not .enableswap. Both halves failed on sunfish:
# getprop answers nothing here - this runs as ExecStartPre, before the
# container and therefore before the property service exists - and the glob
# sorts fstab.persist ahead of fstab.postinstall and fstab.sunfish. So persist
# was mounted, firmware_mnt never was, and with no /vendor/firmware_mnt the
# modem, CDSP and Venus images could not be found at all:
#
#   ueventd: firmware: attempted /vendor/firmware_mnt/image/modem.mdt,
#            open failed: No such file or directory
#   subsys-pil-tz aae0000.qcom,venus: venus: Initializing image failed(rc:-5)
#   adsprpcd: fastRPC device driver is disabled, retrying...   (x1518)
#
# Same class as the mt6739 case in the comment above, which is why that one
# was not enough: the rule is not "pick the right fstab", it is "do not pick".
#
# postinstall is skipped because it exists to mount system_other during an A/B
# OTA, which is not our business; enableswap is skipped as before. The
# per-entry skip list below still filters out anything the host or the
# container's own init owns.
fstabs=
for f in "$ANDROID_ROOT"/vendor/etc/fstab*; do
    [ -e "$f" ] || continue
    case "$f" in
        *.enableswap|*.postinstall) continue ;;
    esac
    fstabs="$fstabs $f"
done
if [ -z "$fstabs" ]; then
    log "no vendor fstab found, skipping extra mounts"
    exit 0
fi
log "reading$fstabs for additional mount points"

# One inner loop per file rather than one over the concatenation: '#endhalium'
# below means "stop reading THIS fstab", and over a concatenation it would stop
# reading the remaining ones too - which is the bug this function just grew out
# of, in a different shape.
#
# shellcheck disable=SC2086 - deliberate word splitting over the file list
for fstab in $fstabs; do
# shellcheck disable=SC2002
cat "$fstab" | while read -r src dst fstype flags _rest; do
    case "$src" in
        '#endhalium'*) break ;;
        '#'*|'') continue ;;
    esac
    [ -n "$src" ] && [ -n "$dst" ] && [ -n "$fstype" ] && [ -n "$flags" ] || continue

    # Handled above, or owned by the host / the container's own init.
    case "$dst" in
        /system|/data|/|auto|/vendor|none|/misc|/system_ext|/product|/odm) continue ;;
    esac
    case "$fstype" in
        emmc|swap|mtd) continue ;;
    esac

    label=${src##*/}
    [ -n "$label" ] || continue
    path=$(find_partition_path "$label")
    [ -e "$path" ] || continue

    # Same split as above: /mnt comes from the host, everything else is bind
    # mounted into the container by pre-start.sh, which strips the /android prefix.
    case "$dst" in
        /mnt/*) target="$dst" ;;
        *)      target="$ANDROID_ROOT$dst" ;;
    esac
    # A pre-Treble MediaTek vendor mounts its factory data at the root of the
    # filesystem, where the read-only GSI has no directory for it. /mnt/vendor is
    # where later ones keep it, and the container shares that with the host.
    if [ ! -d "$target" ]; then
        case "$dst" in
            /nvdata|/nvcfg|/protect_f|/protect_s) target="/mnt/vendor$dst" ;;
        esac
    fi
    mountpoint -q "$target" 2>/dev/null && continue
    if [ ! -d "$target" ] && ! mkdir -p "$target" 2>/dev/null; then
        log "skipping $dst: cannot create $target (read-only GSI and no such directory)"
        continue
    fi
    log "mounting $path as $target"
    mount "$path" "$target" -t "$fstype" -o "$(parse_mount_flags "$flags")" 2>/dev/null \
        || log "WARNING: failed to mount $path at $target"
done
done

# The audio HAL, libnvram and the kernel's Wi-Fi driver all read the factory
# calibration through /data/nvram, which the vendor's init links to /nvdata. Where
# that does not exist, point the link at the real place. Init leaves a link that is
# already there alone. Without it the audio HAL does not open and Wi-Fi has no
# address of its own.
if mountpoint -q /mnt/vendor/nvdata 2>/dev/null && [ -d "$ANDROID_ROOT/data" ] &&
        [ ! -e "$ANDROID_ROOT/nvdata" ] &&
        { [ -L "$ANDROID_ROOT/data/nvram" ] || [ ! -e "$ANDROID_ROOT/data/nvram" ]; } &&
        [ "$(readlink "$ANDROID_ROOT/data/nvram" 2>/dev/null)" != /mnt/vendor/nvdata ]; then
    ln -sfn /mnt/vendor/nvdata "$ANDROID_ROOT/data/nvram" &&
        log "linked /data/nvram to /mnt/vendor/nvdata"
fi

# Mount the APEX modules recorded by the last mount-apexes.py run, if that run
# was for the same request and every module file is still the same size and
# age. Fails without mounting anything when the cache does not apply, and
# leaves whatever it did mount when a mount fails: mount-apexes.py skips
# modules that are already mounted.
APEX_CACHE=/var/lib/android-system/host-apexes
apex_mount_cached() {
    [ -r "$APEX_CACHE" ] || return 1
    [ "$(sed -n 1p "$APEX_CACHE")" = "# args: $*" ] || return 1
    sed 1d "$APEX_CACHE" | while read -r _name _path _size _mtime _off _fs; do
        [ "$(stat -c '%s %Y' "$_path" 2>/dev/null)" = "$_size $_mtime" ] || exit 1
    done || return 1
    mkdir -p /apex
    grep -q ' /apex ' /proc/mounts || mount -t tmpfs android_apex /apex || return 1
    sed 1d "$APEX_CACHE" | while read -r _name _path _size _mtime _off _fs; do
        grep -q " /apex/$_name " /proc/mounts && continue
        mkdir -p "/apex/$_name"
        if [ "$_off" = bind ]; then
            mount -o bind,ro "$_path" "/apex/$_name" || exit 1
        elif [ "$_fs" = - ]; then
            mount -o "loop,offset=$_off,ro" "$_path" "/apex/$_name" || exit 1
        else
            mount -t "$_fs" -o "loop,offset=$_off,ro" "$_path" "/apex/$_name" || exit 1
        fi
    done
}

# --- APEX (Android 10+) -----------------------------------------------------
# The GSI's linker needs /apex/com.android.runtime for bionic, and linkerconfig
# aborts if the VNDK apex is missing or mounted under the wrong name, so these
# have to be in place before the container's init runs.
#
# Only a minimal set is mounted, following UBports: runtime, art, i18n and the
# VNDK. Mounting everything is unnecessary and pulls in modules that expect a
# running apexd.
#
# They go on the host's own /apex, which the container config binds back in
# with rbind. Mounting them under $ANDROID_ROOT instead does not survive: that
# is the rootfs LXC sets up, and it drops them again a second later.
#
# Android 9 has no APEX at all, so key off the image actually carrying them
# rather than off a directory that now always exists on the host.
if [ -d "$ANDROID_ROOT/system/apex" ] && command -v mount-apexes.py >/dev/null 2>&1; then
    log "mounting APEX modules"
    # A device may list more modules, one pattern per line, in /etc/android-host-apexes: the
    # media ones, say, when a host library (libdroidmedia) links the codec libraries in them.
    # They have to be mounted here, before the container's apexd attaches its own loop device
    # to the same file, or the host can no longer loop-mount it.
    EXTRA_APEXES=""
    [ -r /etc/android-host-apexes ] && EXTRA_APEXES=$(grep -v '^#' /etc/android-host-apexes)
    # Only the VNDK the vendor was built against: linkerconfig uses the one named by the vendor's
    # ro.vndk.version and nothing reads the others. The GSI carries one per release from v27 up,
    # and mounting all eight was most of the ten seconds this step took on the TouchPad. Fall
    # back to all of them when the vendor does not say or the GSI has no matching one.
    VNDK_APEX="com.android.vndk.*"
    _vndk=$(sed -n 's/^ro\.vndk\.version=//p' "$ANDROID_ROOT/vendor/build.prop" 2>/dev/null | head -n 1)
    if [ -n "$_vndk" ]; then
        for _d in "$ANDROID_ROOT/system_ext/apex" "$ANDROID_ROOT/system/system_ext/apex" "$ANDROID_ROOT/system/apex"; do
            if [ -e "$_d/com.android.vndk.v$_vndk.apex" ] || [ -d "$_d/com.android.vndk.v$_vndk" ]; then
                VNDK_APEX="com.android.vndk.v$_vndk"
                break
            fi
        done
    fi
    log "VNDK APEX: $VNDK_APEX"
    # shellcheck disable=SC2086
    set -- "com.android.runtime" "com.android.art" "com.android.i18n" "$VNDK_APEX" $EXTRA_APEXES
    # mount-apexes.py has to open the archives to find each module's name and where its
    # filesystem starts, and Python alone - interpreter and imports - took over six seconds of
    # the seven this step took during boot on the TouchPad, with everything else starting at
    # once. The answer only changes with the GSI, so it caches it, and a boot whose request
    # and files match the cache mounts straight from it.
    if apex_mount_cached "$@"; then
        log "mounted APEX modules from $APEX_CACHE"
    else
        MOUNT_APEXES_CACHE="$APEX_CACHE" mount-apexes.py "$@" \
            || log "WARNING: APEX mounting reported errors"
    fi
fi

# --- vendor_dlkm kernel modules ---------------------------------------------
# A vendor ships its kernel modules in two sets, and only one of them is the
# initramfs's job:
#
#   vendor_boot ramdisk   loaded by the initramfs, early, to reach storage
#   vendor_dlkm           loaded by Android's init, later, from this partition
#
# Halium curtails the container's init long before it reaches the second, so on
# a stock Halium boot the vendor_dlkm set is simply never loaded. On the MP01
# that is 164 modules - more than the 159 the initramfs loads - and the
# consequences do not look like "missing modules" at all:
#
#   - nvmem-mt635x-efuse.ko is here, and mt635x-auxadc (which IS in the early
#     set) needs it. Without it the auxadc probe returns -517 forever, the fuel
#     gauge never comes up, and healthd reports "battery l=-1". lk then paints a
#     battery with a question mark, decides the device is in charger mode, and
#     reboots in a loop. Days can be lost reading that as a flat battery.
#   - the touchscreen drivers (gt9886, gt9896s, focaltech_touch) are here too,
#     so the panel has no touch at all and luneos-device-config leaves
#     evdevtouch pointed at its PLACEHOLDER.
#
# So load them here, once vendor_dlkm is mounted and before the container's init
# starts. modules.load is a LIST, not a dependency order - the same trap as in
# the initramfs - so make repeated passes and let each one resolve what the
# previous pass made loadable, rather than trusting the file's order.
load_vendor_dlkm_modules() {
    # The partition turns up under more than one root depending on which of the
    # mounts above claimed it first - try_mount_validated puts it at
    # /vendor_dlkm, while the devicetree-fstab path mounts it under
    # $ANDROID_ROOT. Guarding on one of them silently skips the whole function,
    # which is exactly what happened the first time this was written.
    _d=""
    for _cand in /vendor_dlkm/lib/modules \
                 "$ANDROID_ROOT"/vendor_dlkm/lib/modules \
                 /android/vendor_dlkm/lib/modules; do
        if [ -f "$_cand/modules.load" ]; then _d="$_cand"; break; fi
    done
    [ -n "$_d" ] || { log "vendor_dlkm: no modules.load found, skipping"; return 0; }
    log "vendor_dlkm: loading modules from $_d"

    # Which of them to load.
    #
    # Loading the whole set is what Android does, but Android also has its full
    # init, ueventd and HALs around them. Here it means pulling in camera
    # actuators, flashlight drivers and GPIO expanders that nothing on a LuneOS
    # boot will ever use, on a device that is already fragile - and a single bad
    # probe costs a whole debug cycle to identify. So default to the modules
    # that are actually load-bearing and let the rest stay unloaded:
    #
    #   nvmem-mt635x-efuse   the fuel gauge's efuse provider. Without it
    #                        mt635x-auxadc returns -517 forever and healthd
    #                        reports "battery l=-1", which makes lk paint a
    #                        battery with a question mark and reboot in a loop.
    #   gt9886 / gt9896s /   the touchscreen. Which one probes depends on the
    #   focaltech_touch      panel; loading all three is harmless, the wrong
    #                        ones simply do not match.
    #
    # Default is the narrow list, and that is a measured decision, not caution.
    #
    # Loading the whole set is what Android does, but Android has its full init,
    # ueventd and HAL set around these drivers. Loading all 164 on a LuneOS boot
    # was tried on the MP01 (15 Sep 2026) and turned a device that reset every
    # ~104s into a hard bootloop: pairs of 2-3 second boots about 25s apart,
    # with the journal ending mid-load every time. The set includes camera
    # actuators, flashlight and GPIO-expander drivers that nothing here will
    # ever open, and one bad probe is enough.
    #
    # So load what is actually load-bearing:
    #
    #   nvmem-mt635x-efuse   the fuel gauge's efuse provider. Without it
    #                        mt635x-auxadc returns -517 forever and healthd
    #                        reports "battery l=-1", which makes lk paint a
    #                        battery with a question mark, boot into charger
    #                        mode, and reset in a loop. Confirmed to probe
    #                        cleanly ("mt635x_efuse_probe done") once loaded.
    #   gt9886 / gt9896s /   the touchscreen. Which one probes depends on the
    #   focaltech_touch      panel; loading all three is harmless, the wrong
    #                        ones simply do not match.
    #
    # VENDOR_DLKM_MODULES=all restores the full set - worth trying when a new
    # subsystem turns out to be missing, but expect to bisect it.
    #   mali_kbase_mt6789    the GPU. Without it the Mali userspace fails with
    #                        "Failed creating base context during opening of
    #                        kernel driver / Kernel module may not have been
    #                        loaded", and the compositor segfaults on every
    #                        start. It pulls in 14 dependencies (ged, gpueb,
    #                        gpufreq, qos, mbox...), which is why the dependency
    #                        resolution below exists rather than a hand list.
    #   fhctl + mcupm         gpufreq's DT node lists "fhctl-supply", and
#                         MediaTek uses supply phandles as probe-ordering
#                         dependencies, not just power. Without fhctl the
#                         gpufreq device never binds, so ged and mali defer
#                         behind it and there is no /dev/mali0 at all. fhctl in
#                         turn needs get_mcupm_ipidev from mcupm. Neither is
#                         pulled in by mali_kbase's own modules.dep entry, which
#                         is why the GPU stayed dead with every Mali module
#                         loaded. modules.dep does list fhctl's own deps
#                         (mcupm, gpueb, tinysys_ipi, rpmsg_mbox, mbox, ssc), so
#                         naming fhctl here is enough - the resolver below pulls
#                         the rest.
#   scp / sensorhub /    the sensors. MediaTek runs them on the SCP, so the
#   hf_manager           co-processor has to come up before the hub does.
#   snd-soc-* / audio_ipi / the audio card. mt6789-mt6366 is the machine driver
#   mtk-sp-spk-amp /     and the one that finally registers the card;
#   mt6358-accdet /      mtk-sp-spk-amp is not optional despite sounding like a
#   mtk-scp-audio /      speaker-amp detail, because mt6789-mt6366 imports
#   mt6789-mt6366        mtk_spk_get_type and friends from it and will not load
#                        without it.
#
# NOT here at all, deliberately: connfem, wmt_drv, wmt_chrdev_wifi,
# wlan_drv_gen4m_6789, bt_drv_connac1x, gps_drv_stp - the whole MediaTek connsys
# family (Wi-Fi/Bluetooth/GPS). They were here for one day (16 Sep 2026) and came
# back out once the reason they seemed necessary turned out to be something else
# entirely - see mp01-notes.md. In short: loading wlan_drv_gen4m_6789 and
# bt_drv_connac1x together, in whatever order this function's own dependency
# resolution happens to produce, corrupts the DMASHDL hardware queues the two
# share and crash-loops the whole combo chip ("RST_FW_DL_FAIL" every ~6s,
# forever) - which is also why /dev/stpbt kept returning I/O errors: the chip
# never stayed up long enough for BT to attach. The vendor's own init.*.rc files
# load these in a specific two-stage order (wmt_drv + connfem on boot, then
# wlan/bt/gps together once vendor.connsys.driver.ready=yes) precisely to avoid
# this, and mount-android.sh's dependency-closure loader has no way to know
# that ordering matters here - it is a hazard specific to this one module family,
# not a property of module loading in general.
#
# mtk-connectivity (a sibling recipe, RDEPENDS'd by this package) owns them
# instead: it derives the same rc order the vendor uses straight out of the
# vendor's own init.*.rc files, which sidesteps the DMASHDL conflict, and it
# also seeds Bluetooth's board address from the MediaTek nvram blob
# (bluebinder cannot read the property paths MTK ships instead) - see that
# recipe for both.
#
# Also NOT here: ccci_md_all (the modem interface). It loads and creates the
# ccci character devices and the ccmni interfaces, but on the MP01 a boot with
# it in this list wedges PID 1 - systemd sits in uninterruptible sleep (state
# D), the journal stops around 81s while the device stays up, and the bus goes
# away ("Failed to retrieve unit state: Transport endpoint is not connected").
# The last thing logged before the stall is ccci closing ttyC2 on a POSIX
# timer. Cellular needs the modem started properly rather than the module
# merely inserted, so it wants its own investigation, not a line here.
    # The default is now to load nothing here and leave it to the vendor, as
    # Halium/UBports and Droidian do: the container's init runs the vendor's own
    # loader (insmod_sh + init.insmod.<hw>.cfg on MediaTek GKI, which modprobes
    # every entry of /vendor/lib/modules/modules.load), in the vendor's order.
    # The hand list below only existed because the container could not see
    # vendor_dlkm (see the bind above), and every module missing from it was a
    # dead subsystem - audio lacked mtk-btcvsd, camera lacked its whole stack.
    #
    # VENDOR_DLKM_MODULES=all or an explicit list still loads from the host,
    # for bring-up or a vendor without such a loader.
    VENDOR_DLKM_MODULES="${VENDOR_DLKM_MODULES:-none}"

    # Our own builds of vendor_dlkm modules, which must win over the vendor's.
    #
    # A machine's kernel recipe ships them here, under the vendor's file name,
    # when a vendor module needs a fix - the Q25's Mali driver, which cannot
    # create a GPU context from inside a pid namespace. They are loaded here,
    # with their vendor dependencies, before the container starts: the vendor's
    # init then finds them already loaded, and its "modprobe -a" skips a loaded
    # module rather than replacing it. Swapping the file in place is not an
    # option - the partition is read-only, and the container binds vendor_dlkm
    # without its submounts.
    #
    # One that does not load stays unloaded here, and the vendor's init loads
    # its own copy later exactly as before: a bad override costs the fix, not
    # the driver.
    VENDOR_DLKM_OVERRIDE_DIR="${VENDOR_DLKM_OVERRIDE_DIR:-/usr/lib/modules/vendor_dlkm-override}"
    _overrides=""
    for _o in "$VENDOR_DLKM_OVERRIDE_DIR"/*.ko; do
        [ -f "$_o" ] || continue
        _o=${_o##*/}
        if [ -f "$_d/$_o" ]; then
            _overrides="$_overrides $_o"
        else
            log "vendor_dlkm: override $_o is not a vendor module, ignored"
        fi
    done
    [ -n "$_overrides" ] && log "vendor_dlkm: our own build of$_overrides"

    if [ "$VENDOR_DLKM_MODULES" = "none" ]; then
        if [ -z "$_overrides" ]; then
            log "vendor_dlkm: leaving module loading to the vendor's init"
            return 0
        fi
        log "vendor_dlkm: leaving the rest to the vendor's init"
        VENDOR_DLKM_MODULES="$_overrides"
    elif [ "$VENDOR_DLKM_MODULES" != "all" ]; then
        VENDOR_DLKM_MODULES="$VENDOR_DLKM_MODULES$_overrides"
    fi

    if [ "$VENDOR_DLKM_MODULES" = "all" ]; then
        _todo=$(sed 's/#.*//; s/[[:space:]]//g; /^$/d' "$_d/modules.load")
    else
        # Expand each requested module to itself plus everything modules.dep
        # says it needs, transitively. insmod - unlike modprobe - will not do
        # this for us, and modprobe cannot be used here: it wants the modules
        # under <dir>/lib/modules/$(uname -r)/, which would mean creating a
        # symlink inside a read-only mount.
        _todo=""
        _pending="$VENDOR_DLKM_MODULES"
        while [ -n "$_pending" ]; do
            _cur=$(echo "$_pending" | awk '{print $1}')
            _pending=$(echo "$_pending" | cut -s -d' ' -f2-)
            case " $_todo " in *" $_cur "*) continue ;; esac
            _todo="$_todo $_cur"
            for _dep in $(sed -n "s|^[^ ]*/$_cur: *||p" "$_d/modules.dep" 2>/dev/null |
                          head -n 1 | tr ' ' '\n' | sed 's|.*/||; /^$/d'); do
                case " $_todo $_pending " in
                    *" $_dep "*) ;;
                    *) _pending="$_pending $_dep" ;;
                esac
            done
        done
        log "vendor_dlkm: $(echo $VENDOR_DLKM_MODULES | wc -w) requested, $(echo $_todo | wc -w) with dependencies"
    fi
    _pass=0
    # The bound is just a backstop: the loop already stops the moment a pass
    # loads nothing new, so it costs nothing to make it generous. It was 6, and
    # that was too few - loading the Mali stack was still resolving two modules
    # per pass when it ran out ("pass 6 loaded 2, 1 left"), leaving mali_kbase
    # unloaded and the GPU dead for want of one more iteration.
    while [ -n "$_todo" ] && [ "$_pass" -lt 24 ]; do
        _failed=""
        _loaded=0
        for _m in $_todo; do
            [ -f "$_d/$_m" ] || continue
            _ko="$_d/$_m"
            case " $_overrides " in
                *" $_m "*) _ko="$VENDOR_DLKM_OVERRIDE_DIR/$_m" ;;
            esac
            if insmod "$_ko" 2>/dev/null; then
                _loaded=$((_loaded + 1))
            else
                # Already loaded counts as success; anything else waits for a
                # later pass, when its dependency may have appeared.
                if grep -q "^${_m%.ko}[[:space:]]" /proc/modules 2>/dev/null ||
                   grep -q "^$(echo "${_m%.ko}" | tr '-' '_')[[:space:]]" /proc/modules 2>/dev/null; then
                    _loaded=$((_loaded + 1))
                else
                    _failed="$_failed $_m"
                fi
            fi
        done
        _pass=$((_pass + 1))
        log "vendor_dlkm: pass $_pass loaded $_loaded, $(echo $_failed | wc -w) left"
        # No progress means the rest cannot load however many passes we make.
        [ "$_loaded" -eq 0 ] && break
        _todo="$_failed"
    done
    [ -n "$_todo" ] && log "vendor_dlkm: not loaded:$_todo"

    # Give the modules we actually asked for a second probe.
    #
    # A module can load fine and still not bind to its device. On the MP01,
    # mali_kbase loads on the last pass - by definition after everything it
    # depends on - and its probe returns -517 (EPROBE_DEFER) because the
    # dependency was not there yet when the device was first matched:
    #
    #   probe of 13000000.mali returned -517 after 3 usecs
    #
    # The kernel retries deferred probes whenever a new driver registers, but
    # this was the last insmod, so nothing ever triggered the retry. The driver
    # is resident, the dependencies are resident, and /dev/mali0 still never
    # appears - which the compositor reports as "Failed creating base context
    # during opening of kernel driver".
    #
    # Re-inserting the requested modules once, now that the whole set is up,
    # gives each a clean match. Only the explicitly requested ones: the
    # dependency closure is what they need in place, not what needs re-probing.
    # No re-probe pass here, deliberately.
    #
    # An earlier version re-inserted each requested module once the whole set
    # was resident, to shake loose a mali probe that had deferred. That deferral
    # turned out to be caused by fhctl/mcupm missing, and once those load the
    # mali device binds on its first try. Re-inserting it after that is actively
    # harmful: the rmmod tears down a working mali0 and the fresh insmod comes
    # back as "Probed as mali1" with no device node at all.
    #
    # If something here ever defers again, find what it is waiting for
    # (/sys/kernel/debug/devices_deferred) rather than re-probing blindly.
    return 0
}

# The container gets /vendor_dlkm and /odm by binding these host paths
# (lxc-config). If the partition only landed under $ANDROID_ROOT - via the
# vendor fstab - the host path is an empty directory in our rootfs, and that
# empty bind covers the real mount inside the container. /vendor/lib/modules is
# a symlink into /vendor_dlkm, so the vendor's own module loader (insmod_sh on
# MediaTek GKI) then finds no modules.load and loads nothing.
for _p in vendor_dlkm odm; do
    if ! mountpoint -q "/$_p" && mountpoint -q "$ANDROID_ROOT/$_p"; then
        mkdir -p "/$_p"
        mount --bind "$ANDROID_ROOT/$_p" "/$_p" && log "bound $ANDROID_ROOT/$_p to /$_p for the container"
    fi
done

# No odm partition, but an odm folded into the vendor image: a ROM for a device
# without an odm image gets the build system's default TARGET_COPY_OUT_ODM,
# vendor/odm (the Sony loire phones under LineageOS 20, suzu, ship their camera
# sensor libraries there), and stock Android's /odm is a symlink to it. The
# GSI's /odm is a plain directory, so without this the container's /odm has no
# lib and the camera stack, which dlopens /odm/lib/libmmcamera_<sensor>.so,
# finds no sensors ("dlopen of libmmcamera_imx300.so failed"; 0 cameras).
# Bound to the host /odm, which lxc-config passes on like a real partition.
if ! mountpoint -q /odm && [ -d "$ANDROID_ROOT/vendor/odm" ] \
   && [ -n "$(ls -A "$ANDROID_ROOT/vendor/odm" 2>/dev/null)" ]; then
    mkdir -p /odm
    mount --bind "$ANDROID_ROOT/vendor/odm" /odm \
        && log "bound $ANDROID_ROOT/vendor/odm to /odm for the container"
fi

# --- known binary fixes to vendor_dlkm modules ------------------------------
# Each tied to one exact vendor build by sha256: a patched copy is made in
# /run, used only if it comes out as the expected sha256, and bound over the
# vendor's file. The container sees the bind because lxc-config shares
# /vendor_dlkm with rbind. Any other build is left alone.
#
# mali_kbase (Pixel 6a, bluejay): gpu_dvfs_kctx_init() looks the caller up by
# its tgid with find_get_pid() + get_pid_task() and uses the task without a
# NULL check. Inside the container's PID namespace the lookup fails, so the
# first GPU context oopses the kernel (gpu_dvfs_kctx_init+0x50 on Android 16):
# no display, a reset every ~32 s. The fix loads PID 1, the container's init,
# instead of the tgid: ldr w0,[x9] (A16) / ldr w0,[x8] (A12) -> mov w0,#1, at
# gpu_dvfs_kctx_init+0x34 in both builds. Found and first fixed on Android 16
# by the bluejay port (achunt2143); the Android 12 site by the A12 tester.
#   bp4a.251205.006 (Android 16): .text 0x72c50, file offset 0x9cae4
#   CP1A.260405.005 (Android 16): .text 0x6f9a0, file offset 0x98aac
#   CP4A.261205.008.B2 (Android 17): .text 0x6fd9c, file offset 0x98ec8
#   CP4A.261105.040.A1 (Android 17): .text 0x6fd9c, file offset 0x98ec8
#   SD2A.220601.002.B1 (Android 12): .text 0x60f10, file offset 0x61f10. The
#     initramfs already loads a patched copy from vendor_boot; this covers
#     the identical file in vendor_dlkm.
# mali_kbase (Pixel 7, panther): the same function in Google's gs201 build,
# the same bug (the task from get_pid_task() is dereferenced unchecked) and
# the same fix, ldr w0,[x9] -> mov w0,#1 at gpu_dvfs_kctx_init+0x34.
#   cp2a.260705.006 (Android 17): .text 0x6dfec, file offset 0xacd84
# mali_kbase (Pixel 9a, tegu): Google's zumapro build, in vendor_dlkm here (on
# the Pixel 9, tokay, it is in vendor_kernel_boot and the initramfs patches
# it). The same bug and the same fix, ldr w0,[x9] -> mov w0,#1 at
# gpu_dvfs_kctx_init+0x34.
#   CP3A.261005.005 (Android 17): .text 0x6ec80, file offset 0xadaf8
#
# Fields: file, sha256 before, file offset, 4 bytes (octal), sha256 after.
VENDOR_DLKM_PATCHES="
mali_kbase.ko 57bd8597509063c4c949f765a91f798b837840bd1db3e51cc7048e8ce1fe947f 641764 \040\000\200\122 32c1bf5cf14c3884692aff9f65d5b81fc175c008a9740e63cc59e3bb31516a6e
mali_kbase.ko e7197872d06a1d0ddcf155ecca0704977f1ea6db73f76c76444e865005b338c1 401168 \040\000\200\122 a82e769772fe09a27448677633f490e0264201381bdcc71754d678477859db7e
mali_kbase.ko bd66de67604175a9a166688ec6fb0b2076d2154d898e73c05db939d733899717 707972 \040\000\200\122 d17b4e3e38eab9acb046177505fb56c001d754772be291e02c7f77dedb1e5bf7
mali_kbase.ko a053289d2ea0fcae05fff1fe711be3bcfaa1960fb30e37fb3041a462291722c3 625324 \040\000\200\122 85825e8b86d7491ddb1fabd7c7fda543b9214b738343c8e94e3d8b77f97eaadf
mali_kbase.ko d74ae188bdffd51601a9a3debe28996a3b6b531e56da17ca8b595486ec317a6c 626376 \040\000\200\122 bdbffcd8bf2b91f1b94681f76db4a8e286baf07247609b92a28f983ae9e799cb
mali_kbase.ko 7112452c37de9b8eedab559189c4824cdd05ff0056e2fb44ea90d3e1e1219900 626376 \040\000\200\122 1f8b58c19b674016d224bf807946a56738a033295ae397a19df7367954c24e09
mali_kbase.ko ca86b7bafb1980b522c431bbac1f4f478254c1105aca7f42c74502628e6610a7 711416 \040\000\200\122 3d42ae3ba0446624ef60d3689fdeb42f7f0340cfb07c97a569a7c4032adf0596
"
patch_vendor_dlkm_modules() {
    _pd=/vendor_dlkm/lib/modules
    [ -d "$_pd" ] || return 0
    printf '%s\n' "$VENDOR_DLKM_PATCHES" | while read -r _pf _pbefore _poff _pbytes _pafter; do
        [ -n "$_pf" ] && [ -f "$_pd/$_pf" ] || continue
        # Already bound over by an earlier start of this service: then the
        # file reads as the patched build and nothing matches here.
        [ "$(sha256sum "$_pd/$_pf" | cut -d' ' -f1)" = "$_pbefore" ] || continue
        _pcopy=/run/luneos-vendor_dlkm/$_pf
        mkdir -p /run/luneos-vendor_dlkm
        # shellcheck disable=SC2059 # the field is the octal escapes to write
        cp "$_pd/$_pf" "$_pcopy" &&
            printf "$_pbytes" | dd of="$_pcopy" bs=1 seek="$_poff" conv=notrunc 2>/dev/null
        if [ "$(sha256sum "$_pcopy" 2>/dev/null | cut -d' ' -f1)" = "$_pafter" ] &&
           mount --bind "$_pcopy" "$_pd/$_pf"; then
            log "vendor_dlkm: patched $_pf bound over the vendor's (see VENDOR_DLKM_PATCHES)"
        else
            rm -f "$_pcopy"
            log "WARNING: vendor_dlkm: patching $_pf failed, the vendor's copy stays"
        fi
    done
}
patch_vendor_dlkm_modules

load_vendor_dlkm_modules

# Point libprocessgroup at the container's cgroup descriptions.
#
# Every Android library we load through libhybris pulls in libprocessgroup, and
# it reads its two descriptions from /etc on the *host* side - where nothing
# ships them. The result is a wall of noise in logcat from every hybris client,
# surface-manager included:
#
#   E /usr/bin/surface-manager: Failed to read task profiles from /etc/cgroups.json
#   E libprocessgroup: CgroupMap::LoadDescriptors called for [N] failed
#   E libprocessgroup: CgroupMap::FindController called for [N] failed, cgroups
#                      were not initialized properly
#   W libprocessgroup: JoinCgroup: controller blkio is not found
#
# repeated for every controller and every profile lookup. The container ships
# both files, and they describe the same cgroup layout the host mounted, so
# symlinking is enough - with them in place the same process logs none of it.
#
# Not fatal either way: the profile calls fail closed and nothing depends on
# them (see the SetTaskProfiles hook in libhybris). This is about being able to
# read logcat.
link_cgroup_descriptions() {
    for _f in cgroups.json task_profiles.json; do
        [ -e "$ANDROID_ROOT/system/etc/$_f" ] || continue
        # Shipped by android-system now; only an older rootfs lacks them.
        { [ -e "/etc/$_f" ] || [ -L "/etc/$_f" ]; } && continue
        ln -sf "$ANDROID_ROOT/system/etc/$_f" "/etc/$_f" 2>/dev/null &&
            log "linked /etc/$_f -> $ANDROID_ROOT/system/etc/$_f"
    done
}

link_cgroup_descriptions

# A pre-Treble vendor wants a real /persist. The halium_arm GSI has an empty /persist
# directory where a Treble image has a /persist -> /mnt/vendor/persist symlink,
# because the vendor's sensor daemon resolves /persist/sensors and rejects the
# /mnt/vendor/persist/sensors it gets back. The container config bind-mounts persist onto
# that directory; the host's /persist is /android/persist, so give the host the same view
# or everything on the host that reads /persist (the Bluetooth address, Wi-Fi) finds nothing.
if [ -d "$ANDROID_ROOT/persist" ] && [ ! -L "$ANDROID_ROOT/persist" ] &&
        mountpoint -q /mnt/vendor/persist && ! mountpoint -q "$ANDROID_ROOT/persist"; then
    mount --bind /mnt/vendor/persist "$ANDROID_ROOT/persist" &&
        log "bound /mnt/vendor/persist to $ANDROID_ROOT/persist for the host"
fi

exit 0
