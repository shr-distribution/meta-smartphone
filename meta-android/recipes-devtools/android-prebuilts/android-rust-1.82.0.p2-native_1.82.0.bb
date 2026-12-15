# rustc 1.82.0.p2: android16-6.12 (cubs). build.config.constants at the stock
# cubs kernel commit says RUSTC_VERSION=1.82.0.p2, and its IKCONFIG
# CONFIG_RUSTC_VERSION=108200. Tip of main-kernel-2025, which has 1.82.0.p2.
require android-rust.inc

ANDROID_RUST_VERSION = "1.82.0.p2"
SRCREV = "5c78b1e636b2bf68d46a6980437590fddca64147"
