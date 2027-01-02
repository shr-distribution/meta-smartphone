# SM-T713 (gts28vewifi) port status

Samsung Galaxy Tab S2 8.0 Wi-Fi, 2016 (SM-T713, codename `gts28vewifi`). Qualcomm MSM8976 (Snapdragon 652), Adreno 510,
64-bit, Samsung's 3.10 kernel.
Approach: Halium with the arm64 GSI over a vendor converted from LineageOS 18.1, modelled on `a3-2015-halium` (Samsung boot
image) and `bullhead-halium` (64-bit, 3.10, converted vendor).

State (2 Jan 2027): LuneOS runs on one tablet (board revision 5), first started on 29 Dec 2026. Nobody else has tried it.
The SM-T813 (`gts210vewifi`) and the LTE models are other devices: do not install this on them.

## What works, tried on the tablet

| Part | State |
|---|---|
| Display, touch, rotation | work, all four sides |
| Wi-Fi | works on 5 GHz, WPA2, also with connman's own MAC address per network |
| Bluetooth | starts and finds devices; pairing not tried |
| Speaker, microphone | work; microphone raised by 8 dB |
| Cameras | pictures with both; video recording not tried |
| Fingerprint | works |
| Hardware keys and their lights | work |
| Video decoding and encoding on the chip | work with a 720p H.264 test in GStreamer; not tried in the video app |
| Accelerometer | works |
| Light sensor, automatic brightness | work. `deviceinfo_als_calibration` comes from one reading against a light meter app on a phone (245 lux, sensor 18 to 19); bright light is not checked |
| Brightness | full range since kernel patches 0030 to 0032: it stuck when something other than the power key woke the screen from Glance, lagged behind the slider, and did not change above 72 % |
| Glance (always-on display) | works. After a suspend with the panel on, the display driver did not restore the second DSI link and the shared DSI PHY regulator (kernel patches 0028 and 0029). On battery: 18 suspends in about 14 minutes, no display fault. A whole night with it, and its battery use, are not tested |
| Compass | gives values; direction not checked |
| Suspend | works: 100 % to 92 % in 8 1/4 h with the screen off |
| GPS | receiver runs; **no position yet**. Tried indoors only, one satellite at most |
| Waydroid | switched off in the deviceinfo (3.10 has no binderfs). The kernel has the anbox binder nodes; not tried |

SELinux is permissive.

## Hardware facts

| Fact | Value | Source |
|---|---|---|
| Panel | 1536x2048, native portrait, split DSI, 122x163 mm, 320 ppi | kernel panel dtsi, tablet |
| Touch | Synaptics DSX2, 1536x2048 | r05 dtsi |
| Board ids | `<8 0>`, `<8 1>`, `<8 4>`, `<8 5>` (r00, r01, r04, r05) | kernel dts |
| SoC id | 278, revision 0x10001 | msm8976-v1.1.dtsi |
| Boot image | header v0, base 0x80000000, page 2048, ramdisk offset 0x02000000, tags offset 0x01E00000, QCDT table, `SEANDROIDENFORCE` at the end | BoardConfigCommon.mk, boot.img of LineageOS |
| Partitions | boot and recovery 32 MiB each, userdata 25653228 KiB (32 GB model) | tablet |
| Wi-Fi, Bluetooth | QCA6174: SDIO (qcacld-2.0, built in) and UART ttyHS0 | tablet |

## Sources

- Kernel: github.com/ttabouch12/android_kernel_samsung_msm8976, branch `t813-performance`, with the patches in the recipe.
  Its device trees for this tablet are those of the LineageOS 18.1 boot image, except for the highest brightness level (patch 0032).
- Vendor: retiredtab's LineageOS 18.1, `lineage-18.1-20260804-UNOFFICIAL-gts28vewifi.zip`, sha256
  `03157d16287ca4c16ed7375726ee7f4cffd0e8f6323aa5500ed7d36ebde47d26`, from the XDA thread "[UNOFFICIAL][ROM]BETA LineageOS
  18.1 for SM-T713". The device tarball is its system.img, packed unchanged.

## Kernel

- GCC 15 needs the flags in `KCFLAGS`. Without them it merges small stores into unaligned ones, which fault on Device memory
  (the first start died at 0.46 s), and drops the end check of loops that read past their tables (0.98 s, in diag; patch 0014).
- journald read the fuel gauge's uevent in an endless loop, as a failed `energy_now` was logged on that device, and LuneOS never
  got to the UI: patches 0015 and 0016.
- renameat2 and execveat are missing in this tree, and the Android 16 GSI needs them: patches 0011 and 0012.
- Without a blkio policy, changing the I/O scheduler of mmcblk0 at run time crashed the kernel. Patch 0025 should fix that;
  changing it has not been tried again.
- No memory cgroup controller: mm/memcontrol.c of this tree does not compile.
- A restart with the USB cable in ended in charging mode; patch 0022.

- The panel's own low-power mode (ALPM) does not work: with `samsung,panel-lpm-enable` set, the screen stayed blank, also after waking,
  until the tablet was restarted with the old kernel. Glance does not need it.

## Vendor, what the conversion needed

The reasons are in the comments of `android-system-image-gts28vewifi.bb`. In short:

- The Adreno 510 only maps GPU buffers below 3 GB, so the browser engine must not reserve the low 4 GB
  (`/etc/webruntime/no-low-4gb-reservation`, as on bullhead).
- Sound: the DSP's firmware is on the modem partition, and ueventd has to be told to look there. Android's `alsactl restore` rule set
  the speaker 21 dB too low; an empty rule replaces it.
- Wi-Fi: the built-in driver unloaded itself when its last interface went down (0018), and changed a MAC address on the host only
  (0020).
- Bluetooth: `vendor.qcom.bluetooth.soc=rome` and the firmware path were lost in the conversion.
- Cameras: three patched libraries, a small libandroid.so for the daemon, and the shared Android 9 provider service.
  The camera list was sometimes empty at first, as the HAL is slower than the camera service; gts28vewifi-cameras.service waits for it.
- Fingerprint: needs Qualcomm's Gatekeeper (its generic service comes from bullhead's published vendor image) and patch 0026.
- Sleep: multicast DNS woke the tablet about every 6 s; avahi is stopped while the screen is off.
- LineageOS's `vendor_flash_recovery` service would write its own recovery over TWRP, and its fstab can format userdata. The recipe
  removes both. Check that again when the vendor changes.

## Installing

**This erases everything on the tablet.** Make a backup first. The way back, restoring a backup or stock firmware, has not been
tested. It was installed by hand from TWRP 3.6.2_9-0, which the ROM's author asks for; there is no tested installer zip.

1. In TWRP, format userdata. Its mke2fs (1.42.9) makes a file system this kernel can read.
2. Unpack the rootfs tarball to `/data/luneos`, and link `/data/halium-rootfs` to `luneos`.
   Do not use TWRP's own tar: it cannot store the long paths of this image, and the tablet ran out of memory. LuneOS's GNU tar,
   copied to /tmp with its loader and libraries, works.
3. Write the kernel recipe's `Image.gz-*.fastboot` to the boot partition. It has the QCDT table the bootloader needs; the `boot.img`
   in the kernel's work directory does not.

Stock Android may put Samsung's recovery back if it is started after TWRP was installed.
After a kernel crash, `/sys/fs/pstore/console-ramoops-0` in TWRP has the last log.

## Open

- GPS outdoors. The HAL never asks for predicted orbits (XTRA); why is not known.
- Compass direction, gyroscope axes, Bluetooth pairing, video recording, Waydroid.
- Going back to Android from a backup, and an installer zip.
- Any other SM-T713, above all with board revisions 0, 1 and 4.
