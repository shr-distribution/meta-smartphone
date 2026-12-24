# SPDX-License-Identifier: MIT
#
# An unsigned AVB hash footer for a boot image - what `avbtool add_hash_footer
# --partition_name boot --partition_size N` writes when it is given no key.
#
# Some vendors chain `boot` from the top-level vbmeta (a chain descriptor with
# its own rollback location) instead of describing it with a hash descriptor,
# and their boot images carry a footer and vbmeta struct of their own. A boot
# image written by kernel_android.bbclass has neither. libavb itself skips
# chained partitions once the top-level vbmeta has verification disabled, but
# a bootloader may read the boot footer on its own account, outside libavb,
# and that is not worth finding out on hardware: a device whose stock boot
# image has one gets one here too. UBports' build tools do the same on the same devices.
#
# The footer is unsigned (algorithm NONE): it satisfies a parser, not a
# signature check, so verification still has to be disabled in the top-level
# vbmeta (flags 2 or 3).
#
# Its own vbmeta struct says so too (flags 2, verification disabled), because
# on some devices it *is* the top-level vbmeta. The original Unihertz Titan
# (MT6771, Android 10) has no vbmeta partition: lk takes the top-level vbmeta
# from boot's footer, and stock's lists hash descriptors for boot, dtbo and
# recovery. Ours listed only boot, with flags 0, so a recovery boot (Volume Up)
# found no descriptor for "recovery" and lk hung on the logo until its
# watchdog reset the phone - and fastboot, reached from recovery's menu, went
# with it. With flags 2 libavb loads a requested partition without one.
# Measured 15 Nov 2026: recovery came up as soon as only this word changed.
# libavb reads the flags of the top-level vbmeta only, so where boot is
# chained from a vbmeta partition (Titan Pocket, Titan Slim) they change
# nothing.
#
# The layout is external/avb/libavb/avb_footer.h, avb_vbmeta_image.h and
# avb_hash_descriptor.h, all big-endian. Byte-identical to avbtool 1.3.0
# (external/avb main) run with --salt set to the image's SHA-256 and --flags 2.

#
# Signed (algorithm SHA256_RSA4096): given a key, add_hash_footer() signs the
# footer's vbmeta instead, with flags 0, and make_vbmeta() writes a signed
# top-level or chained vbmeta image. This is for phones whose bootloader takes
# a user-set root of trust ("fastboot flash avb_custom_key", Pixels) and can
# then be locked with our images, booting in the "yellow" state. The key is an
# RSA-2048 or RSA-4096 PEM (luneos-secrets, AVB_SIGNING_KEY); the RSA operation
# is done by
# the openssl command, as avbtool does it, so no Python crypto module is
# needed. Byte-identical to avbtool 1.3.0's add_hash_footer and
# make_vbmeta_image with the same salt, key, rollback index and descriptors.

import hashlib
import struct
import subprocess

BLOCK_SIZE = 4096
FOOTER_SIZE = 64
RELEASE_STRING = b"avbtool 1.3.0"
AVB_VBMETA_IMAGE_FLAGS_VERIFICATION_DISABLED = 2

ALGORITHM_NONE = 0
ALGORITHM_SHA256_RSA2048 = 1
ALGORITHM_SHA256_RSA4096 = 2
_SHA256_SIZE = 32
# AVB's algorithm type and RSA signature size, keyed by the modulus bit length.
# RSA-4096 is what the Pixels take as avb_custom_key; RSA-2048 is for a
# bootloader that keeps a 2048-bit root of trust (an MTK lk with a 256-byte
# modulus slot, say).
_RSA_ALGORITHM = {2048: (ALGORITHM_SHA256_RSA2048, 256),
                  4096: (ALGORITHM_SHA256_RSA4096, 512)}

DESCRIPTOR_TAG_PROPERTY = 0
DESCRIPTOR_TAG_HASHTREE = 1
DESCRIPTOR_TAG_HASH = 2
DESCRIPTOR_TAG_KERNEL_CMDLINE = 3
DESCRIPTOR_TAG_CHAIN_PARTITION = 4


def _descriptor(tag, body):
    # num_bytes_following counts the padding that makes the whole descriptor,
    # 16-byte tag/length prefix included, a multiple of 8.
    body += b"\0" * (-(16 + len(body)) % 8)
    return struct.pack(">QQ", tag, len(body)) + body


def _hash_descriptor(partition_name, image_size, salt, digest):
    name = partition_name.encode()
    body = struct.pack(">Q32sIIII60x", image_size, b"sha256",
                       len(name), len(salt), len(digest), 0)
    return _descriptor(DESCRIPTOR_TAG_HASH, body + name + salt + digest)


def chain_descriptor(partition_name, rollback_index_location, public_key):
    """A chain partition descriptor: partition_name carries its own vbmeta,
    signed by public_key (AVB form, see avb_public_key), whose rollback index
    is kept at rollback_index_location."""
    name = partition_name.encode()
    body = struct.pack(">IIII60x", rollback_index_location, len(name),
                       len(public_key), 0)
    return _descriptor(DESCRIPTOR_TAG_CHAIN_PARTITION, body + name + public_key)


def property_descriptor(key, value):
    key = key.encode()
    value = value.encode() if isinstance(value, str) else value
    body = struct.pack(">QQ", len(key), len(value)) + key + b"\0" + value + b"\0"
    return _descriptor(DESCRIPTOR_TAG_PROPERTY, body)


def _run_openssl(openssl, args, data=None):
    try:
        return subprocess.run([openssl] + args, input=data, check=True,
                              stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE).stdout
    except FileNotFoundError as e:
        raise ValueError("%s not found: signing needs the openssl command" % openssl) from e
    except subprocess.CalledProcessError as e:
        raise ValueError("openssl %s failed: %s" % (" ".join(args),
                                                     e.stderr.decode(errors="replace").strip())) from e


def _rsa_modulus(key, openssl):
    out = _run_openssl(openssl, ["rsa", "-in", key, "-noout", "-modulus"]).decode()
    if not out.startswith("Modulus="):
        raise ValueError("%s: no RSA modulus in openssl's output" % key)
    n = int(out.strip().split("=", 1)[1], 16)
    bits = n.bit_length()
    if bits not in _RSA_ALGORITHM:
        raise ValueError("%s is a %d-bit RSA key; AVB signing here takes RSA-%s"
                         % (key, bits,
                            " or RSA-".join(str(b) for b in sorted(_RSA_ALGORITHM))))
    return n, bits


def avb_public_key(key, openssl="openssl"):
    """The public half of an RSA key in AVB's form (what avbtool
    extract_public_key writes, and what avb_custom_key and chain descriptors
    hold): key size, -1/n[0] mod 2^32, n and R^2 mod n, all big-endian."""
    n, bits = _rsa_modulus(key, openssl)
    n0inv = 2 ** 32 - pow(n, -1, 2 ** 32)
    rr = pow(2, 2 * bits, n)
    size = bits // 8
    return (struct.pack(">II", bits, n0inv)
            + n.to_bytes(size, "big") + rr.to_bytes(size, "big"))


def _vbmeta(descriptors, key=None, rollback_index=0, flags=0,
            rollback_index_location=0, openssl="openssl"):
    """A vbmeta struct around descriptors: unsigned (algorithm NONE) without a
    key, else signed with it."""
    public_key = avb_public_key(key, openssl) if key else b""
    aux = descriptors + public_key
    aux += b"\0" * (-len(aux) % 64)
    if key:
        bits = struct.unpack(">I", public_key[:4])[0]
        algorithm, signature_size = _RSA_ALGORITHM[bits]
        auth_size = _SHA256_SIZE + signature_size
        auth_size += -auth_size % 64
        hash_size = _SHA256_SIZE
    else:
        algorithm = ALGORITHM_NONE
        auth_size = hash_size = signature_size = 0
    # libavb 1.2 brought rollback index locations in the header; avbtool asks
    # for it only when one is used.
    minor = 2 if rollback_index_location else 0
    header = struct.pack(
        ">4sIIQQI"         # magic, libavb version, auth size, aux size, algorithm
        "QQQQQQQQ"         # hash, signature, public key, key metadata: offset/size
        "QQ"               # descriptors offset/size within aux
        "QII"              # rollback index, flags, rollback index location
        "48s80x",          # release string, reserved
        b"AVB0", 1, minor, auth_size, len(aux), algorithm,
        # The key follows the descriptors in aux; the (empty) key metadata
        # follows the key. Without a key both still get an offset, just past
        # the descriptors, because that is where avbtool puts them.
        0, hash_size, hash_size, signature_size,
        len(descriptors), len(public_key),
        len(descriptors) + len(public_key), 0,
        0, len(descriptors),
        rollback_index, flags, rollback_index_location,
        RELEASE_STRING)
    assert len(header) == 256
    if not key:
        return header + aux
    signed = header + aux
    digest = hashlib.sha256(signed).digest()
    # PKCS #1 v1.5 with SHA-256, which is AVB's SHA256_RSA2048/4096 padding.
    signature = _run_openssl(openssl, ["dgst", "-sha256", "-sign", key], signed)
    if len(signature) != signature_size:
        raise ValueError("openssl gave a %d-byte signature, not %d"
                         % (len(signature), signature_size))
    auth = digest + signature
    auth += b"\0" * (auth_size - len(auth))
    return header + auth + aux


def _vbmeta_unsigned(descriptors):
    return _vbmeta(descriptors, flags=AVB_VBMETA_IMAGE_FLAGS_VERIFICATION_DISABLED)


def add_hash_footer(path, partition_name, partition_size, key=None,
                    rollback_index=0, props=(), openssl="openssl"):
    """Turn the image at path into a partition_size image with a footer.

    Without a key the footer's vbmeta is unsigned and says verification is
    disabled (see above). With one it is signed, flags 0, with
    rollback_index and the (name, value) pairs in props as property
    descriptors.

    The salt is the image's own SHA-256 rather than random bytes, so the same
    input always produces the same output.
    """
    with open(path, "rb") as f:
        image = f.read()
    original_size = len(image)

    salt = hashlib.sha256(image).digest()
    digest = hashlib.sha256(salt + image).digest()
    # The hash descriptor first, then the properties, as avbtool orders them.
    descriptors = _hash_descriptor(partition_name, original_size, salt, digest)
    descriptors += b"".join(property_descriptor(k, v) for k, v in props)
    if key:
        vbmeta = _vbmeta(descriptors, key, rollback_index, 0, 0, openssl)
    else:
        if props or rollback_index:
            raise ValueError("props and a rollback index need a key")
        vbmeta = _vbmeta_unsigned(descriptors)

    vbmeta_offset = original_size + (-original_size % BLOCK_SIZE)
    padded_vbmeta = vbmeta + b"\0" * (-len(vbmeta) % BLOCK_SIZE)
    needed = vbmeta_offset + len(padded_vbmeta) + BLOCK_SIZE
    if needed > partition_size:
        raise ValueError("%s is %d bytes; with its AVB footer it needs %d, but "
                         "the %s partition is %d" % (path, original_size, needed,
                                                     partition_name, partition_size))

    footer = struct.pack(">4sIIQQQ28x", b"AVBf", 1, 0,
                         original_size, vbmeta_offset, len(vbmeta))
    with open(path, "wb") as f:
        f.write(image)
        f.write(b"\0" * (vbmeta_offset - original_size))
        f.write(padded_vbmeta)
        f.truncate(partition_size - FOOTER_SIZE)
        f.seek(partition_size - FOOTER_SIZE)
        f.write(footer)


def read_vbmeta(path):
    """The vbmeta struct of a vbmeta image, or of an image with a footer."""
    with open(path, "rb") as f:
        data = f.read()
    if len(data) >= FOOTER_SIZE and data[-FOOTER_SIZE:-FOOTER_SIZE + 4] == b"AVBf":
        _, _, _, _, offset, size = struct.unpack(">4sIIQQQ28x", data[-FOOTER_SIZE:])
        data = data[offset:offset + size]
    if data[:4] != b"AVB0":
        raise ValueError("%s has no vbmeta" % path)
    return data


def parse_vbmeta(blob):
    """The header fields of a vbmeta struct that matter for re-signing it, and
    its descriptors as (tag, raw bytes, partition name or None)."""
    (magic, major, _minor, auth_size, aux_size, algorithm,
     _, _, _, _, _, _, _, _, desc_off, desc_size,
     rollback_index, flags, location, release) = struct.unpack_from(
        ">4sIIQQIQQQQQQQQQQQII48s", blob)
    if magic != b"AVB0" or major != 1:
        raise ValueError("not a libavb 1.x vbmeta struct")
    aux = blob[256 + auth_size:256 + auth_size + aux_size]
    raw = aux[desc_off:desc_off + desc_size]
    descriptors = []
    pos = 0
    while pos < len(raw):
        tag, following = struct.unpack_from(">QQ", raw, pos)
        d = raw[pos:pos + 16 + following]
        name = None
        if tag == DESCRIPTOR_TAG_HASH:
            # avb_hash_descriptor.h: image_size, hash_algorithm[32], then
            # partition_name_len; 116 fixed bytes after the tag/length.
            name_len, = struct.unpack_from(">I", d, 16 + 8 + 32)
            name = d[16 + 116:16 + 116 + name_len].decode()
        elif tag == DESCRIPTOR_TAG_HASHTREE:
            # avb_hashtree_descriptor.h: dm_verity_version, image_size,
            # tree_offset, tree_size, data/hash block size, fec_num_roots,
            # fec_offset, fec_size, hash_algorithm[32], then
            # partition_name_len; 164 fixed bytes after the tag/length.
            name_len, = struct.unpack_from(">I", d, 16 + 88)
            name = d[16 + 164:16 + 164 + name_len].decode()
        elif tag == DESCRIPTOR_TAG_CHAIN_PARTITION:
            # avb_chain_partition_descriptor.h: rollback_index_location,
            # partition_name_len, ...; 76 fixed bytes after the tag/length.
            name_len, = struct.unpack_from(">I", d, 16 + 4)
            name = d[16 + 76:16 + 76 + name_len].decode()
        descriptors.append((tag, d, name))
        pos += 16 + following
    return {"algorithm": algorithm, "rollback_index": rollback_index,
            "flags": flags, "rollback_index_location": location,
            "release": release.rstrip(b"\0").decode(errors="replace"),
            "descriptors": descriptors}


def make_vbmeta(path, descriptors, key, rollback_index,
                rollback_index_location=0, flags=0, padding=BLOCK_SIZE,
                openssl="openssl"):
    """Write a signed vbmeta image (top-level, or a chained one such as
    vbmeta_system) holding the raw descriptors, padded to a multiple of
    padding bytes as avbtool make_vbmeta_image --padding_size does."""
    vbmeta = _vbmeta(descriptors, key, rollback_index, flags,
                     rollback_index_location, openssl)
    vbmeta += b"\0" * (-len(vbmeta) % padding)
    with open(path, "wb") as f:
        f.write(vbmeta)
