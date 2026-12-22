# Boot images for a GKI device, from a kernel this build did not produce.
#
# kernel_android.bbclass assembles the boot image inside the device's kernel
# recipe, because on a Tier B device the kernel *is* built here. A GKI device is
# the other case: the kernel is the Android Common Kernel, and it has to be
# built by Google's own Kleaf/Bazel tooling with the clang the KMI was frozen
# with. Rebuilding it with OE's cross toolchain would change the exported symbol
# CRCs under CONFIG_MODVERSIONS and the device's own stock vendor modules would
# then refuse to load - which is the whole point of the Tier A arrangement. So
# the kernel arrives as a prebuilt Image, and this class only packs it.
#
# What it produces, into DEPLOY_DIR_IMAGE:
#
#   boot-${MACHINE}-luneos.img        the kernel, plus the ramdisk unless the
#                                     device has an init_boot partition
#   init_boot-${MACHINE}-luneos.img   the ramdisk, only when it has one
#   boot-${MACHINE}-luneos-debug.img  self-contained kernel+ramdisk carrying
#                                     ANDROID_BOOTIMG_DEBUG_CMDLINE, for
#                                     "fastboot boot" - never flashed
#   avb-pkmd-${MACHINE}.bin           only when the boot images are signed
#                                     (AVB_SIGNING_KEY, see below)
#
# Set in the machine configuration:
#
#   GKI_KERNEL_IMAGE            path to the prebuilt Image (see below)
#   ANDROID_BOOTIMG_INIT_BOOT   "1" on an Android-13-launch device
#   ANDROID_BOOTIMG_CMDLINE     usually empty: a GKI device's command line comes
#                               from vendor_boot and the bootloader

inherit deploy

# Where the kernel comes from.
#
# By default it is built in this tree by linux-halium-gki, which builds the
# Android Common Kernel with the Clang the KMI was frozen with - verified to
# produce a kernel the device's own stock vendor modules still load against.
# Nothing needs setting for that; MACHINE=<dev> bitbake luneos-bootimg-gki
# builds kernel and boot image together.
#
# Setting GKI_KERNEL_IMAGE overrides that with a prebuilt Image from anywhere -
# e.g. one built out of tree by luneos-bootimg-<device>'s build-bootimg.sh:
#
#   GKI_KERNEL_IMAGE = "/path/to/luneos-bootimg-bluejay/work/Image.lz4"
GKI_KERNEL_IMAGE ?= ""
GKI_KERNEL_PROVIDER ?= "linux-halium-gki"
# Which of the images the kernel build deploys to take. android14-6.1 on
# Tensor boots the lz4 one; MediaTek lk wants Image.gz, so the machine says
# which (see q25.conf). Only consulted when GKI_KERNEL_IMAGE is unset.
GKI_KERNEL_IMAGE_NAME ?= "Image.lz4"
GKI_KERNEL_DEPLOYED = "${DEPLOY_DIR_IMAGE}/${GKI_KERNEL_IMAGE_NAME}"

ANDROID_BOOTIMG_CMDLINE ?= ""
ANDROID_BOOTIMG_HEADER_VERSION ?= "4"
ANDROID_BOOTIMG_OS_VERSION ?= "0"
ANDROID_BOOTIMG_INIT_BOOT ?= "0"
ANDROID_BOOTIMG_DEBUG_CMDLINE ?= "enable_adb"

INITRAMFS_NAME ?= "initramfs-android-image-${MACHINE}.cpio.gz"

# How the ramdisk is compressed inside the boot image.
#
# "gzip" keeps initramfs-android-image's own cpio.gz, which is what bluejay and
# panther have always shipped. "lz4-legacy" decompresses it and repacks it as
# LZ4 *legacy* format.
#
# Why that is a real option and not a preference: the bootloader hands the
# kernel the vendor_boot ramdisk and this one concatenated. The kernel's
# unpacker re-detects the compressor only where a segment ENDS cleanly, and
# legacy LZ4 has no end marker: lib/decompress_unlz4.c reads on until it meets
# zero bytes, the LZ4 magic (and carries on into the next LZ4 segment), or the
# end. Straight after an lz4 vendor ramdisk it reads a gzip header as the length
# of its next block, fails with "Decoding failed", and initramfs unpacking stops
# there - with the vendor ramdisk, and its own /init, already unpacked. A gzip
# ramdisk then works only if the bootloader happens to leave zero padding in
# between. Seen on bluejay: the gzip kits boot with the Android 16 bootloader
# (presumably padding - not verified); with the Android 12 one
# (bluejay-1.1-8419703) Android's init ran instead of ours on every boot. AOSP requires them to match anyway
# ("a device that is GKI-compliant must use an lz4-compressed vendor
# ramdisk", since the generic ramdisk is lz4).
#
# It must be LEGACY lz4 (magic 02 21 4c 18), not the modern frame format
# (04 22 4d 18): lib/decompress_unlz4.c only knows the legacy magic. `lz4 -l`
# is what produces it; plain `lz4 -9` does not.
GKI_RAMDISK_COMPRESSION ?= "gzip"
DEPENDS += "${@'lz4-native' if d.getVar('GKI_RAMDISK_COMPRESSION') == 'lz4-legacy' else ''}"

# Android Verified Boot with our own key.
#
# With AVB_SIGNING_KEY (luneos-secrets: an RSA-2048 or RSA-4096 PEM) set and the machine
# giving the size of its boot partition, both boot images get an AVB hash
# footer signed with that key (lib/halium/avb.py), and avb-pkmd-${MACHINE}.bin,
# the public key in AVB form, is deployed next to them. That is half of what a
# phone needs to boot LuneOS with its bootloader locked, in the "yellow" state:
#
#   fastboot flash avb_custom_key avb-pkmd-${MACHINE}.bin
#   (the vbmeta images from meta-android/scripts/luneos-avb-vbmeta.py, which
#    re-signs the stock build's vbmeta, vbmeta_system and vbmeta_vendor and
#    chains boot to this key)
#
# This is for a device whose stock vbmeta *chains* boot (Pixels), so that
# boot's own footer is what the bootloader checks against our key. Unset, the
# boot images stay as before: no footer, verification off in vbmeta.
#
# The rollback index defaults to the build date as seconds since 1970 (UTC
# midnight), as Google's use the security patch date: a locked phone refuses
# a boot image whose index is lower than the highest it has booted at that
# location, Google's own builds included, so the index has to grow with time.
AVB_SIGNING_KEY ??= ""
GKI_BOOTIMG_AVB_PARTITION_SIZE ?= ""
GKI_BOOTIMG_AVB_ROLLBACK_INDEX ?= "${@int(__import__('calendar').timegm(__import__('time').strptime(d.getVar('DATE'), '%Y%m%d')))}"
GKI_BOOTIMG_AVB_SIGN = "${@'1' if d.getVar('AVB_SIGNING_KEY') and d.getVar('GKI_BOOTIMG_AVB_PARTITION_SIZE') else '0'}"
DEPENDS += "${@'openssl-native' if d.getVar('GKI_BOOTIMG_AVB_SIGN') == '1' else ''}"
# The key's path differs between checkouts and says nothing about the images;
# the key itself is hashed through file-checksums instead.
do_deploy[vardeps] += "GKI_BOOTIMG_AVB_SIGN GKI_BOOTIMG_AVB_PARTITION_SIZE GKI_BOOTIMG_AVB_ROLLBACK_INDEX"
do_deploy[vardepsexclude] += "AVB_SIGNING_KEY"
do_deploy[file-checksums] += "${@(d.getVar('AVB_SIGNING_KEY') + ':True') if d.getVar('GKI_BOOTIMG_AVB_SIGN') == '1' else ''}"

# The kernel lives outside the build directory, so bitbake cannot see it change
# on its own. Hashing the file itself is what makes a new kernel rebuild the
# images instead of returning a stale sstate result.
# Only when a prebuilt was actually pointed at. Left unguarded with
# GKI_KERNEL_IMAGE empty, bitbake tries to checksum "" - which resolves to
# the current directory - and warns "Unable to get checksum ... Is a
# directory" on every parse. The in-tree kernel needs no such hash: the
# do_deploy dependency below already ties the images to its task hash.
do_deploy[file-checksums] += "${@(d.getVar('GKI_KERNEL_IMAGE') + ':True') if d.getVar('GKI_KERNEL_IMAGE') else ''}"
do_deploy[depends] += "initramfs-android-image:do_image_complete"
# Only depend on the in-tree kernel when no prebuilt was pointed at, so an
# override does not drag a 2.3 GB toolchain fetch in behind it.
do_deploy[depends] += "${@'' if d.getVar('GKI_KERNEL_IMAGE') else '${GKI_KERNEL_PROVIDER}:do_deploy'}"

python do_deploy() {
    import os
    from halium.bootimg import write_bootimg_v3

    kernel = d.getVar("GKI_KERNEL_IMAGE") or d.getVar("GKI_KERNEL_DEPLOYED")
    if not os.path.exists(kernel):
        bb.fatal("Kernel image %s does not exist. It is normally built here by "
                 "%s; set GKI_KERNEL_IMAGE to use a prebuilt one instead."
                 % (kernel, d.getVar("GKI_KERNEL_PROVIDER")))

    initramfs = os.path.join(d.getVar("DEPLOY_DIR_IMAGE"), d.getVar("INITRAMFS_NAME"))
    if not os.path.exists(initramfs):
        bb.fatal("Required initramfs image %s is not available!" % initramfs)

    # Repack the ramdisk if this machine's stock chain is lz4. See
    # GKI_RAMDISK_COMPRESSION above for why legacy format specifically.
    if (d.getVar("GKI_RAMDISK_COMPRESSION") or "gzip") == "lz4-legacy":
        import gzip
        import shutil
        import subprocess
        raw = os.path.join(d.getVar("WORKDIR"), "ramdisk.cpio")
        with gzip.open(initramfs, "rb") as fi, open(raw, "wb") as fo:
            shutil.copyfileobj(fi, fo)
        packed = os.path.join(d.getVar("WORKDIR"), "ramdisk.cpio.lz4")
        subprocess.run(["lz4", "-q", "-f", "-l", "-12", raw, packed], check=True)
        os.unlink(raw)
        with open(packed, "rb") as f:
            if f.read(4) != b"\x02\x21\x4c\x18":
                bb.fatal("%s is not LZ4 legacy format - the kernel will not "
                         "unpack it. Check that this lz4 supports -l." % packed)
        bb.note("repacked ramdisk as LZ4 legacy (%d -> %d bytes)"
                % (os.path.getsize(initramfs), os.path.getsize(packed)))
        initramfs = packed

    hv = int(d.getVar("ANDROID_BOOTIMG_HEADER_VERSION"))
    osver = int(d.getVar("ANDROID_BOOTIMG_OS_VERSION"), 0)
    cmdline = d.getVar("ANDROID_BOOTIMG_CMDLINE") or ""
    machine = d.getVar("MACHINE")
    out = d.getVar("DEPLOYDIR")
    bb.utils.mkdirhier(out)

    def pack(name, **kw):
        path = os.path.join(out, name)
        write_bootimg_v3(path, header_version=hv, os_version=osver, **kw)
        bb.note("packed %s (%d bytes)" % (name, os.path.getsize(path)))

    if d.getVar("ANDROID_BOOTIMG_INIT_BOOT") == "1":
        # Android-13-launch layout: the kernel is alone in boot and the generic
        # ramdisk has its own init_boot partition. The bootloader merges
        # vendor_kernel_boot and vendor_boot underneath it, so the vendor
        # modules are still at /lib/modules for the initramfs to load.
        pack("boot-%s-luneos.img" % machine, kernel=kernel, cmdline=cmdline)
        pack("init_boot-%s-luneos.img" % machine, ramdisk=initramfs)
    else:
        pack("boot-%s-luneos.img" % machine, kernel=kernel, ramdisk=initramfs,
             cmdline=cmdline)

    # The debug image is always self-contained, even on an init_boot device:
    # it is booted out of RAM with "fastboot boot", where relying on whatever
    # init_boot currently holds would defeat the point of having it.
    debug = d.getVar("ANDROID_BOOTIMG_DEBUG_CMDLINE")
    if debug:
        pack("boot-%s-luneos-debug.img" % machine, kernel=kernel,
             ramdisk=initramfs, cmdline=(cmdline + " " + debug).strip())

    if d.getVar("GKI_BOOTIMG_AVB_SIGN") == "1":
        from halium import avb
        if d.getVar("ANDROID_BOOTIMG_INIT_BOOT") == "1":
            bb.fatal("AVB signing covers boot only; init_boot would need its own "
                     "footer and a chain for it in vbmeta (not done yet)")
        key = d.getVar("AVB_SIGNING_KEY")
        if not os.path.exists(key):
            bb.fatal("AVB_SIGNING_KEY %s does not exist" % key)
        openssl = os.path.join(d.getVar("STAGING_BINDIR_NATIVE"), "openssl")
        size = int(d.getVar("GKI_BOOTIMG_AVB_PARTITION_SIZE"), 0)
        index = int(d.getVar("GKI_BOOTIMG_AVB_ROLLBACK_INDEX"))
        for name in ("boot-%s-luneos.img" % machine, "boot-%s-luneos-debug.img" % machine):
            path = os.path.join(out, name)
            if not os.path.exists(path):
                continue
            try:
                avb.add_hash_footer(path, "boot", size, key=key,
                                    rollback_index=index, openssl=openssl)
            except ValueError as e:
                bb.fatal(str(e))
            bb.note("signed the AVB footer of %s (rollback index %d)" % (name, index))
        with open(os.path.join(out, "avb-pkmd-%s.bin" % machine), "wb") as f:
            f.write(avb.avb_public_key(key, openssl))
}

addtask deploy before do_build after do_install
