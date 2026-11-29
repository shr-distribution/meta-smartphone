# module-droid-hidl spawns /usr/libexec/audiosystem-passthrough/audiosystem-passthrough,
# but the recipe only has a build-time DEPENDS on it, so images carried the module
# without its helper (as on the SM-T220, see meta-samsung).
#
# On the Pixel 3a the helper is what gives IMS calls their audio: in "qti" mode it
# registers the IQcRilAudio callback with qcrild, which then hands the VoLTE voice
# session (vsid, call_state) to the audio HAL through it. Without it, VoLTE calls
# through ofono-binder-plugin-ext-qti connected with no audio either way; with it
# installed both sides heard each other (29 Nov 2026, Odido).
RDEPENDS:${PN}:append:sargo = " audiosystem-passthrough"

# A new version, so an upgrade pulls the helper in on phones that already have the module.
PR:append:sargo = ".1"
