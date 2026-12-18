#!/bin/sh
# This file will be in /init_functions.sh inside the initramfs.

# Redirect stdout and stderr to logfile
setup_log() {
	# default redirect goes to /dev/kmsg
	[ -e /dev/kmsg ] && exec >/dev/kmsg 2>&1
	# Bail out if PMOS_NO_OUTPUT_REDIRECT is set
	echo "======= LuneOS initrd ==========="
	grep -q LUNEOS_NO_OUTPUT_REDIRECT /proc/cmdline && return

	# Print a message about what is going on to the normal output
	echo "NOTE: All output from the initramfs gets redirected to:"
	echo "/LuneOS_init.log"
	echo "If you want to disable this behavior (e.g. because you're"
	echo "debugging over serial), please add this to your kernel"
	echo "command line: LUNEOS_NO_OUTPUT_REDIRECT"

	# Start redirect, print the first line again
	exec >/LuneOS_init.log 2>&1
	echo "======= LuneOS initrd ==========="
}

info() {
    echo "$1"
}

fail() {
    echo "$distro_name initramfs failed:"
    echo "$1"
    echo "Waiting for 5 seconds before rebooting"
    sleep 5
    mkdir -p /boottmp
    #mount /dev/mmcblk0p1 /boottmp
    [ -e /LuneOS_init.log ] && cp /LuneOS_init.log /boottmp/LuneOS_init.log
    dmesg >> /boottmp/LuneOS_init.log
    #umount /boottmp
    loop_forever
}

# $1: root directory for mounts
mount_proc_sys_dev_configfs() {
	# mdev
	mount -t proc -o nodev,noexec,nosuid proc $1/proc
	mount -t sysfs -o nodev,noexec,nosuid sysfs $1/sys
	
	# The initramfs's own USB gadget lives here. Under a read-only rootfs that
	# does not ship /config there is nothing to mount it on, and nothing there
	# needs it: luneos-usb-gadget uses /sys/kernel/config.
	mkdir -p $1/config 2>/dev/null &&
		mount -t configfs -o nodev,noexec,nosuid configfs $1/config
}

# $1: root directory for mounts
umount_proc_sys_dev_configfs() {
	umount -l $1/config
	umount -l $1/sys
	umount -l $1/proc
}

start_mdev() {
    echo /sbin/mdev > /sys/kernel/uevent_helper
	mdev -s
}

stop_mdev() {
	killall mdev
    echo "" > /sys/kernel/uevent_helper
}

# $1: IP address to listen to
# Stop the udhcpd started by setup_usb_network, before switch_root.
#
# It must not outlive the initramfs. switch_root does not kill anything, so the
# process would keep running on an unlinked binary while still holding UDP 67:
# the rootfs's own udhcpd (luneos-usb-gadget.sh, usb-ip.sh) then cannot bind and
# exits, and if the rootfs rebuilds the gadget the surviving daemon is left
# answering on an interface that no longer exists. Either way the host stops
# being offered an address, which is the one thing this is here to do.
stop_udhcpd() {
	if [ -r /run/udhcpd-usb.pid ]; then
		kill "$(cat /run/udhcpd-usb.pid)" 2>/dev/null
		rm -f /run/udhcpd-usb.pid
	fi
}

# The root debug shells - start_telnetd, which also blanks root's password, and
# recovery's getty fallback - are for debug builds only. The recipe sets this
# from INITRAMFS_DEBUG_SHELL (meta-mainline/conf/layer.conf).
initramfs_debug_shell="@INITRAMFS_DEBUG_SHELL@"

start_telnetd() {
	if [ "$initramfs_debug_shell" != "1" ]; then
		echo "telnetd: not in this build (INITRAMFS_DEBUG_SHELL)"
		return 1
	fi
	# /dev/pts (needed for telnet)
	mkdir /dev/pts
	mount -t devpts none /dev/pts
	
  # Add root user
  cat > /etc/passwd << "EOF"
root::0:0:root:/root:/bin/sh
EOF
    	
	echo "Starting telnetd..."
	/usr/sbin/telnetd -b $1
	echo "Pidof telnetd: $(pidof telnetd)"
}

stop_telnetd() {
	killall telnetd
	umount /dev/pts
}


resize_rootfs_if_needed() {

	# See if the filesystem on the given partition needs resizing (usually on first boot):
	# the rootfs on the old one-partition layout, the data partition on the new one.
	# The partition is grown to the end of the disk, so it has to be the last one.
	# If the difference between the partition size and the filesystem size is above a small
	# threshold, assume it needs resizing to fill the partition.
	path=$(readlink -f $1)

	# Partition size in 1k blocks
	case $path in
	/dev/mmcblk*)
		# First enlarge the partition
		
		# split path between partition device and partition number
		# /dev/mmcblk1p2 gives "/dev/mmcblk1" and "2"
		subpaths=( $(grep -Eo '/dev/mmcblk[[:digit:]]+|[[:digit:]]+$' <<< "$path") )
		devrootfs=${subpaths[0]}
		partrootfs=${subpaths[1]}
		
		# Thanks to lsblk, compute the space that isn't used by any partition
		freespace=$(grep -E $(basename $devrootfs)'(p|$)' /proc/partitions | awk '{if(left==0) left=$3; else left-=$3} END{print left}')
		if [ ${freespace} -gt 100000 ]; then
			echo "... issuing: parted -s -f -a opt $devrootfs \"resizepart $partrootfs 100%\""
			parted -s -f -a opt $devrootfs "resizepart $partrootfs 100%"
		fi

		# Then, enlarge the filesystem

		# read the updated partition info
		pblocks=$(grep $(basename $path) /proc/partitions | awk {'print $3'})
		;;
	esac
	# Filesystem size in 4k blocks
	fsblocks=$(dumpe2fs -h $path | grep "Block count" | awk {'print $3'})
	# Difference between the reported sizes in 1k blocks
	dblocks=$((pblocks - 4 * fsblocks))
	if [ $dblocks -gt 10000 ]; then
		echo "... issuing: resize2fs -f $path"
		resize2fs -f $path && echo "INFO: resized rootfs filesystem to fill $path"
	fi
}

# $1: label of the partition
# $2: target directory of mount
mount_root_partition() {
	partname=$1
	rfs=$2

	if [ -z "$partname" ] ; then
		partname="luneos-root"
	fi

	# when booting with systemd-boot, it if possible to know from which partition the EFI binary was used.
	# if available, use that to better guess where the rootfs partition should be
	# Only when booted through EFI: a kernel with efivarfs that was not (the
	# emulator's BIOS boot) has no such variable, and on an empty name the
	# ${efi_mmcblk::-2} below is an expansion error, which ends init.
	if grep -q efivarfs /proc/filesystems && [ -d /sys/firmware/efi ]; then
		mount -t efivarfs efivarfs /sys/firmware/efi/efivars
		efi_partition=$(cat /sys/firmware/efi/efivars/LoaderDevicePartUUID-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f | tr -d '\x0-\x20' | tr A-Z a-z)
		umount /sys/firmware/efi/efivars

		# use util-linux's blkid, without cache, to find the corresponding device, as
		# busybox's blkid doesn't output PARTUUID information
		efi_mmcblk=$(/sbin/blkid.util-linux -c /dev/null -t "PARTUUID=$efi_partition" -o device)
		info "Booting from: $efi_mmcblk (PARTUUID=$efi_partition)"
		if [ -n "$efi_mmcblk" ] && [ -b "${efi_mmcblk::-2}" ]; then
			info "Detected boot from $efi_mmcblk, using same MMC for rootfs !"
			partname_detected=$(blkid -t LABEL=$partname -o device | grep ${efi_mmcblk::-2})
			if [ -n "$partname_detected" ] ; then
				partname=$(basename $partname_detected)
				info "... using $partname"
			fi
		fi
	fi

    part=$(find /dev -name $partname* | tail -1)
    if [ -n "$part" ]; then
		rootfs_path=$(readlink -f $part)
    fi
	# By filesystem label as well: the wks files label the rootfs
	# "luneos-rootfs", and nothing in this initramfs names device nodes after
	# labels.
	if [ -z "$rootfs_path" ]; then
		rootfs_path=$(/sbin/blkid.util-linux -c /dev/null -t LABEL=luneos-rootfs -o device 2>/dev/null | head -n 1)
	fi

	# A disk laid out with a data partition (labelled luneos-data, after the
	# rootfs) keeps everything that changes there - /var, /home, the user's
	# files, apps - and the rootfs is mounted read-only. On the older layout
	# with only a rootfs partition, everything stays on a writable rootfs.
	datapart=$(find_data_partition "$rootfs_path")

	if [ -n "$datapart" ]; then
		info "Data partition $datapart: eventually resize it to fill the available space..."
		resize_rootfs_if_needed $datapart
	else
		info "Eventually resize $rootfs_path to fill the available space..."
		resize_rootfs_if_needed $rootfs_path
	fi

	mkdir -p $rfs
	if [ -n "$datapart" ]; then
		mount -t ext4 -o ro,noatime,nodiratime $rootfs_path $rfs
	else
		mount -t ext4 -o rw,noatime,nodiratime $rootfs_path $rfs
	fi
	[ $? -eq 0 ] || fail "Failed to mount rootfs partition $rootfs_path,$partname,$part on $rfs"

	if [ -n "$datapart" ]; then
		if ! setup_data_partition "$datapart" "$rfs"; then
			info "WARNING: data partition not usable, keeping everything on a writable rootfs"
			mount -o remount,rw $rfs
		elif [ -e $rfs/.writable_image ]; then
			# The escape hatch Halium has as well: an image built without
			# read-only-rootfs ships it.
			info "/.writable_image: rootfs read-write"
			mount -o remount,rw $rfs
		fi
	fi
}

# $1: the rootfs partition's device
# Prints the device of the partition labelled luneos-data on the same disk.
find_data_partition() {
	[ -n "$1" ] || return 1
	# /dev/mmcblk1p2 -> /dev/mmcblk1p, /dev/sda2 -> /dev/sda: the disk's partitions
	disk=$(echo "$1" | sed -E 's/[0-9]+$//')
	for dev in $(/sbin/blkid.util-linux -c /dev/null -t LABEL=luneos-data -o device 2>/dev/null); do
		case "$dev" in
		"$disk"*) echo "$dev"; return 0 ;;
		esac
	done
	return 1
}

# $1: the data partition's device, $2: where the rootfs is mounted
#
# The same layout as on Halium, where the data directory is
# /userdata/luneos-data: var, home, userdata (/media/internal, with .cryptofs in
# it for /media/cryptofs), developer (/media/developer), persist (/persist,
# where the rootfs has it) and machine-id. Filled from the rootfs on the first
# boot, bound over it on every boot.
setup_data_partition() {
	datapart=$1
	rfs=$2

	if [ ! -d $rfs/userdata ]; then
		info "WARNING: the rootfs has no /userdata to mount $datapart on"
		return 1
	fi
	# The data partition keeps exec: apps are installed in /media/cryptofs.
	mount -t ext4 -o rw,noatime,nodiratime,nosuid,nodev $datapart $rfs/userdata || return 1
	datadir=$rfs/userdata/luneos-data
	mkdir -p $datadir || return 1

	if [ ! -e $datadir/.firstboot_done ] ; then
		info "First boot on $datapart: copying /var, /home and the user's files to it"
		for dir in var home ; do
			rm -rf "${datadir:?}/$dir"
			mkdir -p $datadir/$dir
			cp -a $rfs/$dir/. $datadir/$dir/ ||
				info "WARNING: could not copy the rootfs's /$dir"
		done
		rm -rf "${datadir:?}/userdata"
		mkdir -p $datadir/userdata/.cryptofs
		cp -a $rfs/media/internal/. $datadir/userdata/ ||
			info "WARNING: could not copy the rootfs's /media/internal"
		# Preware's opkg feed configs are put in /media/cryptofs at build time.
		cp -a $rfs/media/cryptofs/. $datadir/userdata/.cryptofs/ ||
			info "WARNING: could not copy the rootfs's /media/cryptofs"
		touch $datadir/.firstboot_done
	fi

	# Neither holds setuid programs or device nodes, and /media/internal (the
	# user's files) is not run from either. A bind takes the source mount's
	# flags, so the options are a second, remount step, in the two-argument
	# form that busybox mount does not look up in /proc/mounts or fstab.
	for dir in var home ; do
		mount -o bind,rw $datadir/$dir $rfs/$dir
		mount -o remount,bind,rw,nosuid,nodev $datadir/$dir $rfs/$dir ||
			info "WARNING: /$dir stays without nosuid,nodev"
	done
	mount -o bind,rw $datadir/userdata $rfs/media/internal
	mount -o remount,bind,rw,nosuid,nodev,noexec $datadir/userdata $rfs/media/internal ||
		info "WARNING: /media/internal stays without nosuid,nodev,noexec"
	mount -o bind,rw $datadir/userdata/.cryptofs $rfs/media/cryptofs
	mount -o remount,bind,rw,nosuid,nodev $datadir/userdata/.cryptofs $rfs/media/cryptofs ||
		info "WARNING: /media/cryptofs stays without nosuid,nodev"
	# Developer-mode installs and pmlogdaemon's devlog. Made on whichever boot
	# first finds it missing, seeded with what the rootfs had there.
	if [ -d $rfs/media/developer ]; then
		if [ ! -d $datadir/developer ]; then
			mkdir -p $datadir/developer
			cp -a $rfs/media/developer/. $datadir/developer/ ||
				info "WARNING: could not copy the rootfs's /media/developer"
		fi
		mount -o bind,rw $datadir/developer $rfs/media/developer
		mount -o remount,bind,rw,nosuid,nodev $datadir/developer $rfs/media/developer ||
			info "WARNING: /media/developer stays without nosuid,nodev"
	fi
	# Per-device records the machine's own scripts keep (the PineTab2's WLAN
	# MAC and BT address); a Halium device has a /persist partition for this.
	# Only where the rootfs has the mount point, data only.
	if [ -d $rfs/persist ]; then
		mkdir -p $datadir/persist
		mount -o bind,rw $datadir/persist $rfs/persist
		mount -o remount,bind,rw,nosuid,nodev,noexec $datadir/persist $rfs/persist ||
			info "WARNING: /persist stays without nosuid,nodev,noexec"
	fi

	setup_machine_id $datadir $rfs
	return 0
}

# $1: the data directory, $2: where the rootfs is mounted
#
# On a read-only rootfs systemd finds /etc/machine-id empty, makes up an ID for
# this boot only, and skips systemd-machine-id-commit.service
# (ConditionPathIsReadWrite=/etc): a new ID, a new journal and a new USB serial
# at every boot. So keep it on the data partition and bind it over
# /etc/machine-id before systemd starts, as the Halium initramfs does. The first
# time, an ID the rootfs already holds is carried over.
setup_machine_id() {
	store=$1/machine-id
	etcid=$2/etc/machine-id

	if ! machine_id_valid "$store"; then
		if machine_id_valid "$etcid"; then
			cp "$etcid" "$store.tmp"
			info "machine-id: kept the rootfs's own"
		else
			# A random (version 4) UUID without the dashes, as systemd makes it.
			tr -d '-' < /proc/sys/kernel/random/uuid > "$store.tmp"
			info "machine-id: made a new one"
		fi
		if machine_id_valid "$store.tmp" && chmod 0444 "$store.tmp" && mv -f "$store.tmp" "$store"; then
			:
		else
			rm -f "$store.tmp"
			info "WARNING: could not store a machine-id"
			return 0
		fi
	fi

	# Bound only over a plain file: a rootfs without one (or with a link
	# there) is left to systemd.
	if [ -f "$etcid" ] && [ ! -L "$etcid" ]; then
		mount -o bind "$store" "$etcid" ||
			info "WARNING: could not bind $store over /etc/machine-id"
	fi
}

machine_id_valid() {
	grep -qxE '[0-9a-f]{32}' "$1" 2>/dev/null && ! grep -qx '0\{32\}' "$1"
}

setup_usb_network_configfs() {
	# Only run, when we have the gadget usb driver
	CONFIGFS=/config/usb_gadget
	[ -e "$CONFIGFS" ] || return

	mkdir -p $CONFIGFS/g1

	echo 0x1d6b > $CONFIGFS/g1/idVendor # Linux Foundation
	echo 0x0104 > $CONFIGFS/g1/idProduct # Multifunction Composite Gadget
	echo 0x0100 > $CONFIGFS/g1/bcdDevice # v1.0.0
	echo 0x0200 > $CONFIGFS/g1/bcdUSB # USB2

	# Name the gadget after this device instead of a constant "LuneOS Device"
	# with a constant serial. The initramfs carries a per-machine /etc/hostname,
	# so this works here too, and it is the only way to tell two LuneOS devices
	# apart on the host: the descriptors were byte-identical and both ends use
	# 172.16.42.2, so udev reported ID_MODEL=LuneOS_Device for both and only one
	# could hold the address. There is no machine-id in the initramfs, so the
	# serial falls back to the DT serial-number.
	gadget_name=$(tr -d " \t\n" < /etc/hostname 2>/dev/null)
	[ -n "$gadget_name" ] || gadget_name=$(tr -d "\0" < /proc/device-tree/model 2>/dev/null | tr " /" "--")
	[ -n "$gadget_name" ] || gadget_name=device
	gadget_serial=$(tr -d "\0" < /proc/device-tree/serial-number 2>/dev/null)
	[ -n "$gadget_serial" ] || gadget_serial=fedcba9876543210

	mkdir -p $CONFIGFS/g1/strings/0x409
	echo "$gadget_serial" > $CONFIGFS/g1/strings/0x409/serialnumber
	echo "LuneOS" > $CONFIGFS/g1/strings/0x409/manufacturer
	echo "LuneOS $gadget_name" > $CONFIGFS/g1/strings/0x409/product

	N="usb0"
	mkdir -p $CONFIGFS/g1/functions/ecm.$N

	# Host-side MAC, derived per device rather than one constant for all of them.
	# With an identical MAC the host's predictable-interface-name scheme wants to
	# call every link enx<samemac>: only the first gets that name and the rest
	# fall back to usb0/usb1 in probe order, so NetworkManager profiles pinned to
	# an interface name keep attaching to whichever device enumerated first.
	# gadget_serial is set above. First byte stays fa: locally administered
	# (bit 1) and unicast (bit 0), which is what "must be even" was about.
	if [ -n "$gadget_serial" ] && command -v md5sum >/dev/null 2>&1; then
		HOST="fa:$(printf "%s" "$gadget_serial" | md5sum |
			sed "s/\(..\)\(..\)\(..\)\(..\)\(..\).*/\1:\2:\3:\4:\5/")"
	else
		HOST="FA:75:7F:BB:F4:E6" # "HostPC"
	fi
	echo $HOST > $CONFIGFS/g1/functions/ecm.$N/host_addr

	C=1
	mkdir -p $CONFIGFS/g1/configs/c.$C/strings/0x409
	echo "Config $C: ECM network" > $CONFIGFS/g1/configs/c.$C/strings/0x409/configuration 
	echo 250 > $CONFIGFS/g1/configs/c.$C/MaxPower 
	ln -s $CONFIGFS/g1/functions/ecm.$N          $CONFIGFS/g1/configs/c.$C/

    if grep -q bootmode=recovery /proc/cmdline || [ "$RECOVERYMODE" = "yes" ]; then
		# recovery mode: expose sdcard
		FILE=/dev/mmcblk0
		
		mkdir -p $CONFIGFS/g1/functions/mass_storage.$N

		echo 1 > $CONFIGFS/g1/functions/mass_storage.$N/stall
		echo 0 > $CONFIGFS/g1/functions/mass_storage.$N/lun.0/cdrom
		echo 0 > $CONFIGFS/g1/functions/mass_storage.$N/lun.0/ro
		echo 0 > $CONFIGFS/g1/functions/mass_storage.$N/lun.0/nofua
		echo $FILE > $CONFIGFS/g1/functions/mass_storage.$N/lun.0/file

		ln -s $CONFIGFS/g1/functions/mass_storage.$N $CONFIGFS/g1/configs/c.$C/
    fi

	# this lists available UDC drivers
	echo "$(ls /sys/class/udc)" > $CONFIGFS/g1/UDC
}

# $1: IP address of usb interface
# $1: optional "addr/prefix" override; without it, one /24 per machine (below)
setup_usb_network() {
	# Run all usb network setup functions (add more below!)
	setup_usb_network_configfs

	# One /24 per machine, so several LuneOS devices can be connected to one
	# host at once. Every device used to claim 172.16.42.2/16 and every
	# host-side link 172.16.42.1/24, which leaves the host with several routes
	# for one subnet: it picks one, and traffic for the second device goes out
	# the first device's interface. Distinct subnets are the actual fix.
	#
	# Keep in sync with the same table in meta-pine64-luneos'
	# luneos-usb-gadget.sh, which does this from the rootfs.
	if [ -n "$1" ]; then
		IP="$1"
		NET=$(echo "$1" | cut -d. -f1-3)
	else
		case "$(tr -d " \t\n" < /etc/hostname 2>/dev/null)" in
			pinephone)    NET=172.16.42 ;;
			pinephonepro) NET=172.16.43 ;;
			pinetab2)     NET=172.16.44 ;;
			*)            NET=172.16.45 ;;
		esac
		IP="$NET.2/24"
	fi

	# Publish it: recovery's telnetd has to bind the address this function
	# actually assigned. It used to be told 172.16.42.2 literally, which is only
	# still right for the pinephone - on every other machine telnetd would bind
	# an address that is not on the interface, fail, and take recovery's only
	# remote entry point with it.
	USB_ADDR="${IP%%/*}"
	USB_NET="$NET"

	for INTERFACE in usb0 rndis0 eth0 usb1; do
		# Only a USB gadget's interface: an eth0 that is a real network card
		# (the emulator's) would get this address and, worse, a DHCP server
		# answering on whatever network it is attached to.
		case "$(readlink -f /sys/class/net/$INTERFACE 2>/dev/null)" in
		*/gadget*) ;;
		*) continue ;;
		esac
		# try to setup interface. If it fails, try the next one.
		ip address add "$IP" dev $INTERFACE || continue
		# It succeeded, now bring it up and exit
		ip link set $INTERFACE up
		echo "  $INTERFACE up at $IP (host gets $NET.1)"

		# Hand the host its address so recovery is reachable without the host
		# being configured per device. No "option router" and no "option dns" on
		# purpose: this must never become the host's default gateway or
		# resolver - it answers on one point-to-point link with one address.
		if command -v udhcpd >/dev/null 2>&1; then
			mkdir -p /run
			cat > /run/udhcpd-usb.conf <<EOF
interface $INTERFACE
start $NET.1
end $NET.1
max_leases 1
option subnet 255.255.255.0
lease_file /run/udhcpd-usb.leases
pidfile /run/udhcpd-usb.pid
EOF
			: > /run/udhcpd-usb.leases
			udhcpd /run/udhcpd-usb.conf ||
				echo "  warning: udhcpd failed; host must set $NET.1/24 itself"
		fi
		break
	done
}

# $1: path to ppm.gz file
show_splash() {
	# Skip for non-framebuffer devices
	# shellcheck disable=SC2154
	if [ "$deviceinfo_no_framebuffer" = "true" ]; then
		echo "NOTE: Skipping framebuffer splashscreen (deviceinfo_no_framebuffer)"
		return
	fi

	gzip -c -d "$1" >/tmp/splash.ppm
	fbsplash -s /tmp/splash.ppm
}

loop_forever() {
	while true; do
		sleep 1
	done
}
