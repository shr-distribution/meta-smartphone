#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Re-sign a stock build's vbmeta images with the LuneOS AVB key.

For phones whose bootloader takes a user-set root of trust (Pixels:
"fastboot flash avb_custom_key <key>.pkmd.bin") and can then be locked with
our images, booting in the "yellow" state, as GrapheneOS does.

    luneos-avb-vbmeta.py --key luneos-avb.key.pem --stock <dir> \\
        --rollback-index <n> --out <dir> [--boot boot-<machine>-luneos.img]

<dir> holds the stock build's vbmeta.img and the images it chains to other
than boot (on a Pixel 6a: vbmeta_system.img, vbmeta_vendor.img), from the
factory image of the build the phone runs; with --boot also its boot.img, if
the rollback index of ours is to be checked against it. Written to --out:

  vbmeta.img      the stock descriptors - hashes of the bootloader parts,
                  dtbo, vendor_boot, vendor_dlkm, and the build's properties -
                  unchanged, with every chain partition descriptor (boot,
                  vbmeta_system, vbmeta_vendor) now naming our key, signed
                  with it
  vbmeta_*.img    each chained vbmeta with its descriptors unchanged, signed
                  with our key

boot itself is not written here: gki_bootimg.bbclass signs our boot image's
footer when AVB_SIGNING_KEY is set. Give it with --boot to check that it is
signed with the same key and that its rollback index is high enough.

Every image gets --rollback-index. A locked phone refuses a vbmeta whose
index is lower than the one stored for its location, and it stores the
highest it has booted, also from Google's own builds. So the index must be at
least the stock build's (checked here) and at least that of any newer build
the phone booted while locked; a date as seconds since 1970, as Google uses,
does that.

The partitions the descriptors hash are not read: they must be the stock
build's, unchanged, which is what flashing only boot, vbmeta* and userdata
leaves them.
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
from halium import avb  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--key", required=True, help="RSA-2048 or RSA-4096 private key (PEM)")
    ap.add_argument("--stock", required=True, help="directory with the stock vbmeta*.img")
    ap.add_argument("--rollback-index", required=True, type=int)
    ap.add_argument("--out", required=True, help="output directory")
    ap.add_argument("--boot", help="our signed boot image, to check")
    ap.add_argument("--openssl", default="openssl")
    a = ap.parse_args()

    public_key = avb.avb_public_key(a.key, a.openssl)
    stock_top = avb.parse_vbmeta(avb.read_vbmeta(os.path.join(a.stock, "vbmeta.img")))
    low = []

    def note_index(name, index):
        if a.rollback_index < index:
            low.append("%s: stock %d" % (name, index))

    note_index("vbmeta", stock_top["rollback_index"])

    descriptors = b""
    chained = []
    for tag, raw, name in stock_top["descriptors"]:
        if tag == avb.DESCRIPTOR_TAG_CHAIN_PARTITION:
            location = int.from_bytes(raw[16:20], "big")
            descriptors += avb.chain_descriptor(name, location, public_key)
            chained.append((name, location))
        else:
            descriptors += raw

    stock_chained = {}
    for name, location in chained:
        if name == "boot":
            continue
        src = os.path.join(a.stock, name + ".img")
        if not os.path.exists(src):
            sys.exit("vbmeta.img chains to %s, but %s is missing" % (name, src))
        stock = avb.parse_vbmeta(avb.read_vbmeta(src))
        note_index(name, stock["rollback_index"])
        if any(t == avb.DESCRIPTOR_TAG_CHAIN_PARTITION for t, _, _ in stock["descriptors"]):
            sys.exit("%s chains further; not handled" % src)
        stock_chained[name] = (location, stock)
    if low:
        sys.exit("--rollback-index %d is lower than %s; a locked phone that has "
                 "booted that build would refuse these images"
                 % (a.rollback_index, ", ".join(low)))

    os.makedirs(a.out, exist_ok=True)
    for name, (location, stock) in stock_chained.items():
        avb.make_vbmeta(os.path.join(a.out, name + ".img"),
                        b"".join(d for _, d, _ in stock["descriptors"]),
                        a.key, a.rollback_index,
                        stock["rollback_index_location"], 0, openssl=a.openssl)
        print("%s.img: %d descriptors, chained at rollback location %d"
              % (name, len(stock["descriptors"]), location))

    if a.boot:
        if not any(n == "boot" for n, _ in chained):
            sys.exit("the stock vbmeta does not chain boot; --boot does not apply")
        boot_blob = avb.read_vbmeta(a.boot)
        boot = avb.parse_vbmeta(boot_blob)
        if boot["algorithm"] not in (avb.ALGORITHM_SHA256_RSA2048,
                                     avb.ALGORITHM_SHA256_RSA4096) or public_key not in boot_blob:
            sys.exit("%s is not signed with %s" % (a.boot, a.key))
        stock_boot = os.path.join(a.stock, "boot.img")
        if os.path.exists(stock_boot):
            stock_index = avb.parse_vbmeta(avb.read_vbmeta(stock_boot))["rollback_index"]
            if boot["rollback_index"] < stock_index:
                sys.exit("%s has rollback index %d, lower than the stock boot's %d; "
                         "a locked phone that has booted that build would refuse it"
                         % (a.boot, boot["rollback_index"], stock_index))
        print("boot: %s is signed with this key, rollback index %d"
              % (os.path.basename(a.boot), boot["rollback_index"]))

    avb.make_vbmeta(os.path.join(a.out, "vbmeta.img"), descriptors, a.key,
                    a.rollback_index, stock_top["rollback_index_location"],
                    0, openssl=a.openssl)
    print("vbmeta.img: %d descriptors, chains %s to this key, rollback index %d"
          % (len(stock_top["descriptors"]),
             ", ".join("%s@%d" % c for c in chained), a.rollback_index))


if __name__ == "__main__":
    main()
