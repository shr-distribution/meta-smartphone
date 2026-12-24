#!/bin/sh

# machine.conf should provide $system_partition (for panic scenario)
. /machine.conf

# distro.conf should provide $distro_name
. /distro.conf

# import Halium script
. /functions
. /halium-boot.sh

# This sets up the USB with whatever USB_FUNCTIONS are set to via configfs.
# Stock GKI (bluejay/panther) ships CONFIG_USB_CONFIGFS_ECM=y but no RNDIS,
# MTK vendor kernels (mindphone) the reverse. "rndis" falls back to ECM when the
# kernel has no RNDIS, and adb is added whenever adbd-initramfs is present, so
# the default reaches both kinds of kernel without a per-machine setting.
# Keep this MINIMAL. Measured on the MP01: with "adb rndis ecm acm" the
# controller registers and then disappears - /sys/class/udc holds musb-hdrc
# before usb_setup_configfs() and nothing after it, so the bind fails with
# "No such device" and no gadget ever enumerates. Retrying the bind does not
# help, because the UDC is gone for good rather than flapping.
#
# The working Droidian MT6789 port creates exactly ONE function (rndis, swapped
# to ncm by its halium-hooks). rndis_bam in particular is Qualcomm-only and has
# no business being created here at all.
#
# A machine can override this; the default stays conservative.
USB_FUNCTIONS="${USB_FUNCTIONS:-rndis}"
ANDROID_USB=/sys/class/android_usb/android0
GADGET_DIR=/config/usb_gadget
DEBUG_IP=192.168.2.15
# Fixed gadget MACs (first byte must be even) - without these some kernels
# present 00:00:00:00:00:00 and the host refuses the interface; a stable MAC
# also lets the host remember the connection. Same trick as the tenderloin
# mainline initramfs.
DEBUG_MAC_HOST="FA:75:7F:BB:F4:E6"
DEBUG_MAC_DEV="FA:75:7F:BB:F4:E7"

write() {
	echo -n "$2" >"$1"
}

usb_setup_configfs() {
    mkdir -p /config
    mount -t configfs none /config || true

    mkdir $GADGET_DIR/g1
    write $GADGET_DIR/g1/idVendor                   "0x18D1"
    write $GADGET_DIR/g1/idProduct                  "0xD001"
    mkdir $GADGET_DIR/g1/strings/0x409
    write $GADGET_DIR/g1/strings/0x409/serialnumber "$1"
    write $GADGET_DIR/g1/strings/0x409/manufacturer "Halium initrd"
    write $GADGET_DIR/g1/strings/0x409/product      "Failed to boot"

    # Network functions: mkdir fails when the kernel lacks the function driver
    # (RNDIS missing from stock GKI, rndis_bam is Qualcomm-only, ECM missing
    # from some vendor kernels) - tolerate it and link only what exists.
    if echo $USB_FUNCTIONS | grep -q "rndis"; then
        mkdir $GADGET_DIR/g1/functions/rndis.usb0 2>/dev/null
        # rndis_bam is a Qualcomm function. Creating it on a MediaTek device is
        # at best useless and at worst fatal - see the USB_FUNCTIONS comment.
        [ -d /sys/module/rndis_bam ] && mkdir $GADGET_DIR/g1/functions/rndis_bam.rndis 2>/dev/null
    fi
    # No RNDIS in this kernel (stock GKI: panther, bluejay, every init_boot
    # device): the debug network has to be ECM, or there is none at all and
    # telnet never comes up. Until this, each such machine had to put "ecm" in
    # its own USB_FUNCTIONS (lagos did; panther and bluejay never did).
    if echo $USB_FUNCTIONS | grep -q "ecm" || \
       { echo $USB_FUNCTIONS | grep -q "rndis" && [ ! -d $GADGET_DIR/g1/functions/rndis.usb0 ]; }; then
        mkdir $GADGET_DIR/g1/functions/ecm.usb0 2>/dev/null
    fi
    # Neither RNDIS nor ECM (sunfish's msm-4.14 offers only NCM among the
    # network functions): NCM, or again there is no debug network at all and
    # the shell is reachable over adb only. Linux, macOS and Windows 10+ all
    # drive it without extra drivers.
    if echo $USB_FUNCTIONS | grep -q "ncm" || \
       { echo $USB_FUNCTIONS | grep -qE "rndis|ecm" && \
         [ ! -d $GADGET_DIR/g1/functions/rndis.usb0 ] && \
         [ ! -d $GADGET_DIR/g1/functions/ecm.usb0 ]; }; then
        mkdir $GADGET_DIR/g1/functions/ncm.usb0 2>/dev/null
    fi
    # acm gives a USB serial console on the host (/dev/ttyACM0) with no
    # networking at all; present in stock GKI and the MTK 4.14 kernel
    echo $USB_FUNCTIONS | grep -q "acm" && mkdir $GADGET_DIR/g1/functions/acm.usb0 2>/dev/null
    # fixed MACs for the network functions (see DEBUG_MAC_* above)
    for f in rndis.usb0 ecm.usb0 ncm.usb0; do
        if [ -d $GADGET_DIR/g1/functions/$f ]; then
            write $GADGET_DIR/g1/functions/$f/host_addr "$DEBUG_MAC_HOST" 2>/dev/null
            write $GADGET_DIR/g1/functions/$f/dev_addr  "$DEBUG_MAC_DEV"  2>/dev/null
        fi
    done
    echo $USB_FUNCTIONS | grep -q "mass_storage" && mkdir $GADGET_DIR/g1/functions/storage.0
    # adb whenever this initramfs has an adbd for it: adbd-initramfs is only
    # built in where it fits (ANDROID_INITRAMFS_DEBUG_ADBD), and without the
    # ffs.adb function it starts but no host can ever reach it.
    if echo $USB_FUNCTIONS | grep -q "adb" || [ -x /usr/bin/adbd-initramfs ]; then
        mkdir $GADGET_DIR/g1/functions/ffs.adb
    fi

    mkdir $GADGET_DIR/g1/configs/c.1
    mkdir $GADGET_DIR/g1/configs/c.1/strings/0x409
    write $GADGET_DIR/g1/configs/c.1/strings/0x409/configuration "$USB_FUNCTIONS"

    [ -d $GADGET_DIR/g1/functions/rndis.usb0 ] && ln -s $GADGET_DIR/g1/functions/rndis.usb0 $GADGET_DIR/g1/configs/c.1
    [ -d $GADGET_DIR/g1/functions/rndis_bam.rndis ] && ln -s $GADGET_DIR/g1/functions/rndis_bam.rndis $GADGET_DIR/g1/configs/c.1
    [ -d $GADGET_DIR/g1/functions/ecm.usb0 ] && ln -s $GADGET_DIR/g1/functions/ecm.usb0 $GADGET_DIR/g1/configs/c.1
    [ -d $GADGET_DIR/g1/functions/ncm.usb0 ] && ln -s $GADGET_DIR/g1/functions/ncm.usb0 $GADGET_DIR/g1/configs/c.1
    [ -d $GADGET_DIR/g1/functions/acm.usb0 ] && ln -s $GADGET_DIR/g1/functions/acm.usb0 $GADGET_DIR/g1/configs/c.1
    echo $USB_FUNCTIONS | grep -q "mass_storage" && ln -s $GADGET_DIR/g1/functions/storage.0 $GADGET_DIR/g1/configs/c.1
    [ -d $GADGET_DIR/g1/functions/ffs.adb ] && ln -s $GADGET_DIR/g1/functions/ffs.adb $GADGET_DIR/g1/configs/c.1
}

# Bring up telnet on the USB gadget network so the debug shell is reachable
# without adb (UBports/Mer convention: device 192.168.2.15, telnet port 23).
# The interface name is read back from the configfs function that actually
# bound; the sysfs scan covers the legacy android_usb path. All tools used
# here (telnetd, udhcpd, ip) are busybox applets already in the initramfs.
start_debug_network() {
    ifname=""
    for f in $GADGET_DIR/g1/functions/rndis.usb0 $GADGET_DIR/g1/functions/ecm.usb0 $GADGET_DIR/g1/functions/ncm.usb0; do
        [ -f "$f/ifname" ] && ifname=$(cat "$f/ifname") && [ -n "$ifname" ] && break
        ifname=""
    done
    if [ -z "$ifname" ]; then
        for i in usb0 rndis0; do
            [ -d /sys/class/net/$i ] && ifname=$i && break
        done
    fi
    if [ -z "$ifname" ]; then
        tell_kmsg "debug: no usb network interface found, telnet unavailable (adb only)"
        return 1
    fi

    # The netdev does not exist the instant the gadget function does.
    # $GADGET_DIR/.../ifname is readable from configfs as soon as the function
    # is created, but /sys/class/net/<if> only appears once the gadget is bound
    # and the host has enumerated it - so configuring it immediately silently
    # does nothing, and the device comes up with a live gadget, a carrier, and
    # no address. That looks exactly like a dead device from the host: the
    # gadget enumerates, ping gets nowhere, and ARP stays INCOMPLETE. Seen twice
    # on the MP01, both times "fixed" by a power cycle, i.e. by winning the race
    # on the next try. Wait for it instead.
    _n=0
    while [ ! -d /sys/class/net/"$ifname" ] && [ $_n -lt 50 ]; do
        usleep 200000
        _n=$((_n + 1))
    done
    if [ ! -d /sys/class/net/"$ifname" ]; then
        tell_kmsg "debug: $ifname never appeared, telnet unavailable (adb only)"
        return 1
    fi

    # Retry the address too: the interface can exist a moment before it will
    # accept configuration, and a silent failure here costs a whole debug cycle.
    _n=0
    while [ $_n -lt 10 ]; do
        ip link set "$ifname" up 2>/dev/null
        ip addr add $DEBUG_IP/24 dev "$ifname" 2>/dev/null
        if ip addr show dev "$ifname" 2>/dev/null | grep -q "$DEBUG_IP"; then
            break
        fi
        usleep 200000
        _n=$((_n + 1))
    done
    if ip addr show dev "$ifname" 2>/dev/null | grep -q "$DEBUG_IP"; then
        tell_kmsg "debug: $ifname configured with $DEBUG_IP after $_n retries"
    else
        tell_kmsg "debug: WARNING could not set $DEBUG_IP on $ifname"
    fi

    # DHCP so the host side needs zero configuration (UBports lease range)
    mkdir -p /var/lib/misc
    touch /var/lib/misc/udhcpd.leases
    cat > /etc/udhcpd.conf <<EOF
start 192.168.2.20
end 192.168.2.90
interface $ifname
option subnet 255.255.255.0
EOF
    udhcpd /etc/udhcpd.conf 2>/dev/null

    # busybox telnetd needs devpts (mounted by setup_devtmpfs, guard anyway)
    mkdir -p /dev/pts
    mountpoint -q /dev/pts || mount -t devpts devpts /dev/pts
    telnetd -b $DEBUG_IP:23 -l /bin/sh
    tell_kmsg "debug: telnet ready on $ifname, $DEBUG_IP port 23"

    # netconsole (Tier B kernels with CONFIG_NETCONSOLE_DYNAMIC only - it is
    # KMI-poison on Tier A GKI, NETPOLL changes struct net_device): stream
    # kmsg to the host over UDP, surviving switch_root. Broadcast target so
    # the host address does not matter; listen with  nc -ul 6666
    # (same receiver as the tenderloin mainline netconsole, which uses the
    # kernel cmdline instead because its gadget is kernel-owned from boot).
    modprobe netconsole 2>/dev/null
    if [ -d /sys/kernel/config ]; then
        mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config 2>/dev/null
    fi
    NCDIR=/sys/kernel/config/netconsole
    if [ -d "$NCDIR" ] && mkdir "$NCDIR/target1" 2>/dev/null; then
        write "$NCDIR/target1/dev_name"    "$ifname"
        write "$NCDIR/target1/local_ip"    "$DEBUG_IP"
        write "$NCDIR/target1/remote_ip"   "192.168.2.255"
        write "$NCDIR/target1/remote_mac"  "ff:ff:ff:ff:ff:ff"
        write "$NCDIR/target1/remote_port" "6666"
        if write "$NCDIR/target1/enabled" "1" 2>/dev/null; then
            tell_kmsg "debug: netconsole streaming kmsg to udp broadcast port 6666"
            # Boot-param netconsole targets replay the early printk buffer
            # (CON_PRINTBUFFER); dynamic targets do not. Re-inject the buffer
            # so the host sees history from power-on too. One write per line
            # (a bulk redirect would chunk arbitrarily into kmsg records);
            # needs printk.devkmsg=on on the cmdline or the writes ratelimit.
            dmesg 2>/dev/null | while read -r l; do
                echo "replay: $l" > /dev/kmsg
            done
        else
            rmdir "$NCDIR/target1" 2>/dev/null
        fi
    fi

    # ACM serial console on the host's /dev/ttyACM0 (no networking needed);
    # the gadget tty appears as /dev/ttyGS0 shortly after UDC bind
    i=0
    while [ $i -lt 10 ] && [ ! -c /dev/ttyGS0 ]; do i=$((i+1)); usleep 200000; done
    if [ -c /dev/ttyGS0 ]; then
        (while :; do getty -n -l /bin/sh 115200 ttyGS0 2>/dev/null || sleep 2; done) &
        tell_kmsg "debug: serial console on gadget acm (host: screen /dev/ttyACM0 115200)"
    fi
}

# This sets up the USB with whatever USB_FUNCTIONS are set to via android_usb
usb_setup_android_usb() {
    write $ANDROID_USB/enable          0
    write $ANDROID_USB/functions       ""
    write $ANDROID_USB/enable          1
    usleep 500000 # 0.5 delay to attempt to remove rndis function
    write $ANDROID_USB/enable          0
    write $ANDROID_USB/idVendor        18D1
    write $ANDROID_USB/idProduct       D001
    write $ANDROID_USB/iManufacturer   "Halium initrd"
    write $ANDROID_USB/iProduct        "Failed to boot"
    write $ANDROID_USB/iSerial         "$1"
    write $ANDROID_USB/f_ffs/aliases   adb
    write $ANDROID_USB/functions       ffs
    write $ANDROID_USB/enable          1
}

# This determines which USB setup method is going to be used

setup_devtmpfs() {
    mount -t devtmpfs -o mode=0755,nr_inodes=0 devtmpfs $1/dev
    # Create additional nodes which devtmpfs does not provide
    test -c $1/dev/fd || ln -sf /proc/self/fd $1/dev/fd
    test -c $1/dev/stdin || ln -sf fd/0 $1/dev/stdin
    test -c $1/dev/stdout || ln -sf fd/1 $1/dev/stdout
    test -c $1/dev/stderr || ln -sf fd/2 $1/dev/stderr
    test -c $1/dev/socket || mkdir -m 0755 $1/dev/socket
    test -e $1/dev/pts || mkdir -m 0755 -p $1/dev/pts
    test -e $1/dev/pts/0 || mount -t devpts devpts $1/dev/pts
}

# Vendor modules that USB itself depends on, loaded before any gadget setup.
#
# Not a guess - this is what the working Droidian MT6789 port does, and its
# comment is the whole story:
#
#   halium_hook_panic() {
#       # USB setup requires this, also avoids mandatory replug issue
#       modprobe tcpci_late_sync.ko
#   }
#     - deathmist/halium-gki, branch q25-droidian, ramdisk-overlay/scripts/halium-hooks
#
# On MT6789 the USB role (peripheral vs host) is decided by the Type-C port
# controller. Until tcpc_class + tcpc_mt6375 + tcpci_late_sync are loaded the
# controller never enters peripheral mode, so **no UDC is ever created**,
# /sys/class/udc stays empty, and the gadget bind below is a silent no-op. On a
# device with no UART and an E Ink panel that is indistinguishable from a hang,
# and it is what made this port so hard to debug: every failure looked the same.
#
# Vendor order (modules.load lines 115, 116, 133); none has a modules.dep entry,
# so none can drag in something that blocks.
#
# Also load the watchdog: MediaTek's bootloader arms a hardware watchdog that
# stock init feeds, and without mtk_wdt the SoC resets this shell after ~20 s.
#
# All no-ops where the file is absent, i.e. every device whose USB is built in.
USB_PREREQ_MODULES="mtk_wdt tcpc_class tcpc_mt6375 tcpci_late_sync"

# Pick the first real (non-dummy) UDC.
#
# NOT "ls /sys/class/udc | grep -v dummy". busybox ls column-formats even when
# its stdout is a pipe, so it emits "dummy_udc.0  musb-hdrc" as ONE line; that
# line contains "dummy", so grep -v drops BOTH entries and the result is empty.
# That single bug cost an entire debugging session: the gadget bind failed with
# "No such device" on a device that had a perfectly good musb-hdrc UDC all
# along, and every downstream conclusion - flapping controller, host-mode role,
# hostile function creation - was chasing an artefact of it.
#
# Globbing the directory avoids parsing ls output at all.
first_real_udc() {
    for _u in /sys/class/udc/*; do
        [ -e "$_u" ] || continue
        _n=${_u##*/}
        case "$_n" in *dummy*) continue ;; esac
        echo "$_n"
        return 0
    done
    return 1
}

have_real_udc() { [ -n "$(first_real_udc)" ]; }

load_usb_prereq_modules() {
    [ -d /lib/modules ] || return 0
    have_real_udc && { tell_kmsg "initrd: UDC already present"; return 0; }

    # The named chain first - the Type-C controller decides peripheral vs host
    # mode, and the working Droidian MT6789 port says USB setup requires it.
    for m in $USB_PREREQ_MODULES; do
        [ -f "/lib/modules/$m.ko" ] || continue
        insmod "/lib/modules/$m.ko" 2>/dev/null && tell_kmsg "initrd: loaded $m"
    done
    have_real_udc && { tell_kmsg "initrd: UDC after named chain"; return 0; }

    # Still nothing: the controller driver cannot *probe* until its clocks,
    # pinctrl and phy exist, and on MediaTek those are all vendor modules too
    # (clk-mt6789, pinctrl-mt6789, phy-mtk-tphy ...). Rather than hardcode that
    # chain - guessing it wrong has cost this port several hours - load the
    # vendor's own module set, and stop at the first module that produces a UDC.
    [ -f /lib/modules/modules.load ] || return 1

    # With a modules.dep (every GKI device), load them the way
    # load_kernel_modules() does: in dependency order, with the module.param=
    # options from the cmdline, and with our own builds staged over the
    # vendor's. The raw walk below does none of that, and on Tensor it is fatal:
    # ufs-pixel-fips140.ko comes before the USB controller in modules.load
    # (panther: line 98, dwc3-exynos-usb line 100), loads without its
    # fips_*_lba options, and its FMP self-test panics the kernel. So every boot
    # that went through panic() - enable_adb with the debug shell, or any real
    # failure - reset there before the gadget existed (seen in bluejay's ramoops,
    # and the panther debug kit of 2 Dec 2026 looped the same way).
    # Loading the whole set again afterwards is harmless: insmod refuses what is
    # already in, and the second pass ends at once.
    if [ -f /lib/modules/modules.dep ]; then
        tell_kmsg "initrd: no UDC yet, loading the modules in dependency order"
        load_kernel_modules
        have_real_udc && { tell_kmsg "initrd: UDC after loading the modules"; return 0; }
        tell_kmsg "initrd: modules loaded, still no UDC"
        return 1
    fi

    # No modules.dep to resolve with: walk modules.load as it is.
    tell_kmsg "initrd: no UDC yet, walking modules.load for one"
    n=0
    while read -r m; do
        [ -n "$m" ] || continue
        insmod "/lib/modules/$m" 2>/dev/null
        n=$((n+1))
        if have_real_udc; then
            tell_kmsg "initrd: UDC appeared after $n modules (last: $m)"
            return 0
        fi
    done < /lib/modules/modules.load
    tell_kmsg "initrd: walked $n modules, still no UDC"
    return 1
}

# Write the whole boot record to a spare partition when the initramfs gives up.
#
# "initrd_log_to_part" (below) is a PROBE: it exits before mountroot ever runs,
# so it can only ever answer "does storage come up", never "why did the boot
# fail". This is the other half - the same dump, taken at the moment of failure,
# with everything the boot actually did in it.
#
# That works because tell_kmsg writes to /dev/kmsg and Halium's mountroot does
#     exec &>/dev/kmsg
# on entry, so every line the premount scripts and mountroot print is already in
# the kernel ring buffer. Dumping dmesg here therefore captures the whole run,
# not just the panic string.
#
# Gated on "initrd_log_fail" so it stays inert on every device that does not ask
# for it. Read it back over the preloader:
#
#   ( cd ~/mtkclient && python3 mtk.py r init_boot_a fail.bin )
#   tr -d '\0' < fail.bin | less
# Make a block device node for a partition NAME, from sysfs major:minor.
#
# Not /dev/<name>: panic() and the debug branches can be reached before
# start_mdev(), and create_partition_links() only runs on the normal path, so
# /dev may hold no block nodes at all. An earlier version of the log probe wrote
# to a path that did not exist and the partition read back as zeros - a false
# negative indistinguishable from "storage is down".
#
# Usage: mknod_partname init_boot_a /dev/faillog
mknod_partname() {
    _mp_want=$1
    _mp_node=$2
    for _mp_blk in /sys/class/block/*; do
        [ -r "$_mp_blk/uevent" ] || continue
        [ "$(sed -n 's/^PARTNAME=//p' "$_mp_blk/uevent" 2>/dev/null)" = "$_mp_want" ] || continue
        _mp_dev=$(cat "$_mp_blk/dev" 2>/dev/null)
        [ -n "$_mp_dev" ] || continue
        rm -f "$_mp_node"
        if mknod "$_mp_node" b "${_mp_dev%%:*}" "${_mp_dev##*:}" 2>/dev/null; then
            echo "$_mp_node"
            return 0
        fi
    done
    return 1
}

# Where the two dumpers write: "<node> <offset in MiB>".
#
# By default each gets a partition of its own, init_boot_a for the failure dump
# and init_boot_b for the progress log, which is what the MT6789 has spare.
# A device without init_boot names one spare partition on the command line
# instead, initrd_log_part=<partname>, and the two share it: progress at 0 MiB,
# the failure dump at 64 MiB, so they still never overwrite each other. The
# partition's previous contents are destroyed, so name one nothing boots from
# (on the Titan Pocket: cache, which LuneOS bind-mounts over from userdata).
#
# Usage: log_target fail|progress
log_target() {
    _lt_part=$(sed -n 's/.*initrd_log_part=\([^ ]*\).*/\1/p' /proc/cmdline 2>/dev/null)
    if [ -n "$_lt_part" ]; then
        _lt_node=$(mknod_partname "$_lt_part" /dev/log-$1) || return 1
        case "$1" in fail) echo "$_lt_node 64" ;; *) echo "$_lt_node 0" ;; esac
        return 0
    fi
    case "$1" in
        fail) _lt_node=$(mknod_partname init_boot_a /dev/faillog) \
                  || _lt_node=$(mknod_partname init_boot_b /dev/faillog) ;;
        *)    _lt_node=$(mknod_partname init_boot_b /dev/progresslog) ;;
    esac
    [ -n "$_lt_node" ] && echo "$_lt_node 0"
}

# Write stdin to $1 at offset $2 MiB without truncating the rest. A shorter
# record leaves the tail of a longer earlier one behind it; "=== END ===" marks
# where the current one stops.
write_log_at() {
    dd of="$1" bs=1M seek="$2" conv=notrunc 2>/dev/null
}

# Dump the kernel log to a spare partition PERIODICALLY, in the background.
#
# dump_fail_to_part() below only fires from panic(), so it records a failure and
# nothing else. A HANG - which is what this device actually does - never reaches
# panic, writes nothing, and is then indistinguishable from "the kernel never
# started". Measured: after flashing a panic-only image, init_boot_a read back as
# 8 MiB of zeros, which answered nothing.
#
# So write continuously instead. Whatever stage the boot dies at, the last dump
# names it, because tell_kmsg goes to /dev/kmsg and Halium's mountroot does
#     exec &>/dev/kmsg
# on entry - so the ring buffer holds every line the premount scripts and
# mountroot print.
#
# Uses init_boot_b, leaving init_boot_a to the panic dump: two partitions means
# the two writers can never interleave, and a panic still gets the richer record.
start_progress_dumper() {
    grep -q initrd_log_fail /proc/cmdline 2>/dev/null || return 0
    # Called twice: early for a device that names initrd_log_part (built-in
    # storage, present before any module loads) and again after mdev. Once
    # running, the second call has nothing to do.
    [ -e /dev/.progress-dumper ] && return 0

    # Built-in storage can still be finishing its probe this early; give the
    # partition up to 10 s to appear before giving up.
    _pd_i=0
    until _pd_target=$(log_target progress); do
        _pd_i=$((_pd_i + 1))
        [ $_pd_i -lt 50 ] || {
            tell_kmsg "PROGRESS: no partition to write to"
            return 1
        }
        usleep 200000
    done
    : > /dev/.progress-dumper
    set -- $_pd_target
    _pd_node=$1
    _pd_off=$2
    tell_kmsg "PROGRESS: dumping every 3s to $_pd_node at ${_pd_off} MiB"
    (
        _pd_n=0
        while [ $_pd_n -lt 200 ] && [ ! -e /run/initrd-stage-done ]; do
            {
                echo "=== LUNEOS INITRAMFS PROGRESS LOG ==="
                echo "sample: $_pd_n"
                echo "uptime: $(cat /proc/uptime 2>/dev/null)"
                echo "stage: $(cat /run/initrd-stage 2>/dev/null)"
                echo "--- mounts ---"
                cat /proc/mounts 2>/dev/null
                echo "--- dmesg ---"
                dmesg 2>/dev/null
                echo "=== END ==="
            } 2>/dev/null | write_log_at "$_pd_node" "$_pd_off"
            sync
            _pd_n=$((_pd_n + 1))
            sleep 3
        done
    ) &
}

# Name the current stage, for the dumper to record.
#
# A hang inside a command that prints nothing (a blocking mount, an lvm scan
# waiting on a device) leaves no kmsg line, so the dmesg tail alone cannot say
# where it stopped. This does.
stage() {
    echo "$1" > /run/initrd-stage 2>/dev/null
    tell_kmsg "STAGE: $1"
}

dump_fail_to_part() {
    grep -q initrd_log_fail /proc/cmdline 2>/dev/null || return 0

    _df_target=$(log_target fail)
    if [ -z "$_df_target" ]; then
        tell_kmsg "FAILLOG: no partition to write to"
        return 1
    fi
    set -- "$1" $_df_target
    dump_target=$2
    dump_off=$3
    tell_kmsg "FAILLOG: writing to $dump_target at ${dump_off} MiB"

    {
        echo "=== LUNEOS INITRAMFS FAILURE LOG ==="
        echo "reason: $1"
        echo "uptime: $(cat /proc/uptime 2>/dev/null)"
        echo "cmdline: $(cat /proc/cmdline 2>/dev/null)"
        echo "--- mounts ---"
        cat /proc/mounts 2>/dev/null
        echo "--- /dev ---"
        ls /dev 2>/dev/null | tr '\n' ' '; echo
        echo "--- /dev/mapper ---"
        ls -l /dev/mapper 2>/dev/null
        echo "--- lvm ---"
        if command -v lvm >/dev/null 2>&1; then
            lvm pvs 2>&1
            lvm vgs 2>&1
            lvm lvs 2>&1
        fi
        echo "--- partnames ---"
        for _b in /sys/class/block/*; do
            sed -n 's/^PARTNAME=/  /p' "$_b/uevent" 2>/dev/null
        done
        echo "--- lsmod ---"
        lsmod 2>/dev/null
        echo "--- /halium-system ---"
        ls /halium-system 2>/dev/null | tr '\n' ' '; echo
        echo "--- /tmpmnt ---"
        ls /tmpmnt 2>/dev/null | tr '\n' ' '; echo
        echo "--- e2fsck ---"
        cat /run/e2fsck.out 2>/dev/null
        echo "--- dmesg ---"
        dmesg 2>/dev/null
        echo "=== END ==="
    } 2>/dev/null | write_log_at "$dump_target" "$dump_off"
    sync
    tell_kmsg "FAILLOG: written to $dump_target"
}

panic() {
    tell_kmsg "$distro_name initramfs failed:"
    tell_kmsg "$1"

    # Get the record onto permanent storage FIRST. Everything below this line
    # (module loading, gadget bind, adbd, the debug shell) has hung on this
    # hardware before, and a log that only exists in RAM is lost when it does.
    dump_fail_to_part "$1"

    # Everything below hands out root with no password: adbd (root, no key
    # check), telnetd -l /bin/sh, a getty -l /bin/sh on the ACM port and
    # /bin/sh itself. Anyone who can make the boot fail, or put enable_adb on
    # the command line, would get it. So it is in a debug build only
    # (INITRAMFS_DEBUG_SHELL = "1", written into /distro.conf by the recipe);
    # otherwise reboot once the record is on storage (the reboot that is
    # commented out below). initrd_log_fail still holds, so the record stays
    # the last one written.
    # shellcheck disable=SC2154 # set in /distro.conf
    if [ "$initramfs_debug_shell" != "1" ]; then
        tell_kmsg "initrd: no debug shell in this build (INITRAMFS_DEBUG_SHELL)"
        if grep -q initrd_log_fail /proc/cmdline 2>/dev/null; then
            tell_kmsg "initrd: holding after failure (initrd_log_fail)"
            while :; do sleep 3600; done
        fi
        tell_kmsg "initrd: rebooting in 15s"
        sync
        sleep 15
        reboot -f
        echo b > /proc/sysrq-trigger 2>/dev/null
        while :; do sleep 3600; done
    fi

    # Bring up the hardware this shell needs, with the REAL loader.
    #
    # Measured on the MP01, from a log recovered off a spare partition because
    # the device has no console at all:
    #
    #   [0.73s] no UDC yet, walking modules.load for one
    #   [5.84s] walked 159 modules, still no UDC    <- raw modules.load order
    #   [5.86s] resolved dependency order for 159 modules
    #   [9.68s] userdata partition appeared: sdc59
    #   [9.69s] udc=[dummy_udc.0 musb-hdrc]         <- appears only now
    #
    # modules.load is a LIST, not an order. Walking it directly loads almost
    # nothing, so musb-hdrc never probes and /sys/class/udc holds only
    # dummy_udc.0 - which is precisely why the debug gadget never appeared.
    # load_kernel_modules() resolves modules.dep and softdep the way libmodprobe
    # does, and then a real UDC exists.
    load_usb_prereq_modules
    load_kernel_modules
    #tell_kmsg "Waiting for 15 seconds before rebooting"
    #sleep 15s
    #reboot

    # The iSerial string doubles as a host-visible stage marker: watch it with
    #   while :; do lsusb -v 2>/dev/null | grep 'iSerial'; done | uniq
    if [ -d $ANDROID_USB ]; then
        usb_setup_android_usb "LuneOS initrd telnet $DEBUG_IP: $1"
    else
        usb_setup_configfs "LuneOS initrd telnet $DEBUG_IP: $1"
    fi

    mkdir -p /dev/usb-ffs/adb
    mount -o uid=2000,gid=2000 -t functionfs adb /dev/usb-ffs/adb

    usleep 500000

    # adbd has to be started before gadget is configured. adbd-initramfs
    # (android-tools-adbd-initramfs) lets any host in: the rootfs's adbd asks
    # the developer mode service, which does not run here, so it would let
    # nobody in. Machines without room for it (ANDROID_INITRAMFS_DEBUG_ADBD)
    # do not have it.
    [ -x /usr/bin/adbd-initramfs ] && /usr/bin/adbd-initramfs &

    usleep 500000

    # Bind to a real UDC, RETRYING - the controller comes and goes.
    #
    # Measured on the MP01: musb-hdrc is present one moment and absent the next,
    # while the Type-C attach thread runs (mt6375_tcpc_probe succeeds,
    # typec_attach_thread starts, and MUSB in dual-role only keeps a UDC
    # registered while the port is in peripheral mode). A single sample of
    # /sys/class/udc therefore reads empty about as often as not, the write fails
    # with "No such device", and there is no gadget - which is what made this
    # device look completely dead for hours.
    #
    # grep -v dummy is mandatory: dummy_udc.0 sorts first, accepts the bind, and
    # does nothing.
    bound=0
    i=0
    while [ $i -lt 100 ]; do
        udc=$(first_real_udc)
        if [ -n "$udc" ] && [ -e $GADGET_DIR/g1/UDC ]; then
            if echo "$udc" > $GADGET_DIR/g1/UDC 2>/dev/null; then
                tell_kmsg "initrd: gadget bound to UDC $udc after $i tries"
                bound=1
                break
            fi
        fi
        i=$((i+1))
        usleep 200000
    done
    [ $bound -eq 1 ] || tell_kmsg "initrd: NO UDC after 20s - no adb, no telnet, no acm"

    # gadget is live - the network interface exists only from this point on
    start_debug_network

    /bin/sh

    # With no console attached the shell above reads EOF and returns at once.
    # Halium's callers then carry on, init eventually exits, the kernel panics
    # and the device reboots - a loop that throws away the gadget and keeps
    # overwriting the records just written. Stay up instead, so adb/telnet
    # remain reachable (and, with initrd_log_fail, the failure dump stays the
    # last thing written). Only debug-shell builds get here; every caller is a
    # boot that cannot go on, or enable_adb asking to stop in the initramfs.
    #
    # This used to hold only with initrd_log_fail on the cmdline, and that is
    # no answer on init_boot devices: the failure dump goes to init_boot_a,
    # which on a Pixel 7 is the live init_boot. Without it, the "always stop"
    # debug images let the boot carry on (seen on bluejay, December 2026).
    tell_kmsg "initrd: holding in the debug shell"
    while :; do sleep 3600; done
}

mount_kernel_modules() {
    # Stage the kernel modules that ride in this initramfs into the rootfs.
    #
    # On a device whose vendor loads kernel modules (the QTI audio DLKM stack,
    # qcacld wlan, touch, haptics ...), the modules and the kernel have to agree
    # about the ABI. Trying to make the *vendor's* prebuilt .ko files load into
    # our kernel is a losing game: the LuneOS config delta moves the genksyms
    # CRC of 8158 of 12823 exported symbols. Bisected per option on sunfish, two
    # options account for all of it - FANOTIFY (a member in struct user_struct,
    # which struct cred points at) and CGROUP_DEVICE (CGROUP_SUBSYS_COUNT sizes
    # arrays in struct css_set) - and the sets overlap, so removing one while the
    # other stays improves nothing. Even CRC-clean, 5 of the 41 still fail.
    #
    # So build the modules instead, from the same kernel tree and config, where
    # they match by construction. They ship in this initramfs rather than in the
    # rootfs for two reasons: the rootfs is the generic halium-arm64 one and
    # cannot carry per-machine modules, and shipping them next to the kernel in
    # one boot image makes it impossible for the two to drift apart.
    #
    # The initramfs is freed at switch_root, so copy them where the running
    # system can reach them; mount-android.sh then binds this directory over
    # /android/vendor/lib/modules so the container's own init.insmod.sh loads
    # ours, in the vendor's own order.
    kver=$(uname -r)

    # Two layouts, because the two device shapes package modules differently:
    #
    #   /lib/modules/$kver/...    a kernel-modules package (sunfish, kernel.bbclass)
    #   /usr/lib/modules/*.ko     flat, from a standalone recipe's tarball (bramble)
    #
    # The flat one exists because those modules must also override the
    # vendor_boot ramdisk's, which is flat - see stage_our_kernel_modules().
    # Either way mount-android.sh wants them under /lib/modules/$kver in the
    # rootfs, where its overlay looks.
    src=
    if [ -d "/lib/modules/$kver" ]; then
        src="/lib/modules/$kver"
    else
        for _ko in /usr/lib/modules/*.ko; do
            [ -e "$_ko" ] && { src=/usr/lib/modules; break; }
        done
    fi
    [ -n "$src" ] || { tell_kmsg "no staged kernel modules for $kver"; return 0; }

    # Stage beside the rootfs, not into it. The rootfs is meant to be
    # read-only (and under OSTree it is), so /usr/lib/modules gets an overlay
    # whose upper layer lives on the data partition: the modules show up at
    # /lib/modules/$kver as before, depmod (luneos-device-config) can still
    # write next to them, and the rootfs is never touched. On the data
    # partition rather than in a tmpfs, so they are copied once per boot image
    # and not every boot: bramble carries 329 of them. Already a mount point
    # means a second run; no overlay support (3.4 and 3.10 kernels) or no
    # data partition leaves the old way, which needs a writable rootfs.
    moddir=${rootmnt}/usr/lib/modules
    if [ -d "$moddir" ] && [ -n "$datadir" ] && [ -d "$datadir" ] &&
       ! mountpoint -q "$moddir"; then
        modstore=$datadir/kernel-modules
        if mkdir -p "$modstore/upper" "$modstore/work" &&
           mount -t overlay overlay \
               -o "lowerdir=$moddir,upperdir=$modstore/upper,workdir=$modstore/work" \
               "$moddir" 2>/dev/null; then
            tell_kmsg "kernel modules overlay: $moddir over $modstore"
        else
            tell_kmsg "no overlay for $moddir, staging into the rootfs itself"
        fi
    fi

    # The marker holds a fingerprint of what was staged, not just its presence.
    # uname -r does not change when a kernel is rebuilt, and each build signs
    # with a key of its own (kernel-module-signing.inc). A marker that only said
    # "staged" kept the old modules after a new boot image, and a MODULE_SIG_FORCE
    # kernel then refused every one of them.
    stamp=$(find "$src" -type f | sort | xargs md5sum 2>/dev/null | md5sum)
    dst="${rootmnt}/lib/modules/$kver"
    if [ -f "$dst/.luneos-staged" ]; then
        if [ "$(cat "$dst/.luneos-staged")" = "$stamp" ]; then
            tell_kmsg "kernel modules for $kver already staged in the rootfs"
            return 0
        fi
        tell_kmsg "kernel modules for $kver changed, staging them again"
        rm -rf "$dst"
    fi

    mkdir -p "$dst" || { tell_kmsg "WARNING: cannot create $dst"; return 0; }
    if cp -a "$src/." "$dst/" 2>/dev/null; then
        # modules-load.d is on the rootfs's search path only for a packaged
        # module; luneos-device-config reads this copy after running depmod.
        for _c in /usr/lib/modules-load.d/*.conf; do
            [ -e "$_c" ] || continue
            mkdir -p "$dst/modules-load.d" && cp -f "$_c" "$dst/modules-load.d/"
        done
        echo "$stamp" > "$dst/.luneos-staged"
        tell_kmsg "staged $(find "$dst" -name '*.ko' | wc -l) kernel modules into the rootfs"
    else
        tell_kmsg "WARNING: failed to stage kernel modules into $dst"
    fi
}

setup_machine_id() {
    # Keep the machine ID on the data partition and bind it over the rootfs's
    # /etc/machine-id.
    #
    # On a read-only rootfs systemd finds /etc/machine-id empty, makes up an
    # ID for this boot only, and its systemd-machine-id-commit.service is
    # skipped (ConditionPathIsReadWrite=/etc): a new ID at every boot, so a new
    # journal each time, and a new adb serial, which is derived from it. A link
    # from /etc into /var does not help on a first boot: systemd then mounts
    # its transient file over the link's target, and the commit only looks at
    # /etc/machine-id. With a valid ID in place before systemd starts, none of
    # that runs. Nothing in the image uses ConditionFirstBoot, which an ID
    # made here instead of by systemd skips.
    #
    # The first time, an ID the rootfs already holds (a writable rootfs where
    # systemd wrote one) is carried over, so the device keeps its identity.
    [ -n "$datadir" ] && [ -d "$datadir" ] || return 0
    etcid=${rootmnt}/etc/machine-id
    store=$datadir/machine-id
    machine_id_valid() { grep -qxE '[0-9a-f]{32}' "$1" 2>/dev/null && ! grep -qx '0\{32\}' "$1"; }

    if ! machine_id_valid "$store"; then
        if machine_id_valid "$etcid"; then
            cp "$etcid" "$store.tmp"
            tell_kmsg "machine-id: kept the rootfs's own"
        else
            # A random (version 4) ID, as systemd would make it. hexdump, as
            # this busybox's od knows neither -A nor -N nor -t.
            hexdump -n 16 -e '16/1 "%02x" "\n"' /dev/urandom |
                awk '{ printf "%s4%s%x%s\n", substr($0, 1, 12), substr($0, 14, 3),
                       8 + index("0123456789abcdef", substr($0, 17, 1)) % 4,
                       substr($0, 18) }' > "$store.tmp"
            tell_kmsg "machine-id: made a new one"
        fi
        machine_id_valid "$store.tmp" && chmod 0444 "$store.tmp" && mv -f "$store.tmp" "$store" ||
            { rm -f "$store.tmp"; tell_kmsg "WARNING: could not store a machine-id"; return 0; }
    fi

    # Bound only over a plain file: a rootfs without one (or with a link
    # there) is left to systemd.
    if [ -f "$etcid" ] && [ ! -L "$etcid" ]; then
        mount -o bind "$store" "$etcid" ||
            tell_kmsg "WARNING: could not bind $store over /etc/machine-id"
    fi
}

# Create /dev/<partname> symlinks from sysfs PARTNAME.
#
# mountroot() locates the data partition with
#     part=$(find /dev -name userdata | tail -1)
# i.e. it expects a device node *named* userdata. mdev only creates kernel names
# (/dev/sdc59 here) and no by-name links, so on this device the search finds
# nothing and mountroot panics with "Couldn't find data partition" - while the
# partition is present, mounted cleanly by hand, and holding both rootfs.img and
# android-rootfs.img.
#
# udev-based systems get /dev/disk/by-partlabel for free; a busybox mdev
# initramfs does not. Synthesising the links keeps mountroot unmodified and
# works for every partlist entry (userdata/UDA/DATAFS/USERDATA) and for the
# A/B-suffixed lookups further down.
#
# No-op where the links already exist.
create_partition_links() {
    for _blk in /sys/class/block/*; do
        [ -r "$_blk/uevent" ] || continue
        _pn=$(sed -n 's/^PARTNAME=//p' "$_blk/uevent" 2>/dev/null)
        [ -n "$_pn" ] || continue
        _dev="/dev/${_blk##*/}"
        [ -e "$_dev" ] || continue
        [ -e "/dev/$_pn" ] || ln -sf "$_dev" "/dev/$_pn"
    done
    tell_kmsg "initrd: created /dev/<partname> links ($(ls /dev/userdata 2>/dev/null && echo 'userdata ok' || echo 'no userdata'))"
}

start_mdev() {
    echo /sbin/mdev > /sys/kernel/uevent_helper
    /sbin/mdev -s > /dev/kmsg
}

stop_mdev() {
    killall mdev
    echo "" > /sys/kernel/uevent_helper
}

process_bind_mounts() {
    # We need to mount some directories read-write in order to have a working
    # system so bind mount them from the outside into the rootfs. If we're
    # doing this the first time we have to remove the old data and copy the
    # initial data
    
    # NOTE: for /var it's a bit more complex, as halium can
    # mount or extract some pieces to /var/lib/lxc/android/rootfs.
    # So have to exclude that folder from the duplication.
    datadir=${rootmnt}/userdata/$distro_name-data
    tell_kmsg "Preparing $datadir"

    if [ ! -e $datadir/.firstboot_done ] ; then
        tell_kmsg "First boot detected: binding /var and /home to a read-write copy"
        
        # Keep the computers adb was allowed for. Every install from the
        # recovery zip is a first boot (webos_deploy.sh removes .firstboot_done),
        # so /var is rebuilt and adb_keys went with it. adbd then refused the
        # computer, with no screen yet to ask on (SM-T113 round-46 and -47
        # reports).
        if [ -s $datadir/var/lib/adbd/adb_keys ]; then
            cp -p $datadir/var/lib/adbd/adb_keys /adb_keys.keep
        fi

        echo "var/lib/lxc/android" > /to_exclude.txt
        for dir in var home ; do
            rm -rf $datadir/$dir
            mkdir -p $datadir/$dir

            # Copy initial content to new location outside rootfs
            # Use 'tar' to be able to exclude /var/lib/lxc/android 
            tar -C ${rootmnt} -c -X /to_exclude.txt $dir | tar -x -C $datadir/
            # cp -ra ${rootmnt}/$dir/* $datadir/$dir
        done
        rm /to_exclude.txt
        if [ -e /adb_keys.keep ]; then
            mkdir -p $datadir/var/lib/adbd
            cp -p /adb_keys.keep $datadir/var/lib/adbd/adb_keys &&
                tell_kmsg "kept the adb keys of the previous install"
            rm -f /adb_keys.keep
        fi

        mkdir -p $datadir/userdata
        # Copy initial media to userdata
        cp -ra ${rootmnt}/media/internal/* $datadir/userdata/

        # setup cryptofs which is not a real cryptofs yet
        if [ -d $datadir/userdata/.cryptofs ] ; then
            rm -rf $datadir/userdata/.cryptofs
        fi
        mkdir -p $datadir/userdata/.cryptofs
        # Seed it, as /var, /home and /media/internal are above,
        # with what the image put there: it is bind-mounted over the rootfs's
        # /media/cryptofs below, which hides that. Without it Preware had no
        # feeds - org.webosports.service.ipkg writes its opkg feed configs into
        # /media/cryptofs/apps/etc/opkg at image build time, and getConfigs
        # returned [] (SM-T113 round-45 report, 29 Nov 2026).
        cp -a ${rootmnt}/media/cryptofs/. $datadir/userdata/.cryptofs/ ||
            tell_kmsg "WARNING: could not copy the image's /media/cryptofs to userdata"

        # We're done with our first boot actions
        touch $datadir/.firstboot_done
    fi

    # Bring-up: authorise a baked-in adb key on every boot, so a headless
    # device - no screen yet to approve a host on, which is where devmode asks -
    # is reachable over adb. /adb_keys.seed is installed into the initramfs only
    # for machines that ship one (meta-<vendor> bbappend); absent, this is a
    # no-op. Idempotent: a key is appended only when not already authorised.
    if [ -s /adb_keys.seed ]; then
        mkdir -p $datadir/var/lib/adbd
        while read -r seedkey; do
            [ -n "$seedkey" ] || continue
            if ! grep -qxF "$seedkey" $datadir/var/lib/adbd/adb_keys 2>/dev/null; then
                echo "$seedkey" >> $datadir/var/lib/adbd/adb_keys
                tell_kmsg "authorised a baked-in adb key (/adb_keys.seed)"
            fi
        done < /adb_keys.seed
    fi

    # before bind-mounting, keep a mount point to the original lxc-android copy
    mkdir -p $datadir/luneos-lxc-android
    mount -o bind ${rootmnt}/var/lib/lxc/android $datadir/luneos-lxc-android
    # this is also needed, in the scenario of a system-as-root mount
    mount --move ${rootmnt}/var/lib/lxc/android/rootfs $datadir/luneos-lxc-android/rootfs || true
    # point lxc android container to the read-only folder containing the configuration and the rootfs
    # NB: use a relative path, which will be valid both before and after chroot
    if [ ! -e $datadir/var/lib/lxc/android ]; then
        mkdir -p $datadir/var/lib/lxc
        ln -sf ../../../userdata/luneos-data/luneos-lxc-android $datadir/var/lib/lxc/android
    fi

    tell_kmsg "Bind-mount the directories"
    # bind-mount the directories to their correct place
    #
    # Then take setuid and device nodes away from them: nothing there needs
    # either, and a file planted in user data must not become a way to root.
    # A bind mount takes the source mount's flags, so this is a second, remount
    # step. The two-argument form, so that busybox mount does not look the
    # target up in /proc/mounts or fstab (busybox 1.37 util-linux/mount.c).
    for dir in var home ; do
        mount -o bind,rw $datadir/$dir ${rootmnt}/$dir
        mount -o remount,bind,rw,nosuid,nodev $datadir/$dir ${rootmnt}/$dir ||
            tell_kmsg "WARNING: /$dir stays without nosuid,nodev"
    done
}

# Put our own build of the vendor's modules where the vendor's own index files
# point, before anything is modprobed.
#
# This cannot be left to cpio ordering. The bootloader concatenates the
# vendor_boot ramdisk and then ours, and a later entry replaces an earlier one
# only at the SAME path - but the vendor keeps its modules in a real
# /lib/modules directory, while our rootfs is usrmerge, so ours are packaged at
# /usr/lib/modules. On top of that, our /lib -> usr/lib symlink cannot be
# created over the directory the vendor already made, so in the merged initramfs
# /lib/modules is theirs and /usr/lib/modules is ours: two different places, no
# override at all.
#
# Copy explicitly instead. It is a few MB in a tmpfs, it is logged, and it does
# not depend on archive order or symlink semantics.
#
# Why it matters here more than anywhere else: on bramble the modules in that
# ramdisk include ufs_qcom, ufshcd-core and ufshcd-pltfrm. Load the vendor's
# binaries against our kernel and there is no storage, no rootfs and no boot -
# so this is the difference between a device that starts and one that does not.
stage_our_kernel_modules() {
    ours=/usr/lib/modules
    theirs=/lib/modules

    # nothing of ours, or nowhere to put it
    [ -d "$ours" ] || return 0
    [ "$(readlink -f "$ours")" = "$(readlink -f "$theirs")" ] && return 0
    [ -d "$theirs" ] || return 0

    n=0
    for ko in "$ours"/*.ko; do
        [ -e "$ko" ] || continue
        cp -f "$ko" "$theirs/$(basename "$ko")" 2>/dev/null && n=$((n+1))
    done
    if [ "$n" -gt 0 ]; then
        tell_kmsg "initrd: installed $n of our own kernel modules over the vendor's"
    else
        tell_kmsg "initrd: WARNING: found $ours but copied no modules from it"
    fi
}

# Binary fixes to vendor modules the initramfs itself loads, each tied to one
# exact build by sha256: an unknown build is left alone, and a patched file
# is used only if it comes out as the expected sha256.
#
# mali_kbase, Pixel 6a (bluejay) Android 12 SD2A.220601.002.B1, from vendor_boot:
# gpu_dvfs_kctx_init() looks the calling process up by its tgid with
# find_get_pid() + get_pid_task() and uses the task without a NULL check. In the
# LXC container's PID namespace the lookup fails, so the first GPU client
# (android.hardware.* in the container) oopses the kernel at
# gpu_dvfs_kctx_init+0x48 - seen on the phone 31 s into the boot. Load PID 1
# instead (ldr w0,[x8] -> mov w0,#1, .text 0x60f10, file offset 0x61f10): that
# is the container's init, which always exists. The same fix as the bluejay
# Android 16 port's (achunt2143), at this build's offset. On Android 16 the
# driver comes from vendor_dlkm, not from here, so this does not apply to it.
#
# mali_kbase, Pixel 9 (tokay) Android 16 BP3A.251105.015, from
# vendor_kernel_boot: the same function in Google's zumapro build, the same
# unchecked task from get_pid_task() and the same fix, ldr w0,[x9] -> mov w0,#1
# at gpu_dvfs_kctx_init+0x34 (.text 0x6aed4, file offset 0xa825c). Here the
# driver is in vendor_kernel_boot only, not in vendor_dlkm, so the initramfs is
# the one place to patch it. Read from the factory image; not yet seen oopsing
# on a Pixel 9.
#
# Fields: file, sha256 before, file offset, 4 bytes (octal), sha256 after.
VENDOR_MODULE_PATCHES="
mali_kbase.ko e7197872d06a1d0ddcf155ecca0704977f1ea6db73f76c76444e865005b338c1 401168 \040\000\200\122 a82e769772fe09a27448677633f490e0264201381bdcc71754d678477859db7e
mali_kbase.ko 764e5238af0fc61322cf7ee0151c0ffd5ee5c6bbc2bac4bbe0a009ecaf5b6b45 688732 \040\000\200\122 e2f846ecea2ad9dfcc6b49cce49d9f72a02cacf4a11b40d82792f5d37ab252c1
"
patch_known_vendor_modules() {
    echo "$VENDOR_MODULE_PATCHES" | while read -r _pf _pbefore _poff _pbytes _pafter; do
        [ -n "$_pf" ] || continue
        _pko=/lib/modules/$_pf
        [ -f "$_pko" ] || continue
        [ "$(sha256sum "$_pko" | cut -d' ' -f1)" = "$_pbefore" ] || continue
        # shellcheck disable=SC2059 # the field is the octal escapes to write
        cp "$_pko" "$_pko.patching" &&
            printf "$_pbytes" | dd of="$_pko.patching" bs=1 seek="$_poff" conv=notrunc 2>/dev/null
        if [ "$(sha256sum "$_pko.patching" 2>/dev/null | cut -d' ' -f1)" = "$_pafter" ]; then
            mv -f "$_pko.patching" "$_pko"
            tell_kmsg "initrd: patched $_pf (known build, see VENDOR_MODULE_PATCHES)"
        else
            rm -f "$_pko.patching"
            tell_kmsg "initrd: WARNING: patching $_pf gave an unexpected result, left as shipped"
        fi
    done
}

load_kernel_modules() {
    # GKI devices ship the early kernel modules at /lib/modules in a vendor
    # ramdisk the bootloader merges before this one (a vendor_boot "dlkm"
    # fragment on A12-launch devices, the separate vendor_kernel_boot
    # partition on A13-launch ones). The stock first-stage init we replaced
    # normally insmods them; without this, storage (UFS on Tensor) never
    # appears and mountroot panics.
    [ -f /lib/modules/modules.load ] || return 0
    # ours over theirs first - the list and the dependency data stay the
    # vendor's, only the binaries become ours
    stage_our_kernel_modules
    patch_known_vendor_modules
    tell_kmsg "initrd: loading $(wc -l < /lib/modules/modules.load) vendor kernel modules"
    # The kernel does NOT apply "module.param=" cmdline options to loadable
    # modules - modprobe does, by parsing /proc/cmdline and passing them to
    # the load call ('-' and '_' are equivalent in the module name). Stock
    # libmodprobe does the same. Without this, ufs_pixel_fips140.fips_*_lba
    # arrive as 0 (FMP self-test panic) and exynos_drm.panel_name is lost.
    read -r CMDLINE < /proc/cmdline
    module_cmdline_args() {
        n="${1%.ko}"
        n2=$(echo "$n" | tr '_-' '-_')
        args=""
        for tok in $CMDLINE; do
            case "$tok" in
                "$n".*=*|"$n2".*=*) args="$args ${tok#*.}";;
            esac
        done
        echo "$args"
    }
    # modules.load is a LIST, not an order: stock init hands it to libmodprobe,
    # which resolves /lib/modules/modules.dep (and modules.softdep) for every
    # entry. Taking it as an order is wrong on every Tensor device measured --
    # bluejay 335 and panther 332 hard-dependency pairs are listed backwards
    # (clk_exynos_gs 29 lines before the cmupmucal that exports cal_clk_*) --
    # plus ~15 softdep "pre" edges that no symbol dependency implies, which a
    # retry loop can never fix because insmod succeeds anyway (exynos-drm
    # before phy-exynos-mipi). So resolve the order first, the way modprobe
    # does. Each modules.dep line carries the module's full dependency closure,
    # nearest first and deepest last, and is itself correctly ordered (checked
    # per build by tools/module-order.py), so emitting a line reversed, then
    # the module's softdep "pre" entries, then the module, is a valid order.
    if [ -f /lib/modules/modules.dep ]; then
        awk -v S=/lib/modules/modules.softdep '
        BEGIN {
            if (S != "") {
                while ((getline l < S) > 0) {
                    n = split(l, f, /[ \t]+/)
                    if (n < 3 || f[1] != "softdep") continue
                    k = f[2]; gsub(/-/, "_", k); which = ""
                    for (i = 3; i <= n; i++) {
                        if (f[i] == "pre:") { which = "pre"; continue }
                        if (f[i] == "post:") { which = "post"; continue }
                        x = f[i]; gsub(/-/, "_", x)
                        if (which == "pre") pre[k] = pre[k] x " "
                        else if (which == "post") post[k] = post[k] x " "
                    }
                }
                close(S)
            }
        }
        FNR == NR {
            key = $1; sub(/:$/, "", key); sub(/.*\//, "", key)
            nd[key] = NF - 1
            for (i = 2; i <= NF; i++) { d = $i; sub(/.*\//, "", d); dep[key, i - 1] = d }
            nk = key; gsub(/-/, "_", nk); sub(/\.ko$/, "", nk); byname[nk] = key
            next
        }
        { emit($1) }
        function emit(m,   i, d, k, n, a) {
            if (m == "" || (m in seen)) return
            seen[m] = 1
            for (i = nd[m]; i >= 1; i--) { d = dep[m, i]; if (!(d in done)) emit(d) }
            k = m; gsub(/-/, "_", k); sub(/\.ko$/, "", k)
            if (k in pre) { n = split(pre[k], a, " ")
                for (i = 1; i <= n; i++)
                    if (a[i] != "" && (a[i] in byname) && !(byname[a[i]] in done)) emit(byname[a[i]]) }
            if (!(m in done)) { done[m] = 1; print m }
            if (k in post) { n = split(post[k], a, " ")
                for (i = 1; i <= n; i++)
                    if (a[i] != "" && (a[i] in byname) && !(byname[a[i]] in done)) emit(byname[a[i]]) }
        }' /lib/modules/modules.dep /lib/modules/modules.load > /mods.todo
        tell_kmsg "initrd: resolved dependency order for $(wc -l < /mods.todo) modules"
    fi
    if [ ! -s /mods.todo ]; then
        tell_kmsg "initrd: WARNING: no usable modules.dep, using modules.load order"
        cp /lib/modules/modules.load /mods.todo
    fi
    # One pass should now be enough; the retry loop stays as a safety net for
    # anything whose dependency ships elsewhere (vendor_dlkm, loaded later).
    pass=0
    while [ -s /mods.todo ]; do
        pass=$((pass+1))
        : > /mods.next
        while read -r m; do
            insmod "/lib/modules/$m" $(module_cmdline_args "$m") 2>/dev/null || echo "$m" >> /mods.next
        done < /mods.todo
        left=$(wc -l < /mods.next)
        todo=$(wc -l < /mods.todo)
        tell_kmsg "initrd: module pass $pass: loaded $((todo-left)) of $todo"
        [ "$left" -eq "$todo" ] && break
        mv /mods.next /mods.todo
    done
    [ -s /mods.todo ] && tell_kmsg "initrd: WARNING: modules not loaded: $(tr '\n' ' ' < /mods.todo)"
    rm -f /mods.todo /mods.next
    # storage probes asynchronously; wait up to 10s for a userdata partition
    i=0
    while [ $i -lt 50 ]; do
        for blk in /sys/class/block/*; do
            pn=$(sed -n 's/^PARTNAME=//p' "$blk/uevent" 2>/dev/null)
            case "$pn" in userdata*)
                tell_kmsg "userdata partition appeared: $(basename $blk)"
                return 0;;
            esac
        done
        i=$((i+1))
        usleep 200000
    done
    tell_kmsg "WARNING: no userdata partition appeared after module load"
}

quiet="n"

# "initrd_probe_mount" - does a block-backed mount work, and does it still work
# after everything this script does before mountroot?
#
# athena returns ENOENT from mount(2) for every block-backed filesystem while
# tmpfs mounts fine, raw block I/O works and fsck/resize2fs read the same
# partition happily. Two explanations survive: the kernel, or something this
# init does to the environment between devtmpfs coming up and mountroot running.
# Nothing between those two points had ever been tested.
#
# Probes the SAME partition at two points and reports both, so one boot decides:
#
#   EARLY ok, LATE fail  -> this script breaks it; bisect the steps between
#   EARLY fail           -> nothing here matters; it is the kernel or the
#                           environment we were handed
#   both ok              -> the failure is inside mountroot's own logic
#
# Usage: add "initrd_probe_mount=/dev/mmcblk0p77" to the kernel cmdline.
probe_mount() {
    _pm_dev=$(sed -n 's/.*initrd_probe_mount=\([^ ]*\).*/\1/p' /proc/cmdline 2>/dev/null)
    [ -n "$_pm_dev" ] || return 0
    _pm_when="$1"
    mkdir -p /probe_mnt 2>/dev/null
    # control: a virtual fs, to prove mount(2) itself is reachable at this point
    if mount -t tmpfs none /probe_mnt 2>/dev/null; then
        umount /probe_mnt 2>/dev/null
        _pm_tmpfs=ok
    else
        _pm_tmpfs=FAIL
    fi
    _pm_err=$(mount -t ext4 -o ro "$_pm_dev" /probe_mnt 2>&1)
    _pm_rc=$?
    if [ $_pm_rc -eq 0 ]; then
        tell_kmsg "probe_mount[$_pm_when]: tmpfs=$_pm_tmpfs ext4=ok ($_pm_dev)"
        umount /probe_mnt 2>/dev/null
    else
        tell_kmsg "probe_mount[$_pm_when]: tmpfs=$_pm_tmpfs ext4=FAIL rc=$_pm_rc [$_pm_err]"
    fi
    rmdir /probe_mnt 2>/dev/null
}

mkdir -m 0755 /rfs
rootmnt=/rfs

mkdir -m 0755 /proc
mount -t proc proc /proc

# Recovery kept in the vendor ramdisk (GKI devices, GKI_BOOTIMG = "1")
#
# On a GKI device recovery is not a partition of its own. Stock Android puts
# its resources - /system/bin/recovery, init.recovery.<hw>.rc, res/, minadbd,
# fastbootd, the recovery HALs - into vendor_boot's ramdisk, and the bootloader
# unpacks that ramdisk first and the generic one (init_boot, or boot on an
# Android 12 launch device) on top of it. Android's first-stage init, from the
# generic ramdisk, then chooses: a normal boot carries
# androidboot.force_normal_boot=1 - in /proc/bootconfig from Android 12, on the
# kernel cmdline before - and a recovery boot leaves it out. With the flag
# missing and /system/bin/recovery present, init stays in the ramdisk and starts
# recovery.
#
# LuneOS replaces the generic ramdisk with this one and leaves vendor_boot
# stock, so the vendor's recovery is in our root on every boot, but the init
# that would start it is gone: the recovery key combination booted LuneOS. So
# make Android's decision here and hand over to the vendor's /system/bin/init,
# which runs as first stage as well.
#
# It cannot misfire on a normal boot. Where the vendor ramdisk carries recovery,
# stock Android relies on the same flag, so the bootloader always sets it on a
# normal boot. Elsewhere there is no /system/bin/recovery in our root: on a
# non-GKI device this ramdisk is the whole ramdisk, an Android 11 device keeps
# recovery in boot's ramdisk (which ours replaced), and an Android 9 device
# keeps it in /recovery (the skip_initramfs check further down).
#
# A kernel without CONFIG_BOOT_CONFIG has no /proc/bootconfig, and then a flag
# passed there would look missing. So the bootloader's androidboot values have
# to be visible at all - in bootconfig or on the cmdline - before their absence
# counts; otherwise this boots LuneOS, as it did before.
#
# Tested on the BraX3 (MT6835, iodeOS vendor_boot): Volume Up + Power starts
# iodeOS recovery, whose "Reboot system now" boots LuneOS again. Getting there
# from LuneOS does not work yet: its bootloader ignores both boot-recovery in
# misc and the kernel's reboot reason.
android_recovery_requested() {
    [ -x /system/bin/recovery ] && [ -x /system/bin/init ] || return 1
    grep -qw skip_initramfs /proc/cmdline && return 1
    grep -qw androidboot.force_normal_boot=1 /proc/cmdline && return 1
    grep -q '^androidboot.force_normal_boot = "1"' /proc/bootconfig 2>/dev/null && return 1
    grep -q '^androidboot\.' /proc/bootconfig 2>/dev/null || grep -q 'androidboot\.' /proc/cmdline
}

if android_recovery_requested; then
    mkdir -p /dev
    if mount -t devtmpfs devtmpfs /dev 2>/dev/null; then
        echo "initrd: no androidboot.force_normal_boot, starting the vendor's recovery" > /dev/kmsg
        umount /dev
    fi
    umount /proc
    # Android's first-stage init mounts over these and expects them to exist.
    mkdir -p /second_stage_resources /debug_ramdisk /metadata
    # Our ramdisk is unpacked over the vendor's and replaced some of its
    # entries. Put Android's back: with our /etc directory in place of its link
    # to /system/etc, init finds neither recovery.fstab nor cgroups.json, cannot
    # start ueventd, and reboots after its fourth try. Recovery takes over the
    # whole ramdisk, so nothing of ours is needed past the exec. /bin goes last:
    # the commands before it come from our /bin.
    # shellcheck disable=SC2114 # our initramfs /etc, replaced on purpose
    rm -rf /etc && ln -s /system/etc /etc
    [ -e /system/bin/toolbox ] && ln -sf toolbox /system/bin/modprobe
    ln -sfn /system/bin /bin
    exec /system/bin/init
fi

mkdir -m 0755 /sys
mount -t sysfs sys /sys
mkdir -p /dev

setup_devtmpfs ""

# A device that names its log partition (initrd_log_part=) has its storage
# built into the kernel, so recording can start here, before anything below
# gets a chance to hang or panic. The usual call after mdev covers the rest.
grep -q initrd_log_part= /proc/cmdline 2>/dev/null && start_progress_dumper

probe_mount early

# Check whether we need to boot recovery
cat /proc/cmdline | grep skip_initramfs
if [ $? -eq 1 ] && [ -f /recovery/init ] ; then
    echo "skip_initramfs not found in cmdline. Booting into recovery." > /dev/kmsg

    # mount --bind trick doesn't seem to work with switch_root, using tmpfs
    mount -t tmpfs -o size=100M tmpfs ${rootmnt}
    cp -rf /recovery/* ${rootmnt}/
    exec switch_root ${rootmnt} /init "$@"
fi

echo "======= LuneOS/Halium ===========" > /dev/kmsg

# "initrd_heartbeat" - answer ONE question with no console, no USB and no
# working expdb: does our init run at all?
#
# If it does, exiting panics the kernel; CONFIG_PANIC_TIMEOUT=-1 reboots
# immediately; the device therefore loops boot->panic->boot every few seconds,
# and MediaTek's preloader enumerates on each pass. So a REPEATING 0e8d:2000 on
# the host's lsusb means "init runs"; a single one followed by silence means it
# does not. No log required, which is the point - on this device every other
# channel depends on something that may itself be broken.
#
# Diagnostic only, gated on the cmdline.
if grep -q initrd_heartbeat /proc/cmdline 2>/dev/null; then
    tell_kmsg "HEARTBEAT: init is running; exiting to panic so the host sees a reboot loop"
    exit 1
fi

# "initrd_probe_udc" - a one-bit answer over the only channel this device has.
#
# Nothing else works here: no UART, an E Ink panel that holds its last image, no
# USB gadget (that is what we are testing), and expdb turns out to be written
# only by the hardware-watchdog path, not by a kernel panic - so it has been
# frozen on one old record all night.
#
# What DOES work: exiting init panics the kernel, CONFIG_PANIC_TIMEOUT=-1
# reboots immediately, and the preloader enumerates on every pass. So a
# repeating 0e8d:2000 on the host is an observable "true", and a single
# appearance followed by silence is "false". Crude, but it is a measurement
# rather than an inference, which is more than anything else here has offered.
#
#   REBOOT LOOP  -> a real (non-dummy) UDC exists after the tcpc chain loaded
#   ONE, SILENCE -> it does not, and the gadget can never bind
# "initrd_report_code" - a MULTI-bit channel on a device that has none.
#
# One bit per flash (reboot-loop = true) is correct but far too slow. The same
# trick carries a number: sleep N seconds before exiting, and the interval
# between preloader appearances on the host becomes N + boot time (~12 s here,
# measured). So the host reads a status code off lsusb timing alone - no
# console, no gadget, no expdb.
#
#   code 5  : musb_hdrc.ko absent or insmod failed
#   code 15 : musb loaded, still no UDC
#   code 25 : a real UDC exists
#   code 35 : UDC exists AND the gadget bound to it
# "initrd_log_to_part" - write the kernel log to an UNUSED partition so it can
# be read back over the preloader with mtkclient.
#
# This device has no other channel. No UART; no USB gadget (nothing in the
# vendor module set creates a UDC - measured); fbcon is impossible because
# MediaTek's mtk_drm_fbdev.c does not build and the stock mediatek-drm.ko has no
# fbdev anyway; and expdb is only written by the hardware-watchdog path, so a
# kernel panic leaves no record. That left one bit per flash cycle, which cannot
# debug a boot.
#
# init_boot_a is 8 MiB and genuinely unused on this device - the MT6789 scatter
# declares it "file_name: NONE, is_download: false" and the factory image ships
# no init_boot.img - so writing there destroys nothing and is undone by any
# future firmware flash. Afterwards:
#
#   mtk r init_boot_a log.bin && strings log.bin | head -200
#
# Requires storage to be up, which is itself informative: if the log appears at
# all, the storage modules loaded.
# "initrd_probe_modules" - the assumption this whole port rests on, finally
# tested: is /lib/modules actually there?
#
# load_kernel_modules() opens with
#     [ -f /lib/modules/modules.load ] || return 0
# so if the bootloader does NOT concatenate vendor_boot's ramdisk under ours,
# every module silently fails to load - no storage, no USB, no watchdog - and
# the function reports nothing at all. Every "storage does not come up" result
# so far is equally consistent with that.
#
#   REBOOT LOOP  -> /lib/modules/modules.load exists (concatenation works)
#   NO LOOP      -> it does not, and nothing was ever going to load
# "initrd_count_loaded" - report how many modules actually loaded, as a reboot
# interval. /lib/modules is confirmed present (see initrd_probe_modules), so if
# storage still does not come up the question is how many of them take.
#
# Encoding: sleep (loaded / 10) seconds before exiting, so the host sees
# interval = 12s baseline + N/10. 180 modules all loading -> ~30s; none -> ~12s.
if grep -q initrd_count_loaded /proc/cmdline 2>/dev/null; then
    load_usb_prereq_modules
    load_kernel_modules
    loaded=$(lsmod 2>/dev/null | wc -l)
    blocks=$(ls /sys/class/block 2>/dev/null | wc -l)
    named=$(for b in /sys/class/block/*; do sed -n 's/^PARTNAME=//p' "$b/uevent" 2>/dev/null; done | grep -c .)
    tell_kmsg "COUNT: loaded=$loaded blocks=$blocks named=$named"

    # Report BLOCK DEVICES now, not module count - we know ~all modules load.
    # The open question is whether storage produced any block devices at all,
    # or whether it did and the PARTNAME lookup is what failed.
    #
    #   ~12s baseline + blocks seconds
    #     no extra      -> zero block devices; UFS/MMC never probed
    #     +5..+80       -> that many block devices exist, so the partition
    #                      search (PARTNAME in sysfs uevent) is the broken part
    sleep $blocks
    exit 1
fi

if grep -q initrd_probe_modules /proc/cmdline 2>/dev/null; then
    n=$(ls /lib/modules/*.ko 2>/dev/null | wc -l)
    tell_kmsg "PROBEMOD: /lib/modules has $n .ko; modules.load $([ -f /lib/modules/modules.load ] && echo present || echo ABSENT)"
    if [ -f /lib/modules/modules.load ]; then
        exit 1
    fi
    while :; do sleep 3600; done
fi

if grep -q initrd_log_to_part /proc/cmdline 2>/dev/null; then
    # Use the REAL loader, not a naive walk of modules.load.
    #
    # modules.load is a list, not an order - load_kernel_modules() resolves
    # modules.dep and softdep the way libmodprobe does, because taking the file
    # as an order is measurably wrong (335 hard-dependency pairs listed backwards
    # on bluejay). An earlier version of this probe insmod'd straight down the
    # file and reported "storage did not come up", which was an artefact of the
    # wrong order rather than a fact about the device.
    tell_kmsg "LOGPART: loading modules (dependency-resolved) so storage exists"
    load_usb_prereq_modules
    load_kernel_modules
    tell_kmsg "LOGPART: udc=[$(ls /sys/class/udc 2>/dev/null | tr '\n' ' ')]"
    tell_kmsg "LOGPART: modules=$(lsmod 2>/dev/null | wc -l) blocks=[$(ls /sys/class/block 2>/dev/null | tr '\n' ' ')]"

    # Find init_boot on this slot by PARTNAME, the same way mountroot does.
    # Match init_boot on ANY slot rather than composing the name from
    # androidboot.slot_suffix.
    #
    # The earlier version searched for "init_boot$slot", which silently becomes
    # plain "init_boot" whenever slot_suffix is missing from /proc/cmdline - and
    # that partition does not exist, the real ones being init_boot_a/_b. It then
    # reported "storage did not come up", which was wrong and cost hours: there
    # are ~94 block devices, measured. Storage was never the problem.
    target=""
    for blk in /sys/class/block/*; do
        pn=$(sed -n 's/^PARTNAME=//p' "$blk/uevent" 2>/dev/null)
        case "$pn" in
            init_boot*)
                # Make the device node ourselves from sysfs major:minor.
                #
                # /dev has NO block nodes here: start_mdev() runs after the
                # debug branch, so nothing has populated them. An earlier
                # version just used /dev/<name>, dd wrote to a path that did not
                # exist, and both init_boot partitions read back as all zeros -
                # while the success signal still fired, because `target` was
                # non-empty. A false positive that looked exactly like a false
                # negative.
                devnum=$(cat "$blk/dev" 2>/dev/null)   # e.g. "8:33"
                maj=${devnum%%:*}
                min=${devnum##*:}
                target=/dev/logpart
                rm -f "$target"
                if mknod "$target" b "$maj" "$min" 2>/dev/null; then
                    tell_kmsg "LOGPART: $pn is $devnum -> $target"
                else
                    tell_kmsg "LOGPART: mknod failed for $pn ($devnum)"
                    target=""
                fi
                break ;;
        esac
    done

    # Two channels at once, because neither alone has been enough:
    #
    #   reboot loop observed  -> the write happened; go read init_boot_a
    #   no loop, device idle  -> storage never came up, nothing was written
    #
    # The one-bit signal is what tells us WHICH, since the explanatory kmsg line
    # would itself be unreadable if storage is down.
    if [ -n "$target" ]; then
        tell_kmsg "LOGPART: writing to $target"
        sleep 2
        # Write STRAIGHT to the block device. The previous version staged into
        # /tmp_log and dd'd it across; the partition came back all zeros, which
        # means the temp file was empty (or dd never ran) - and a marker is the
        # only way to tell that apart from "the write failed". Shell redirection
        # to a block device needs no temp file and no dd.
        {
            echo "=== LUNEOS INITRAMFS LOG ==="
            echo "cmdline: $(cat /proc/cmdline 2>/dev/null)"
            echo "udc: [$(ls /sys/class/udc 2>/dev/null | tr '\n' ' ')]"
            echo "modules loaded: $(lsmod 2>/dev/null | wc -l)"
            echo "block devices: $(ls /sys/class/block 2>/dev/null | wc -l)"
            echo "--- partnames ---"
            for b in /sys/class/block/*; do
                sed -n 's/^PARTNAME=/  /p' "$b/uevent" 2>/dev/null
            done
            echo "--- usb role controls ---"
            # musb-hdrc came up as a HOST ("new USB bus registered, assigned bus
            # number 2"). In dual-role it still shows in /sys/class/udc, but a
            # gadget bind against a host-mode controller fails with exactly the
            # "No such device" we see. So find the role switch.
            echo "proc/mtk_usb: [$(ls /proc/mtk_usb 2>/dev/null | tr '\n' ' ')]"
            for f in /proc/mtk_usb/*; do
                [ -f "$f" ] && echo "  $f = [$(cat "$f" 2>/dev/null | head -1)]"
            done
            mount -t debugfs none /sys/kernel/debug 2>/dev/null
            echo "musb debugfs: [$(ls /sys/kernel/debug/musb-hdrc 2>/dev/null | tr '\n' ' ')]"
            echo "musb mode: [$(cat /sys/kernel/debug/musb-hdrc/mode 2>/dev/null)]"
            echo "udc dir: [$(ls /sys/class/udc 2>/dev/null | tr '\n' ' ')]"
            for u in /sys/class/udc/*; do
                echo "  $(basename $u): state=[$(cat $u/state 2>/dev/null)] func=[$(cat $u/function 2>/dev/null)] soft=[$(cat $u/soft_connect 2>/dev/null)]"
            done
            echo "otg/role files:"
            find /sys/devices -maxdepth 6 \( -name "mode" -o -name "role" -o -name "otg_mode" -o -name "cmode" \) -path "*usb*" 2>/dev/null | head -10
            echo "--- usb gadget attempt ---"
            mkdir -p /config 2>/dev/null
            mount -t configfs none /config 2>/dev/null
            echo "configfs mounted: $(mountpoint -q /config && echo yes || echo no)"
            echo "gadget dir exists: $([ -d /config/usb_gadget ] && echo yes || echo no)"
            echo "android_usb exists: $([ -d /sys/class/android_usb/android0 ] && echo yes || echo no)"
            echo "udc BEFORE setup: [$(ls /sys/class/udc 2>/dev/null | grep -v dummy | head -1)]"
            # Try binding BEFORE any function exists. If this works, creating
            # functions is what breaks the controller; if it fails the same way,
            # the UDC is unusable from the start and the problem is upstream.
            mkdir -p /config 2>/dev/null; mount -t configfs none /config 2>/dev/null
            mkdir -p $GADGET_DIR/early 2>/dev/null
            early_udc=$(first_real_udc)
            echo "early bind udc=[$early_udc]"
            echo "$early_udc" > $GADGET_DIR/early/UDC 2>/tmp_e
            echo "early bind rc=$? err=[$(cat /tmp_e 2>/dev/null)]"
            echo "udc AFTER early bind: [$(ls /sys/class/udc 2>/dev/null | grep -v dummy | head -1)]"
            echo "" > $GADGET_DIR/early/UDC 2>/dev/null
            rmdir $GADGET_DIR/early 2>/dev/null

            usb_setup_configfs "logprobe" 2>&1
            echo "udc AFTER usb_setup_configfs: [$(ls /sys/class/udc 2>/dev/null | grep -v dummy | head -1)]"
            echo "after setup, g1 exists: $([ -d /config/usb_gadget/g1 ] && echo yes || echo no)"
            echo "functions: [$(ls /config/usb_gadget/g1/functions 2>/dev/null | tr '\n' ' ')]"
            echo "configs c.1: [$(ls /config/usb_gadget/g1/configs/c.1 2>/dev/null | tr '\n' ' ')]"
            real_udc=$(first_real_udc)
            echo "real udc: [$real_udc]"
            echo "$real_udc" > /config/usb_gadget/g1/UDC 2>/tmp_err
            echo "UDC write rc=$? err=[$(cat /tmp_err 2>/dev/null)]"
            echo "UDC now reads: [$(cat /config/usb_gadget/g1/UDC 2>/dev/null)]"
            echo "--- lsmod ---"
            lsmod 2>/dev/null
            echo "--- dmesg ---"
            dmesg 2>/dev/null
            echo "=== END ==="
        } > "$target" 2>/dev/null
        sync
        sleep 2
        tell_kmsg "LOGPART: written, exiting to signal success via reboot loop"
        exit 1
    fi
    tell_kmsg "LOGPART: no init_boot partition - storage did not come up; halting"
    while :; do sleep 3600; done
fi

if grep -q initrd_report_code /proc/cmdline 2>/dev/null; then
    code=5
    if [ -f /lib/modules/musb_hdrc.ko ]; then
        insmod /lib/modules/musb_main.ko 2>/dev/null
        if insmod /lib/modules/musb_hdrc.ko 2>/dev/null; then
            code=15
        fi
    fi
    load_usb_prereq_modules
    have_real_udc && code=25
    tell_kmsg "CODE: reporting $code via reboot interval"
    sleep $code
    exit 1
fi

if grep -q initrd_probe_udc /proc/cmdline 2>/dev/null; then
    load_usb_prereq_modules
    probe_udc=$(first_real_udc)
    if [ -n "$probe_udc" ]; then
        tell_kmsg "PROBE: UDC present ($probe_udc) - exiting to signal TRUE via reboot loop"
        exit 1
    fi
    tell_kmsg "PROBE: no UDC - sleeping forever to signal FALSE (no reboot loop)"
    while :; do sleep 3600; done
fi

# Check wether we need to start adbd for interactive debugging. Only in a
# build with the debug shell (see panic): without it, panic would just reboot,
# over and over, so the flag is ignored instead.
if grep -q enable_adb /proc/cmdline; then
    # shellcheck disable=SC2154 # set in /distro.conf
    if [ "$initramfs_debug_shell" = "1" ]; then
        panic "Initramfs Debug Mode"
    fi
    tell_kmsg "initrd: enable_adb ignored, no debug shell in this build (INITRAMFS_DEBUG_SHELL)"
fi

mirror_trusty_log() {
    # Trusty is a separate secure OS on Pixels (and other TEE-using devices).
    # When its own apps assert, it takes the kernel down with it, and its
    # explanation lives only in /dev/trusty-log0 - which nothing reads once
    # Android's init has been replaced by this one. Mirroring it into kmsg puts
    # it in pstore, so it survives the reboot and can be read back from
    # /sys/fs/pstore/console-ramoops-0 - the only way to see a Trusty panic
    # reason on a device with no serial console.
    #
    # Guarded on the node, so it is a no-op everywhere else. Costs one
    # background reader that exits when the initramfs does.
    [ -c /dev/trusty-log0 ] || return 0
    tell_kmsg "initrd: mirroring /dev/trusty-log0 to kmsg"
    (while read -r l; do echo "trusty: $l" > /dev/kmsg; done < /dev/trusty-log0) &
}

# Load override modules before the vendor's, so ours win.
#
# Some vendor prebuilt modules have to be replaced rather than supplemented:
# the driver we need to change ships as a .ko built against the vendor's own
# kernel, so patching our source does nothing - the vendor's binary is what
# loads. insmod refuses a second copy of an already-loaded module, so the only
# lever is to get ours in first.
#
# On the MP01 this is pinctrl-mtk-v2.ko. The SoC pin table has 222 pins while
# the DT's gpio-ranges maps 188, so GPIO 188 - rt5133's HWEN - has no pinctrl
# range and its request returns -517 forever. That stalls rt5133, its LDOs,
# then gpufreq, ged and finally mali, so the device never gets /dev/mali0 and
# the compositor cannot create a GPU context. Our build of the same module
# carries a gpiochip_add_pin_range() call covering the whole chip.
#
# Anything dropped in /override/modules is loaded here, in plain filename
# order, before the vendor set. Failures are not fatal: a module that will not
# insert leaves the vendor's copy to load normally a moment later, which is the
# same behaviour as not shipping an override at all.
load_override_modules() {
    [ -d /override/modules ] || return 0
    for _m in /override/modules/*.ko; do
        [ -e "$_m" ] || continue
        if insmod "$_m" 2>/dev/null; then
            tell_kmsg "initrd: override: loaded ${_m##*/}"
        else
            tell_kmsg "initrd: override: FAILED ${_m##*/} (vendor copy will load instead)"
        fi
    done
}

# Replace vendor modules with our own builds of the same name.
#
# Different from load_override_modules() below, and needed because that
# mechanism cannot carry a module with real dependencies: overrides are inserted
# *before* the vendor set, so anything importing vendor symbols (mediatek-drm
# imports 487 of them) fails to insmod and the vendor copy loads anyway.
#
# Replacing the file instead lets load_kernel_modules() insert ours in the
# correct dependency order. It has to be a copy rather than a cpio layering
# trick: the bootloader concatenates the vendor_boot ramdisk and ours, and while
# later archives do win, the vendor ships a real /lib/modules directory whereas
# this rootfs has /lib as a symlink to usr/lib - so our files land in
# /usr/lib/modules and never appear at the path the vendor set is loaded from.
#
# Recipes install replacements to ${nonarch_base_libdir}/modules, i.e.
# /usr/lib/modules here. On the MP01 that is mediatek-drm.ko, patched to create
# the standard DRM plane properties the vendor hwcomposer needs.
replace_vendor_modules() {
    [ -d /usr/lib/modules ] || return 0
    [ -d /lib/modules ] || return 0
    for _m in /usr/lib/modules/*.ko; do
        [ -e "$_m" ] || continue
        _n=${_m##*/}
        [ -e "/lib/modules/$_n" ] || continue
        if cp "$_m" "/lib/modules/$_n" 2>/dev/null; then
            tell_kmsg "initrd: replaced vendor module $_n with ours"
        else
            tell_kmsg "initrd: FAILED to replace vendor module $_n"
        fi
    done
}

echo "Replacing vendor modules" > /dev/kmsg
replace_vendor_modules

echo "Loading override modules" > /dev/kmsg
load_override_modules

# Take the backlight/frontlight down to a sane level as soon as its driver is
# there, instead of leaving whatever the bootloader and the driver's probe chose
# until the UI's display manager takes over some 15 seconds later.
#
# On the MP01 lk lights the frontlight at full for the boot logo, and leds_mtk
# then probes at 32 of 80 and stays there until LunaDisplayManager sets the
# user's level - bright enough to be unpleasant in a dark room. Opt-in per
# machine: set boot_backlight_node and boot_backlight_level in machine.conf.
set_boot_backlight() {
    [ -n "$boot_backlight_node" ] && [ -n "$boot_backlight_level" ] || return 0
    # The LED driver can still be finishing its probe; give it a second.
    _i=0
    while [ ! -w "$boot_backlight_node" ] && [ $_i -lt 10 ]; do
        usleep 100000
        _i=$((_i+1))
    done
    if echo "$boot_backlight_level" > "$boot_backlight_node" 2>/dev/null; then
        tell_kmsg "initrd: backlight set to $boot_backlight_level via $boot_backlight_node"
    else
        tell_kmsg "initrd: could not set backlight via $boot_backlight_node"
    fi
}

echo "Loading kernel modules" > /dev/kmsg
load_kernel_modules
set_boot_backlight
mirror_trusty_log

echo "Starting mdev" > /dev/kmsg
start_mdev

# mountroot() searches /dev by partition NAME; mdev only makes kernel names.
create_partition_links

# Start recording to a spare partition as early as storage allows - here, which
# is the first point where block devices are guaranteed to exist. Everything
# after this line is on the record even if it hangs rather than panics. No-op
# without initrd_log_fail on the cmdline.
start_progress_dumper
stage "storage up, entering pre-mountroot setup"

# Off-mode charging: a charger plugged into a powered-off device.
#
# The bootloader then starts the kernel in charger mode (androidboot.mode=
# charger on the cmdline or in /proc/bootconfig, or a vendor variant - the
# list is in luneos-charger's detect.c). Halium's script used to answer that by
# switching root to the Android image's own init for its charger UI, which a
# LuneOS image cannot run: athena (BlackBerry KEY2) sat on the bootloader logo
# for as long as it was plugged in. 0005-halium-leave-charger-mode-boots-to-
# the-distro.patch stops that, and the decision is made here instead.
#
# machine.conf can set:
#   charger_mode     "screen" (default)  luneos-charger: logo, battery, level;
#                                        the power key wakes it, holding it
#                                        boots, unplugging powers off
#                    "boot"              boot LuneOS as on any other boot -
#                                        for the MP01, which never really
#                                        powers off, so every boot with a
#                                        cable attached is a charger boot
#                    "reboot"            reboot straight away (Droidian's
#                                        answer); the warm reboot is a normal
#                                        boot where the bootloader only picks
#                                        charger mode on a cold power-on
#   charger_on_hold  "reboot" (default)  what holding the power key does: a
#                                        warm reboot into a clean normal boot
#                    "continue"          boot LuneOS from here, for a
#                                        bootloader that would pick charger
#                                        mode again on the reboot
#   charger_args     extra luneos-charger options: "--rotate 90" for a panel
#                    mounted sideways, "--static" for E Ink, ...
# and "no_charger_mode" on the cmdline makes any boot a normal one.
#
# This runs before wait_if_battery_flat on purpose: a flat battery on a charger
# is exactly this case, and here it gets a screen. Holding the power key to
# boot is refused below the same threshold.
charger_poweroff() {
    tell_kmsg "charger: powering off"
    sync
    poweroff -f
    echo 1 > /proc/sys/kernel/sysrq 2>/dev/null
    echo o > /proc/sysrq-trigger
    while :; do sleep 60; done
}

charger_reboot() {
    tell_kmsg "charger: rebooting into a normal boot"
    sync
    reboot -f
    echo 1 > /proc/sys/kernel/sysrq 2>/dev/null
    echo b > /proc/sysrq-trigger
    while :; do sleep 60; done
}

# mdev names nodes after the kernel's device name alone (/dev/event3,
# /dev/card0); luneos-charger looks in /dev/input and /dev/dri, as udev and
# Android lay them out.
charger_make_nodes() {
    mkdir -p /dev/input /dev/dri
    for _c in /sys/class/graphics/fb[0-9]* /sys/class/input/event[0-9]* \
              /sys/class/drm/card[0-9]*; do
        [ -r "$_c/dev" ] || continue
        case $_c in
        */graphics/*) _n=/dev/${_c##*/} ;;
        */input/*)    _n=/dev/input/${_c##*/} ;;
        *)            _n=/dev/dri/${_c##*/} ;;
        esac
        [ -e "$_n" ] && continue
        _d=$(cat "$_c/dev")
        mknod "$_n" c "${_d%%:*}" "${_d##*:}"
    done
}

handle_charger_boot() {
    [ -x /usr/sbin/luneos-charger ] || return 0
    _why=$(/usr/sbin/luneos-charger --detect) || return 0
    tell_kmsg "charger: $_why"

    case "${charger_mode:-screen}" in
    boot)
        tell_kmsg "charger: charger_mode=boot, booting LuneOS"
        return 0 ;;
    reboot)
        charger_reboot ;;
    esac

    charger_make_nodes
    # shellcheck disable=SC2086 # charger_args is a list of options
    /usr/sbin/luneos-charger \
        --min-capacity $((${LOW_BATTERY_THRESHOLD:-5} + 1)) \
        ${boot_backlight_node:+--backlight "$boot_backlight_node"} \
        ${boot_backlight_level:+--brightness "$boot_backlight_level"} \
        $charger_args > /dev/kmsg 2>&1
    case $? in
    10) if [ "${charger_on_hold:-reboot}" = continue ]; then
            tell_kmsg "charger: power key held, booting LuneOS"
        else
            charger_reboot
        fi ;;
    20) charger_poweroff ;;
    *)  # No power key, a crash, a bad option: never leave the device stuck
        # here - boot LuneOS, which charges as well.
        tell_kmsg "charger: luneos-charger could not run, booting LuneOS" ;;
    esac
}

handle_charger_boot
stage "charger-mode check done"

# Refuse to boot on a battery too flat to survive it, and charge instead.
#
# Learned the hard way on the MP01 (15 Sep 2026). That device never powers off -
# holding power just reboots it, plugged in or not - so the usual "power off and
# charge" state does not exist. Charging only happens while a kernel is running,
# because MediaTek does the charging algorithm in-kernel
# (drivers/power/supply/mtk_charger.c runs charger_routine_thread). lk and
# fastboot therefore charge nothing at all.
#
# Booting all the way to the UI draws more than a 500mA USB port supplies, so a
# low battery just gets lower, and eventually the device browns out mid-transfer
# and cannot even be reflashed:
#
#   fastboot: Sending 'boot_b' FAILED (Write to device failed in SendBuffer()
#             (Cannot send after transport endpoint shutdown))
#   host dmesg: usb 1-1: USB disconnect, device number 50
#
# The escape is to stop here instead. Modules are already loaded at this point,
# so the charger and Type-C drivers are up and the in-kernel thread is charging;
# idling in the initramfs is about the lowest-draw state we can offer while
# still charging. Boot proceeds normally as soon as there is enough charge.
#
# Everything here is best-effort and fails open: no battery node, an unreadable
# or non-numeric capacity, or a device that reports "Full" all mean "just boot".
LOW_BATTERY_THRESHOLD="${LOW_BATTERY_THRESHOLD:-5}"

battery_capacity() {
    for _b in /sys/class/power_supply/*/capacity; do
        [ -r "$_b" ] || continue
        # Skip anything that is not the battery itself - USB/charger supplies
        # also carry a capacity node on some MediaTek trees.
        _t="$(dirname "$_b")/type"
        [ -r "$_t" ] && [ "$(cat "$_t" 2>/dev/null)" = "Battery" ] || continue
        _c=$(cat "$_b" 2>/dev/null)
        case "$_c" in ''|*[!0-9]*) continue ;; esac
        echo "$_c"; return 0
    done
    return 1
}

wait_if_battery_flat() {
    grep -q no_low_battery_hold /proc/cmdline 2>/dev/null && return 0

    _cap=$(battery_capacity) || {
        tell_kmsg "initrd: no battery capacity node, not holding"
        return 0
    }
    [ "$_cap" -gt "$LOW_BATTERY_THRESHOLD" ] && {
        tell_kmsg "initrd: battery ${_cap}%, continuing boot"
        return 0
    }

    tell_kmsg "initrd: battery ${_cap}% is below ${LOW_BATTERY_THRESHOLD}% - holding here to charge."
    tell_kmsg "initrd: the in-kernel charger thread is running; boot resumes above the threshold."
    tell_kmsg "initrd: override with no_low_battery_hold on the kernel cmdline."

    while :; do
        sleep 30
        _cap=$(battery_capacity) || return 0
        tell_kmsg "initrd: charging, battery ${_cap}%"
        [ "$_cap" -gt "$LOW_BATTERY_THRESHOLD" ] && {
            tell_kmsg "initrd: battery ${_cap}%, resuming boot"
            return 0
        }
    done
}

wait_if_battery_flat

# Disable busybox's over-restrictive behavior with cpio extraction
export EXTRACT_UNSAFE_SYMLINKS=1


# When no vendor.img is shipped in the rootfs (the GSI case), Halium's mountroot
# leaves /android/vendor as the empty directory the generic system image carries:
# it mounts a real vendor only from /android-vendor, which is set up solely when
# a vendor.img exists, and the fstab it would otherwise consult lives inside the
# Android image - a device-agnostic GSI has none. Without this the container
# comes up with no HALs at all.
#
# Mount the device's own vendor partition there instead. Partitions are found by
# parsing PARTNAME out of sysfs rather than relying on /dev/disk/by-partlabel,
# so this does not depend on mdev having populated those symlinks yet.
find_partition_by_name() {
    want=$1
    for blk in /sys/class/block/*; do
        [ -f "$blk/uevent" ] || continue
        pn=$(sed -n 's/^PARTNAME=//p' "$blk/uevent")
        if [ "$pn" = "$want" ]; then
            echo "/dev/$(basename $blk)"
            return 0
        fi
    done
    return 1
}

mount_device_vendor() {
    # Already populated - a vendor.img was shipped, nothing to do.
    if [ -e ${rootmnt}/android/vendor/etc ] || [ -e ${rootmnt}/android/vendor/build.prop ]; then
        tell_kmsg "/android/vendor already populated, not mounting device vendor"
        return 0
    fi

    slot=$(grep -o 'androidboot\.slot_suffix=..' /proc/cmdline | cut -d "=" -f2)
    [ -n "$slot" ] && tell_kmsg "A/B slot suffix is $slot"

    vpart=""
    for name in vendor$slot vendor; do
        vpart=$(find_partition_by_name "$name") && [ -n "$vpart" ] && break
        vpart=""
    done

    if [ -z "$vpart" ]; then
        tell_kmsg "WARNING: no vendor partition found; Android HALs will be missing"
        return 1
    fi

    tell_kmsg "mounting device vendor $vpart at /android/vendor"
    if mount -o ro "$vpart" ${rootmnt}/android/vendor; then
        # Check that what mounted really is a vendor, and get out of the way if
        # it is not.
        #
        # On a device with retrofit dynamic partitions the logical vendor is not
        # this partition: it is spread across the physical system and vendor
        # partitions and has to be assembled with dm-linear first. Mounting the
        # physical partition raw still succeeds, because a filesystem superblock
        # survives at offset zero from before the conversion - on a Pixel 3a
        # upgraded from Android 9 to 11 it mounts as ext4 and is empty.
        #
        # An empty mount would be merely useless; the real damage is that it
        # holds the partition open, so mount-android.sh cannot claim it for
        # dm-linear later. dmsetup then fails the whole table with EBUSY:
        #
        #   device-mapper: table: 253:1: linear: Device lookup failed
        #   reload ioctl on dynpart-vendor_a failed: Device or resource busy
        #
        # and the device ends up with no vendor at all.
        #
        # The initramfs cannot do the mapping itself - no udev, no dmsetup, no
        # parse-android-dynparts - so it should recognise the situation and
        # leave the partition alone for mount-android.sh to deal with.
        if [ ! -e ${rootmnt}/android/vendor/build.prop ] && \
           [ ! -d ${rootmnt}/android/vendor/etc ]; then
            tell_kmsg "$vpart holds no vendor filesystem (no build.prop, no etc);"
            tell_kmsg "unmounting it so the logical vendor can be mapped later"
            umount ${rootmnt}/android/vendor
            return 1
        fi
        # The real vendor carries its own fstab (firmware, persist, dsp ...);
        # mountroot already ran this against an empty directory, so run it again
        # now that there is something to read.
        mount_android_partitions "${rootmnt}/android/vendor/etc/fstab*" ${rootmnt}/android ${rootmnt}/userdata
    else
        tell_kmsg "WARNING: failed to mount $vpart at /android/vendor"
        return 1
    fi
}

# Call Halium's mount script
probe_mount late

stage "entering mountroot"

mountroot

stage "mountroot returned"

# GSI case: bring in the device's own /vendor (no-op when a vendor.img shipped)
mount_device_vendor
stage "vendor mounted"

tell_kmsg "Stopping mdev"
stop_mdev

tell_kmsg "Umounting unneeded filesystems"
umount -l /proc
umount -l /sys

# Our own build of the vendor's kernel modules, staged under the rootfs's
# /lib/modules (an overlay kept on the data partition) for mount-android.sh to
# bind over /android/vendor/lib/modules. Done here rather than earlier because
# it needs ${rootmnt} and the data directory mounted.
mount_kernel_modules
stage "kernel modules staged"

setup_machine_id

tell_kmsg "Setup the user data directory"
# finally setup the user data directory
# Neither holds setuid programs or device nodes, and /media/internal (the
# user's files, what MTP and USB mass storage expose) is not run from either.
# /media/cryptofs is: apps are installed there, so it keeps exec. Remounted in
# a second step, as the binds in the data setup above; /proc is gone by now,
# which the two-argument form does not need.
mount -o bind,rw $datadir/userdata ${rootmnt}/media/internal
mount -o remount,bind,rw,nosuid,nodev,noexec $datadir/userdata ${rootmnt}/media/internal ||
    tell_kmsg "WARNING: /media/internal stays without nosuid,nodev,noexec"
mount -o bind,rw $datadir/userdata/.cryptofs ${rootmnt}/media/cryptofs
mount -o remount,bind,rw,nosuid,nodev $datadir/userdata/.cryptofs ${rootmnt}/media/cryptofs ||
    tell_kmsg "WARNING: /media/cryptofs stays without nosuid,nodev"
# /media/developer: developer mode's installs (appinstalld's dev/install puts
# its temp directory, apps and services there) and pmlogdaemon's devlog. It
# used to be created on the rootfs when first needed, which a read-only rootfs
# refuses, so it lives on the data partition like /var and /home; base-files
# ships the mount point. Created on whichever boot first finds it missing, not
# only the first boot, seeded with what the rootfs had there (an earlier,
# writable image). Apps run from it, so it keeps exec.
if [ -d ${rootmnt}/media/developer ]; then
    if [ ! -d $datadir/developer ]; then
        mkdir -p $datadir/developer
        cp -a ${rootmnt}/media/developer/. $datadir/developer/ ||
            tell_kmsg "WARNING: could not copy the rootfs's /media/developer to $datadir/developer"
    fi
    mount -o bind,rw $datadir/developer ${rootmnt}/media/developer
    mount -o remount,bind,rw,nosuid,nodev $datadir/developer ${rootmnt}/media/developer ||
        tell_kmsg "WARNING: /media/developer stays without nosuid,nodev"
else
    tell_kmsg "WARNING: the rootfs has no /media/developer; developer-mode installs will fail on a read-only rootfs"
fi

# A rootfs unpacked into a directory on userdata (/data/halium-rootfs, what the
# recovery zip installs) is a bind mount, which mountroot made read-only for
# this mount alone (remount,bind,ro, 0007). The image's fstab asks for "/"
# read-only, and systemd-remount-fs carries that out as a plain remount, which
# changes the filesystem: all of userdata went read-only, /var with it,
# lxc-start could not open its log and the Android container never started
# (SM-T113 round-47 report, 5 Dec 2026). So, for a directory root only, put a
# copy of the fstab without the "/" line in front: systemd-remount-fs then
# leaves / as mountroot made it (systemd 257 remounts / only for an fstab line
# or for systemd-gpt-auto-generator's SYSTEMD_REMOUNT_ROOT_RW, which needs a
# GPT root partition). A "bind,ro" line does not work: util-linux drops "bind"
# from fstab options on a remount, and the filesystem went read-only all the
# same. The copy lives on a small tmpfs, which the bind keeps alive after
# switch_root. For opkg, "mount -o remount,rw /" (no fstab line needed) makes
# the root mount writable again.
fstab_for_directory_root() {
    # Not "$imagefile": mountroot has already moved /tmpmnt to ${rootmnt}/userdata,
    # so /tmpmnt/halium-rootfs no longer exists here and the round-48 kit skipped
    # this silently (SM-T113 round-48 report, 6 Dec 2026). identify_file_layout's
    # "subdir" says the same and survives the move.
    if [ -n "$_syspart" ] || [ "$file_layout" != subdir ]; then
        tell_kmsg "fstab copy skipped (layout=$file_layout syspart=$_syspart)"
        return 0
    fi
    grep -qE '^[^#[:space:]]+[[:space:]]+/[[:space:]]+[^[:space:]]+[[:space:]]+([^[:space:]]*,)?ro(,[^[:space:]]*)?[[:space:]]' \
        ${rootmnt}/etc/fstab 2>/dev/null || return 0
    mkdir -p /fstab-store
    if ! mount -t tmpfs -o size=64k,mode=0755 fstab-store /fstab-store; then
        tell_kmsg "WARNING: no tmpfs for the fstab copy; systemd will make userdata read-only"
        return 0
    fi
    sed -E '/^[^#[:space:]]+[[:space:]]+\/[[:space:]]/d' ${rootmnt}/etc/fstab > /fstab-store/fstab
    chmod 0644 /fstab-store/fstab
    if mount -o bind /fstab-store/fstab ${rootmnt}/etc/fstab; then
        tell_kmsg "directory rootfs: / is read-only by its own mount, userdata stays writable"
    else
        tell_kmsg "WARNING: could not put the fstab copy in place; systemd will make userdata read-only"
    fi
}
fstab_for_directory_root

tell_kmsg "Switching to root filesystem"
# Let the progress dumper stop: past this point the initramfs is gone and any
# further write would only overwrite the record of how we got here.
stage "switching root"
: > /run/initrd-stage-done 2>/dev/null
# Only when there is a dumper to stop: unconditionally this was 4 seconds on
# every boot of every device, with initrd_log_fail or without.
[ -e /dev/.progress-dumper ] && sleep 4
exec switch_root ${rootmnt} /sbin/init
