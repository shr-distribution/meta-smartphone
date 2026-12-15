# The tip of main-kernel-2025, which the common-android16-6.12 kernel manifest
# follows (it pins no commit): pahole for the android16-6.12 GKI (cubs). The
# stock cubs kernel reports CONFIG_PAHOLE_VERSION=125, and pahole's version is
# a Kconfig input on 6.12 (PAHOLE_HAS_LANG_EXCLUDE, which Rust with BTF needs),
# so the 1.23 of gs-6.1 would not reproduce the stock configuration;
# linux-halium-gki_6.12.bb checks the result.
require android-kernel-build-tools.inc

ANDROID_BUILD_TOOLS_NAME = "android16-6.12"
PV = "0+git"
SRCREV = "811c6e2938d53b3c318d7635b03931601a68c765"
