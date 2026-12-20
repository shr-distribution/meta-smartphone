FILESEXTRAPATHS:prepend := "${THISDIR}/${PN}:"

COMPATIBLE_MACHINE:sargo = "^sargo$"
COMPATIBLE_MACHINE:sunfish = "^sunfish$"
COMPATIBLE_MACHINE:bramble = "^bramble$"

# bluejay (Pixel 6a): keep the LuneOS rootfs in a logical partition inside
# "super" so a fastboot flashing lock/unlock wipe of userdata leaves it intact,
# and reformat the wiped userdata on the next boot so the device heals itself.
# Both patches are inert unless systempart=super-offset: is on the cmdline, so
# they change nothing for any other machine. They need the matching super
# layout and the systempart=super-offset:<offset>:<size> boot argument to take
# effect; without those the data partition and boot are unchanged.
SRC_URI:append:bluejay = " \
    file://0008-halium-bluejay-mount-the-rootfs-from-super-by-offset.patch \
    file://0009-halium-bluejay-format-a-blank-userdata-after-wipe.patch \
"
