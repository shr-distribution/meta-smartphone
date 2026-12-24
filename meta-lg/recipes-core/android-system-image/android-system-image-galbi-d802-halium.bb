# The international model: lineage_d802, device/lge/d802.
COMPATIBLE_MACHINE = "^galbi-d802-halium$"

# 20261220-2: built 20 Dec 2026 from device/lge/d802 eb9f25177d74, device/lge/g2-common 5e4b5a576e27,
# proprietary_vendor_lge baa802f19cd0 and boringssl-compat 630fc2782b39.
# Published in the halium-luneos-20261108 release of webOS-ports/halium-images.
GALBI_HALIUM_DEVICE_TARBALL ?= "https://github.com/webOS-ports/halium-images/releases/download/halium-luneos-20261108/halium-luneos-11.0-20261220-2-galbi-d802-halium.tar.bz2"
HALIUM_LEGACY_DEVICE_SHA256 = "485a5de87d0c49b27edb97390f127a2794129d40331fac48d56bac760186ce8b"

require android-system-image-galbi-halium.inc
