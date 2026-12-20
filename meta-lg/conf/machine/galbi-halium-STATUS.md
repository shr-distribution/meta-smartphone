# galbi-d802-halium and galbi-ls980-halium port status

LG G2 (board `galbi`, `androidboot.hardware=g2`, MSM8974), 32-bit, 3.4 kernel.
Two machines, one per model, that share `include/galbi-halium.inc`:

| Machine | Model | LineageOS device | Kernel board / device trees |
|---|---|---|---|
| `galbi-d802-halium` | D802 (international) | `d802` | `MACH_MSM8974_G2_OPEN_COM`, `msm8974-g2-open_com` |
| `galbi-ls980-halium` | LS980 (Sprint) | `ls980` | `MACH_MSM8974_G2_SPR`, `msm8974-g2-spr` |

Approach: Halium with the 32-bit 16.0 GSI, as hammerhead-halium, mako-halium,
flo-halium and a3-2015-halium. No Halium 9 build of the G2 exists, so the vendor
is that of a LineageOS 18.1 (Android 11, VNDK 30) build of each model, made
Treble-shaped by `halium-legacy-vendor`.

State (20 Dec 2026): for both machines the kernel and boot image build, the
vendor image derives and passes e2fsck, and the machine's own recipes build
(android-system-image, systemd-machine-units, luneos-device-config,
initramfs-android-image; for the D802 also libhybris, bluebinder, nyx-modules,
pulseaudio-modules-droid, sensorfw). A whole image (`luneos-dev-package`) has
not been built: its task graph resolves, but the shared sstate had no current
armv7 userland, so it means compiling all of it, Chromium included. **Nothing in these machines has run on
a phone.** Everything below that is not a build result is read from the
LineageOS trees or from the images.

## Sources

- LineageOS, branch `lineage-18.1`: `android_device_lge_d802` (eb9f25177d74),
  `android_device_lge_ls980` (09ae329464d8), `android_device_lge_g2-common`
  (5e4b5a576e27), `android_kernel_lge_msm8974` (7b9e5575a4de),
  `android_external_sony_boringssl-compat` (630fc2782b39).
- TheMuppets `proprietary_vendor_lge`, branch `lineage-18.1` (baa802f19cd0):
  `d802`, `ls980`, `g2-common`.
- Built in the Halium 11 tree with those projects bound over it (bwrap; the tree
  itself is not changed): `lunch lineage_<model>-userdebug`,
  `m -k systemimage android.hardware.camera.provider@2.4-service
  android.hardware.sensors@1.0-service android.hardware.ir@1.0-service`, then
  `m snod`. The first pass stops short of the installed-files list (the ART
  APEX check fails for a 32-bit product, as on a3-2015); a second pass
  finishes it.
- Scratch tooling, not in the layer: `~/claude-scratch/g2/` on the build host
  (`build-system.sh`, `assemble-device.sh` for the device tarball,
  `bootimg-check.py`, `fullres.py` with its inputs, `test_fstab.py`, `bb.sh`
  for the isolated bitbake directory).

## Device tarballs and vendor images

Not published. The recipes take the tarballs from
`file:///home/herrie/claude-scratch/g2/out/` (`GALBI_HALIUM_DEVICE_TARBALL`):

- `halium-luneos-11.0-20261220-2-galbi-d802-halium.tar.bz2`
  (sha256 485a5de8...ce8b)
- `halium-luneos-11.0-20261220-1-galbi-ls980-halium.tar.bz2`
  (sha256 5bb14b49...f3e2)

`HALIUM_LEGACY_VENDOR_SHA256` is empty: the vendor image is derived at build
time. Copies of the derived images are next to the tarballs
(`galbi-<model>-halium-vendor.img`). Publishing them as prebuilt images needs
a GSI with a `/sns` directory and the two sensor definition links first (see below): a prebuilt vendor image goes
with the GSI as published.

## Vendor

Monolithic LineageOS build (vendor under `/system/vendor`), init scripts
already in `/vendor/etc/init/hw`. What the recipe does to it, and why, is in
`android-system-image-galbi-halium.inc`:

- **Linker shims**: g2-common's `TARGET_LD_SHIM_LIBS`, read back from the
  build's linker, become `DT_NEEDED` entries (six pairs); the seventh is for
  the `mpdecision` binary, which gets the shim by `LD_PRELOAD`.
- **Passthrough HALs**: the manifest declares the camera provider, sensors and
  IR passthrough. The three AOSP services are built with the vendor and the
  manifest calls them hwbinder.
- **Camera**: QCamera2 HAL1 with `mm-qcamera-daemon`. Five libraries have text
  relocations; the daemon and the provider preload the shim that lowers their
  target SDK (as a3-2015-halium).
- **Composer**: `hwcomposer.msm8974.so` links libhwui and libmedia; private
  `libft2.so` and `halium-legacy-shim` for the framework copies.
- **fstab**: `fstab.g2` marks `/data` `encryptable=<partition>`, which
  Android 16's libfstab rejects together with the whole file. The converter
  (revision 34) now drops full-disk encryption flags from every legacy vendor's
  fstab.
- **Sensor definitions**: the LS980 build installs `sensor_def_variable.conf`
  in `/system/etc`, which is the GSI's here; its recipe moves the file to
  `/vendor/etc`, and for both models the GSI gets two links to the files.
- **/sns**: `sensors.qcom` opens the sensor registry as `/sns/cal/sns.reg`.
  The GSI has no `/sns`, so the recipe creates the directory in it
  (`HALIUM_LEGACY_GSI_DIRS`); the converter (revision 34) leaves such a mount
  point where it is. `/firmware` goes to `/vendor/firmware_mnt`;
  `/persist-lg` (drm) and `/mpt` go into the vendor image, and no file of the
  vendor names a path under either.
- **Properties** of the old `/system/build.prop` that the vendor side reads
  (Bluetooth address path, RIL, data, audio, GPS, NFC, the LS980's `ro.cdma.*`).

Checked on the host: every undefined symbol of 31 vendor programs and the HAL
libraries they open (composer, allocator, camera provider and daemon, rild with
libril-qc-qmi-1.so, sensors, audio, Bluetooth, GNSS, NFC, OMX, keymaster, DRM
and the Qualcomm daemons) resolves against the derived D802 vendor image, the
GSI's VNDK 30 snapshot and its LLNDK (`fullres.py`; what stays unresolved is
inside the GSI's own LLNDK libraries, which the real linker resolves in the
system namespace).

Left unresolved by the converter (none expected to matter):

- `libdl_android.so` (libandroid_runtime, libgraphicsenv): the same as on
  sm-t520, a3-2015 and flo.
- `libLLVM.so` (libbccQTI.so): RenderScript only.
- `libmm-omxcore.so` (libOmxMux.so): not in the LineageOS build either.

## Kernel

`linux-lg-galbi-halium`, branch `galbi/3.4/lineage-18.1`: LineageOS'
7b9e5575a4de with 68 commits on top, listed by group in the recipe. 65 are
cherry-picked from the branches of the other 3.4 machines; three are build fixes
of this branch's own (a symbol exported twice, the LGE Bluetooth board support
made independent of `CONFIG_BT`, a section mismatch in `pm-boot`). The
configuration is `lineageos_<model>_defconfig` plus `luneos.cfg`.

**The branch is not on github.com/shr-distribution/linux yet.** It exists in
`~/claude-scratch/g2/kernel`; until it is pushed the recipe's `SRC_URI` cannot
be fetched, and the builds so far used a `SRC_URI:pn-linux-lg-galbi-halium`
override to that clone (`~/claude-scratch/g2/oe/conf/local.conf`).

Boot image, checked with `bootimg-check.py` for both models: header version 0
with the QCDT table (three device trees: board revisions 0, 0x20000, 0x20002;
platform 126, board 118 on the D802 and 114 on the LS980), base 0, kernel at
0x8000, ramdisk at 0x05000000, tags at 0x100, page size 2048, and LG's "bump"
magic after the last page, which the G2's bootloader requires of an image that
LG did not sign. About 9.1 MB of the 16 MB boot partition.

## Open, in the order a first boot would meet them

1. **Flashing**: needs a G2 with an unlocked-by-exploit bootloader as LineageOS
   requires (a "bumped" image boots only on the bootloader versions LineageOS
   lists for the model). No lk2nd: the image goes straight to `boot`.
2. **Display, USB**: the kernel keeps LineageOS' Android gadget
   (`USB_G_ANDROID`) and `CONFIG_VT` is on; untested.
3. **Wi-Fi** (BCM4335): `bcmdhd` is built in and opens
   `/system/vendor/firmware/fw_bcmdhd.bin` and `/system/vendor/etc/wifi/bcmdhd.cal`
   by path when the interface comes up; both are in the vendor image, and the
   host has `/system/vendor`. Where the driver takes its MAC address from was
   not traced.
4. **Bluetooth** (BCM4335 on a UART): the vendor's
   `android.hardware.bluetooth@1.0-service` with Broadcom's libbt-vendor, and
   bluebinder with the backports stack's `hci_vhci`. The address comes from
   `/data/misc/bluetooth/bdaddr`, which the vendor's `hwaddrs` writes from the
   misc partition. The board's rfkill switch and bluesleep are in the kernel.
5. **Sensors**: `sensors.qcom` (the registry on the `sns` partition, and
   `sensor_def_common.conf` / `sensor_def_variable.conf`, which are in
   `/vendor/etc` with links from the GSI's `/system/etc`: the only directory
   in the binary is `/etc/`), the AOSP sensors@1.0 service over
   `sensors.msm8974.so`, and sensorfw's hybris plugin on the host.
6. **Telephony**: qcril over `rild` (IRadio 1.1, slot1). No deviceinfo keys set
   for it yet; the Nexus 5 needs `deviceinfo_binder_allow_data_req="off"`.
   The LS980 is a CDMA/LTE phone (`ro.telephony.default_network=10`).
7. **NFC**: BCM2079x on the D802 (`android.hardware.nfc@1.0-impl-bcm`), PN544
   on the LS980 (`nfc_nci.msm8974`).
8. **Camera**, **audio**, **GPS**, **IR**, **vibrator** (a timed_output device,
   driven by nyx's generic haptics module), **LED**: untested.
