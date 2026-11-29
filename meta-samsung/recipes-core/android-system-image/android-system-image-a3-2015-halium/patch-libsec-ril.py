#!/usr/bin/env python3
"""Give the mutexes of the Galaxy A3 (2015) RIL a clean pthread_mutexattr_t.

libsec-ril.so (A300FU, from the vendor image) calls pthread_mutexattr_settype()
at 11 places on a stack pthread_mutexattr_t that it never initialises: it does
not import pthread_mutexattr_init() at all. The Android 16 bionic of the GSI
reads more of the attr than the type, and what is left on the stack turns the
"recursive" list mutexes into plain ones. The RIL's start-up thread then locks
one of them a second time (Registrant::Register -> Registrant::IsExist ->
List::GetHeadPosition, from GsmPowerManager::Initialize) and waits for ever, and
the RIL answers every request with RADIO_NOT_AVAILABLE.

At each call the attr is in r0 and the type in r1 (AAPCS), so every
"blx pthread_mutexattr_settype@plt" becomes
    str  r1, [r0]     @ *attr = type: an attr holding only the type
    movs r0, #0       @ settype's return value
which is what pthread_mutexattr_init() followed by settype() gives. The input
is checked against the one known library, and each site against the call it
replaces, so any other file is refused rather than damaged.

Usage: patch-libsec-ril.py <in> <out>
"""
import hashlib
import struct
import sys

ORIG_SHA256 = "3689eee0f15aa3e5ff264ab220e5eeea07c767273c0c2a72d2a8bacd1ff0157c"
PATCHED_SHA256 = "3534601900f9104fdb73854cfdd2a9874b82ba1765f8ccc2a7b1a79cccb79879"
PLT_SETTYPE = 0xea294
# File offsets, equal to the addresses: the text segment is loaded at offset 0, vaddr 0.
SITES = [0xeb7e0, 0xec2ba, 0xec306, 0xed070, 0xf4a72, 0xf8078, 0xf84e6,
         0x1a3ed4, 0x1c3068, 0x1cc6f6, 0x1e1f9c]
REPLACEMENT = bytes.fromhex("01600020")   # 0x6001 str r1,[r0]; 0x2000 movs r0,#0


def blx_target(data, off):
    """Target of a Thumb-2 BLX <imm> (encoding T2) at off, or None if it is not one."""
    h1, h2 = struct.unpack_from("<HH", data, off)
    if (h1 & 0xf800) != 0xf000 or (h2 & 0xd001) != 0xc000:
        return None
    s = (h1 >> 10) & 1
    j1, j2 = (h2 >> 13) & 1, (h2 >> 11) & 1
    i1, i2 = 1 - (j1 ^ s), 1 - (j2 ^ s)
    imm = (s << 24) | (i1 << 23) | (i2 << 22) | ((h1 & 0x3ff) << 12) | ((h2 & 0x7fe) << 1)
    if s:
        imm -= 1 << 25
    return ((off + 4) & ~3) + imm


def main(src, dst):
    data = bytearray(open(src, "rb").read())
    if hashlib.sha256(data).hexdigest() != ORIG_SHA256:
        sys.exit("%s: not the known libsec-ril.so (sha256 mismatch), not patching" % src)
    for off in SITES:
        target = blx_target(data, off)
        if target != PLT_SETTYPE:
            sys.exit("0x%x is not a call to pthread_mutexattr_settype@plt" % off)
        data[off:off + 4] = REPLACEMENT
    if hashlib.sha256(data).hexdigest() != PATCHED_SHA256:
        sys.exit("patched library has an unexpected sha256")
    with open(dst, "wb") as f:
        f.write(data)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
