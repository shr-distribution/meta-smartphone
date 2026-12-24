# Android (14043575, +pgo, +bolt, +lto, +mlgo, based on r536225) clang version 19.0.1:
# android16-6.12 (cubs). Read from the stock cubs kernel's version string
# (6.12.81-android16-6-...-4k, cp4a.261205.008.b2 and cp4a.261105.040.d1) and
# from build.config.constants (CLANG_VERSION=r536225) at the stock commit.
# 7154d3ed, which the older Clangs share, predates it: this is the tip of the
# main-kernel-2025 branch that the common-android16-6.12 kernel manifest
# follows, whose clang-r536225 prints 19.0.1 in AndroidVersion.txt.
require android-clang.inc

ANDROID_CLANG_VERSION = "r536225"
SRCREV = "77c95e8253c2c82ffd4fee92c0ad9f5ac1e8ca04"
