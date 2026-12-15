DESCRIPTION = "Parse the Android 'super' dynamic partition layout into a dmsetup concise table"
HOMEPAGE = "https://github.com/droidian/parse-android-dynparts"
LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://LICENSE;md5=86d3f3a95c324c9479bd8986968f4327"
SECTION = "base"

# Dynamic partitions are mandatory from Android 10: system/vendor/product become
# logical partitions inside 'super', described by a custom (non-LVM) header. The
# initramfs/host has to map them with dm-linear before anything can be mounted.
# This is the tool Droidian and UBports both use to emit the dmsetup table.

DEPENDS = "openssl"

SRC_URI = "git://github.com/droidian/parse-android-dynparts.git;branch=droidian;protocol=https \
           file://0001-Support-metadata-spanning-multiple-block-devices.patch \
           file://0002-Exit-non-zero-on-an-unknown-extent-target-type.patch \
           file://0003-Read-the-metadata-copy-of-the-slot-that-booted.patch \
"

PV = "0.1+git${SRCPV}"
# r1: 0003 (--slot) came in without a bump, so a device kept the build that
# rejects --slot while android-system's mount-android.sh, which passes it,
# was upgraded: no dynamic partitions were mapped, no vendor was mounted and
# the container's init exited (mindphone, 13 Dec 2026).
PR = "r1"
SRCREV = "b776ff276f20b91c8df4e2c84cf314ba7b7a3fb5"

S = "${UNPACKDIR}/${BB_GIT_DEFAULT_DESTSUFFIX}"

inherit cmake

# No runtime deps: the tool only prints a dmsetup concise table on stdout,
# it does not talk to device-mapper itself. The caller needs dmsetup.

# The patches above are exercised by parse-android-dynparts/tests/make-lp-metadata.py,
# which synthesises LP metadata for both the single-super and the retrofit
# multi-block-device layouts, and for A/B slots whose copies disagree after an
# update (tests/slot-test.sh, which needs no root, checks 0003 against it). It is a development aid and is not part of SRC_URI
# or the built package - it exists so the patches can be verified, and reviewed
# upstream, without an AOSP tree or a device.
