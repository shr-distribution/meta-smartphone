# The Sprint model: lineage_ls980, device/lge/ls980.
COMPATIBLE_MACHINE = "^galbi-ls980-halium$"

# 20261220-1: built 20 Dec 2026 from device/lge/ls980 09ae329464d8, device/lge/g2-common 5e4b5a576e27,
# proprietary_vendor_lge baa802f19cd0 and boringssl-compat 630fc2782b39.
# Published in the halium-luneos-20261108 release of webOS-ports/halium-images.
GALBI_HALIUM_DEVICE_TARBALL ?= "https://github.com/webOS-ports/halium-images/releases/download/halium-luneos-20261108/halium-luneos-11.0-20261220-1-galbi-ls980-halium.tar.bz2"
HALIUM_LEGACY_DEVICE_SHA256 = "5bb14b496782e4ba6433e065c4b108bc8823cedbf820065a6e59be095f69f3e2"

require android-system-image-galbi-halium.inc

# device/lge/ls980 installs its sensor definitions in /system/etc, where the D802's go to /vendor/etc.
# /system is the GSI's here, so the file moves to the vendor image; the .inc links it from the GSI.
HALIUM_LEGACY_COPY_FILES += "/system/etc/sensor_def_variable.conf:/etc/sensor_def_variable.conf"
