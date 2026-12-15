# Microsoft Lumia 950 (talkman): status and install

Lumia 950 (RM-1104/RM-1105/RM-1118, codename talkman), Qualcomm **MSM8992** (Snapdragon 808).
Mainline kernel (Android4Lumia950's 7.3-rc2 fork plus the patches of this port, on shr-distribution/linux's `talkman/7.3-rc2/mainline` branch), no Halium, no Android container,
Mesa freedreno for the Adreno 418. LuneOS boots from the micro SD card; Windows 10 Mobile stays on the eMMC, untouched,
and stays the default boot entry.

The Lumia 950 XL (cityman, MSM8994) is a different machine: nothing here applies to it, and nothing for talkman may
change its behavior.

## Boot chain

```
power on -> Windows Boot Manager (EFIESP\EFI\Microsoft\Boot\BCD)
         -> boot menu entry "LuneOS (LK)" -> EFIESP\EFI\LK\bootshim.efi -> EFIESP\Stage2.efi
         -> EFIESP\emmc_appsboot.mbn (lk2nd built as lk1st, with talkman SD card support)
         -> first ext2/3/4 partition that has /extlinux/extlinux.conf (the SD card's luneos-boot)
         -> Image.gz + talkman.dtb + initramfs -> root filesystem labeled luneos-root
```

The names `Stage2.efi` and `emmc_appsboot.mbn` at the EFIESP root are fixed inside the binaries.

## Building

```
cd webos-ports
. setup-env
MACHINE=talkman bb luneos-dev-image
```

Results in `tmp/deploy/images/talkman/`:

| File | What it is |
|---|---|
| `talkman-boot-talkman.ext2` | the boot partition: ext2 labeled `luneos-boot`, with `extlinux/extlinux.conf`, `Image.gz`, `talkman.dtb`, `initramfs.cpio.gz` |
| `luneos-dev-image-talkman.rootfs.ext4.gz` | the root filesystem: ext4 labeled `luneos-root` |

The device firmware (modem, ADSP, Adreno, Wi-Fi, Bluetooth) is that of an RM-1105, fetched from
https://github.com/Starkka15/talkman-firmware as firmware-lg-hammerhead fetches its own. For another variant,
`TALKMAN_FIRMWARE` in `local.conf` can point to a tarball of the phone's own firmware (paths as under /lib/firmware).

## Installing

What you need: a Windows PC, the phone with its bootloader unlocked, a micro SD card (8 GB or more) and a way to write
it from Linux (a Linux PC, or WSL with the card reader passed through).

Everything on the phone side is a file copy to EFIESP plus BCD edits. Never write to any other eMMC partition
(MainOS, Data, the MODEM_FS* partitions, the GPT): Windows 10 Mobile and the modem's calibration data live there.

### 1. Unlock and reach mass-storage mode

1. Unlock the bootloader with WPinternals (its "Unlock bootloader" flow for this phone).
2. In WPinternals, switch the phone to **Mass Storage mode**. Windows mounts the phone's partitions. Find EFIESP: the
   small (about 32 MB) FAT partition containing `EFI\Microsoft\Boot\BCD`. Windows sometimes mounts it inside MainOS
   instead of giving it a letter; give it one in Disk Management if needed. Below it is called `E:`.
3. Back up the boot configuration before changing anything:

   ```
   copy E:\EFI\Microsoft\Boot\BCD %USERPROFILE%\lumia-BCD.backup
   ```

All `bcdedit` commands below run in an **elevated** Command Prompt or PowerShell.

### 2. Copy the LK files to EFIESP

| File | Goes to | Source |
|---|---|---|
| `bootshim.efi` | `E:\EFI\LK\bootshim.efi` | Android4Lumia950's boot shim |
| `Stage2.efi` | `E:\Stage2.efi` | Android4Lumia950's boot shim |
| `emmc_appsboot.mbn` | `E:\emmc_appsboot.mbn` | lk2nd built as lk1st for talkman (below) |

SHA-256 of the Android4Lumia950 files this was tested with:
`bootshim.efi` 108b070195f59aac27ddd0ee1d2a806ec1e267d22c2a763d95dcac9c72912a18,
`Stage2.efi` 80dc6e29e7448f095b050a2234a29afe6daf68c4605354114a8a49db696ff5db.

If `E:\Stage2.efi` or `E:\emmc_appsboot.mbn` already exist (another LK installer), keep a copy before overwriting.

Building lk2nd for talkman (TODO: publish the talkman branch; until then it is a local tree):

```
make TOOLCHAIN_PREFIX=arm-none-eabi- LK2ND_BUNDLE_DTB=msm8992-msft-talkman.dtb lk1st-msm8992
# -> build-lk1st-msm8992/emmc_appsboot.mbn
```

Its talkman device tree sets `lk2nd,sd-mmc`, which is what lets it boot from the SD card.

### 3. Add the "LuneOS (LK)" boot menu entry

```
set BCD=E:\EFI\Microsoft\Boot\BCD
bcdedit /store %BCD% /create /d "LuneOS (LK)" /application BOOTAPP
```

This prints the new entry's GUID, `{...}`; use it below in place of `{GUID}`:

```
bcdedit /store %BCD% /set {GUID} path \EFI\LK\bootshim.efi
bcdedit /store %BCD% /set {GUID} device partition=E:
bcdedit /store %BCD% /set {GUID} testsigning on
bcdedit /store %BCD% /set {GUID} nointegritychecks on
bcdedit /store %BCD% /displayorder {GUID} /addlast
```

The stock boot manager has no visible menu. Turn it on, keep Windows first and the default, and give yourself a few
seconds to choose:

```
bcdedit /store %BCD% /set {bootmgr} displaybootmenu on
bcdedit /store %BCD% /set {bootmgr} timeout 5
bcdedit /store %BCD% /enum {bootmgr}
```

`displayorder` must list `{default}` first; `default` must still be `{default}`.

### 4. Let the volume keys drive the boot menu

The stock boot manager acts on the volume keys **before** it shows the menu: holding Volume Up at power-on starts the
FFU flashing loader, Volume Down starts a reset. With the menu on, you want the keys to move the selection instead.
Stop it from running those key actions first, and remove the key bindings:

```
bcdedit /store %BCD% /set {bootmgr} processcustomactionsfirst no
bcdedit /store %BCD% /deletevalue {bootmgr} customactions
```

This was tested with both changes together; the first one alone was not tried.

What you give up: the power-on key combinations for flashing mode and reset no longer work. WPinternals still
switches the phone into flashing or mass-storage mode over USB, and restoring the BCD backup from step 1 brings the key
actions back.

### 5. Optional: the Developer Menu entry

The Developer Menu (from Mainline4Lumia's LumiaQuickStart, `developermenu.efi` and its `ui` folder) is a boot menu
entry that, among other things, puts the phone in USB mass-storage mode without WPinternals, which makes later EFIESP
changes quicker. Get it from that project rather than from here.

```
copy developermenu.efi E:\Windows\System32\BOOT\
xcopy /e /i ui E:\Windows\System32\BOOT\ui
bcdedit /store %BCD% /create /d "Developer Menu" /application BOOTAPP
bcdedit /store %BCD% /set {GUID} path \Windows\System32\BOOT\developermenu.efi
bcdedit /store %BCD% /set {GUID} device partition=E:
bcdedit /store %BCD% /set {GUID} testsigning on
bcdedit /store %BCD% /set {GUID} nointegritychecks on
bcdedit /store %BCD% /displayorder {GUID} /addlast
```

(`{GUID}` is the one the `/create` line printed.) LumiaQuickStart's own `install.ps1` instead binds Boot Shim and the
Developer Menu to the volume keys (`custom:54000001`/`custom:54000002`) and replaces `displayorder`; the menu entries
above coexist with the LK entry and keep Windows the default.

Eject the phone in Windows and hold Power until it restarts.

### 6. Write the SD card

The partition layout is free: lk2nd boots the first ext2/3/4 partition (16 MB or larger) that has
`/extlinux/extlinux.conf`, and the initramfs finds the root by its label `luneos-root`. A layout that leaves room for
shared storage, MBR, card at `/dev/sdX`:

| Partition | Size | Content |
|---|---|---|
| 1 | as you like | optional: exFAT/FAT storage |
| 2 | 256 MB | `talkman-boot-talkman.ext2` (ext2, `luneos-boot`) |
| 3 | 4 GB or more | `luneos-dev-image-talkman.rootfs.ext4.gz` (ext4, `luneos-root`) |

```
# check which device the card is first: lsblk
sudo dd if=talkman-boot-talkman.ext2 of=/dev/sdX2 bs=4M conv=fsync status=progress
gunzip -c luneos-dev-image-talkman.rootfs.ext4.gz | sudo dd of=/dev/sdX3 bs=4M conv=fsync status=progress
```

The images are smaller than the partitions; `talkman-growfs.service` grows both filesystems to fill them on the
first boot (only the filesystems: it never changes the partition table).

Only one filesystem may carry the label `luneos-root`. TODO: build a ready-to-write `wic.gz` + `wic.bmap` card image
(as the PinePhone machines do), so this step becomes a single `bmaptool copy`.

### 7. First boot

Power on, pick **LuneOS (LK)** with the volume keys and confirm with Power. lk2nd finds the SD card and boots it; the
first boot takes a few minutes.

Holding **Volume Down** right after choosing LuneOS (LK) stops in lk2nd's fastboot instead (screen stays dark, USB
`18d1:d00d`); `fastboot boot <boot.img>` from there runs a test kernel without installing it.

Over USB the phone is a network device (NCM, plus RNDIS for Windows hosts) at `172.16.45.2`; it hands the PC
`172.16.45.1` by DHCP. Developer builds accept `ssh root@172.16.45.2`.

### Removing it

Delete the LK entry (`bcdedit /store %BCD% /delete {GUID}`) or copy the BCD backup back, and delete `E:\EFI\LK`,
`E:\Stage2.efi` and `E:\emmc_appsboot.mbn` (or put back the copies you kept). The SD card is LuneOS's only other
footprint.

## Status

| Area | State | Notes |
|---|---|---|
| Boot from SD | works | lk2nd lk1st with SD support, extlinux |
| USB networking | works | the kernel sets up the HS PHY itself |
| Display panel | works | AMS5208R08 dual-DSI command mode |
| GPU (Adreno 418) / UI | works | Mesa patch (the Adreno 418 chip id) in meta-webos-ports' meta-luneui |
| Charging | works | qcom-smbchg |
| Wi-Fi | works | connects on the recipe build |
| Modem | registers | AT&T LTE; `ofono-conf/talkman/environment.conf` (meta-webos-ports' meta-luneos) leaves `OFONO_RIL_DEVICE` unset, or the UI watches a dead ril_0 modem; modem-netreg-watch kicks a first network search that ends in no service |
| SMS / MMS | works | SMS sent over LTE; MMS received once the AT&T MMS context (APN nxtgenphone) exists; sending MMS not yet tested |
| Mobile data | works | LTE, rmnet1, connects on its own at boot; needs oFono patch 0204 (meta-luneos) and the talkman ofono drop-in that skips msm-modem-uim-selection.sh |
| Modem crash recovery | works | the kernel restarts the modem; modem-recover.service (started by udev) reopens its QMI channel, redoes the SIM steps and restarts oFono: data back in about 25 s |
| Voice calls | work (VoLTE) | luneos-imsd registers over the LTE IMS PDN and oFono's "imsd" voicecall driver puts its calls in the phone app: placing, answering, hanging up and speakerphone tested on AT&T; the local ringback and keypad tones are in but not yet confirmed by ear. Needs the meta-luneos oFono and luneos-imsd patches |
| Audio | works | rear speaker, earpiece and bottom microphone (WCD9330 on SLIMbus); talkman-callrouted switches the route for calls. Headset, Bluetooth audio not yet tested; the rear microphone (DMIC3) is quiet |
| Vibration | works | PMI8994 haptics, ERM motor |
| Sensors | load | accelerometer, gyroscope, magnetometer, light, proximity, orientation, compass all load in sensorfwd |
| Bluetooth | works | headphones pair and play media; calls over Bluetooth (HFP) not done yet |
| GPS, cameras | not started | GPS is in the modem (QMI LOC); the cameras have no driver or device tree nodes yet |
