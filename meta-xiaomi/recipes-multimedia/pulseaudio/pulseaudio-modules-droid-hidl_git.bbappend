# module-droid-hidl spawns /usr/libexec/audiosystem-passthrough/audiosystem-passthrough,
# but the recipe only has a build-time DEPENDS on it, so images carried the module
# without its helper (as on the SM-T220, see meta-samsung).
#
# The Mi A1's vendor registers vendor.qti.hardware.radio.am@1.0::IQcRilAudio, as the
# Pixel 3a's does. There the helper ("qti" mode) is what gives VoLTE calls their audio:
# qcrild hands the voice session to the audio HAL through the callback it registers.
# Not yet tested on the Mi A1.
RDEPENDS:${PN}:append:tissot-halium = " audiosystem-passthrough"

# A new version, so an upgrade pulls the helper in on phones that already have the module.
PR:append:tissot-halium = ".1"
