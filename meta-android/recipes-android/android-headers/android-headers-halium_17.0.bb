# As with 13.0, 14.0 and 16.0, this set lives on a herrie/ branch of Halium's
# android-headers repository. It was generated from a halium-17.0 tree
# (android-17.0.0_r1 with the LineageOS lineage-24.0 projects) with libhybris'
# utils/extract-headers.sh from webOS-ports/libhybris herrie/android16-tls, and
# laid over the 16.0 set, whose later fixes it keeps.
#
# Regenerating it works as for 16.0: the script needs -v 17.0.0 passed by hand,
# and system/audio_effects has to be copied in afterwards. See
# android-headers-halium_16.0.bb for why.
#
# No machine selects this yet: they all still set
# PREFERRED_VERSION_android-headers-halium = "16.0%", and nothing has been
# built against this set.
ANDROID_HEADERS_BRANCH = "herrie/halium-17.0"

require recipes-android/android-headers/android-headers.inc

SRCREV = "2506186ffb55e2c6583b59637e43a7409f15ef7d"

# Android 17 is API level 37. Only names the include/android-${ANDROID_API}
# symlink.
ANDROID_API = "37"
