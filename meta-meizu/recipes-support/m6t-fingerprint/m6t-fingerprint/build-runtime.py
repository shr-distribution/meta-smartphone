#!/usr/bin/env python3
"""Collect the 64-bit Android runtime of the M6T's fingerprint programs.

This made the tarball that m6t-fingerprint_1.0.bb packages; bitbake does not run it.

  STOCK  the /system tree of the phone's own firmware (Flyme for the M1811, Android 7)
  A9     out/target/product/M6T/system of its Halium 9 build, after
         m android.hardware.biometrics.fingerprint@2.1-service \\
           android.hardware.gatekeeper@1.0-service android.hardware.gatekeeper@1.0-impl
  SHIM   libfpprops.so, from fpprops.c next to this file:
         clang --target=aarch64-linux-android24 -O2 -Wall -Wextra -fPIC -ffreestanding -fno-stack-protector \\
           -c -o fpprops.o fpprops.c
         aarch64-linux-android-ld -shared -soname libfpprops.so --hash-style=both -z noexecstack \\
           -o libfpprops.so fpprops.o
  OUT    an empty directory

build-runtime.py STOCK A9 OUT SHIM
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 -C OUT -c . | gzip -n > M6T-fingerprint-runtime.tar.gz
"""
import os, re, shutil, subprocess, sys
V, S, OUT, SHIM = sys.argv[1:5]  # stock system tree, Android 9 build, destination, property shim
A7 = ("libcrypto.so", "libhardware.so", "libkeymaster1.so", "libkeymaster_messages.so", "libkeystore_binder.so",
      "liblzma.so", "libprotobuf-cpp-lite.so", "libsoftkeymaster.so", "libsoftkeymasterdevice.so")
libdirs = [(S + "/lib64", "system/lib64"), (V + "/lib64", "system/lib64"),
           (V + "/vendor/lib64", "vendor/lib64")]
progs = [(V + "/vendor/bin/teei_daemon", "vendor/bin/teei_daemon"),
         (S + "/vendor/bin/hw/android.hardware.biometrics.fingerprint@2.1-service",
          "vendor/bin/hw/android.hardware.biometrics.fingerprint@2.1-service"),
         (V + "/lib64/hw/fingerprint.default.so", "system/lib64/hw/fingerprint.default.so"),
         (S + "/vendor/bin/hw/android.hardware.gatekeeper@1.0-service", "vendor/bin/hw/android.hardware.gatekeeper@1.0-service"),
         (S + "/vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl.so", "vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl.so"),
         (V + "/vendor/lib64/hw/gatekeeper.mt6750.so", "vendor/lib64/hw/gatekeeper.default.so"),
         (S + "/bin/linker64", "system/bin/linker64"), (S + "/bin/toybox", "system/bin/toybox"),
         (SHIM, "system/lib64/libfpprops.so")]
def needed(p):
    t = subprocess.run(["readelf", "-d", p], capture_output=True, text=True).stdout
    return re.findall(r"NEEDED.*\[(.*)\]", t)
def put(src, dst):
    d = os.path.join(OUT, dst)
    os.makedirs(os.path.dirname(d), exist_ok=True)
    shutil.copyfile(src, d)
    os.chmod(d, 0o755 if "/bin/" in dst else 0o644)
todo, seen, missing = [], set(), set()
for s, d in progs:
    put(s, d); todo += needed(s)
while todo:
    n = todo.pop()
    if n in seen: continue
    seen.add(n)
    use = [(b + "/" + n, d + "/" + n) for b, d in libdirs if os.path.exists(b + "/" + n)][:1]
    if n in A7: use.append((V + "/lib64/" + n, "vendor/lib64/fp_a7/" + n))
    if not use: missing.add(n); continue
    for s, d in use:
        put(s, d); todo += needed(s)
# The library asks Android's power service whether the screen is on. LuneOS has no
# such service, so every authenticate() sat in getService() for its full 5 s
# before the sensor listened. Return the "unknown" (-1) it ended up with at once.
SCREEN_FN, SCREEN_OLD = 0x2fdd0, bytes.fromhex("fd7bbba9fd030091")  # stp x29,x30,[sp,#-80]!; mov x29,sp
SCREEN_NEW = bytes.fromhex("00008012c0035fd6")  # mov w0,#-1; ret
p = OUT + "/system/lib64/libgf_hal.so"
b = bytearray(open(p, "rb").read())
sym = subprocess.run(["readelf", "-Ws", "--dyn-syms", p], capture_output=True, text=True).stdout
assert re.search(r"0*%x .* gf_is_screen_interactive$" % SCREEN_FN, sym, re.M), "gf_is_screen_interactive moved"
assert b[SCREEN_FN:SCREEN_FN + 8] == SCREEN_OLD, "libgf_hal.so is not the known one"
b[SCREEN_FN:SCREEN_FN + 8] = SCREEN_NEW
open(p, "wb").write(b)
for f in ("soter.raw", "alipayapp", "fp_server"): put(V + "/vendor/thh/" + f, "vendor/thh/" + f)
for d in ("dev", "proc", "run", "sys", "tmp", "data", "system/etc"): os.makedirs(os.path.join(OUT, d), exist_ok=True)
os.symlink("/vendor", OUT + "/system/vendor")
assert all(os.path.exists(OUT + "/" + d) for _, d in progs)
print("missing:", sorted(missing))
