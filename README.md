# GigaX Y11 — Backup / Bootloader Unlock / Root Toolkit

Toolkit, scripts and documentation for the **GigaX Y11** (Unisoc SC9863A,
`s9863a1h10_go` / "Spreadtrum SP9863A-1H10 Board", Android 15, GKI, A/B with
dynamic partitions).

Everything here was verified working on a real device on 2026-12-06/07.

## Documentation

| Guide | English | 中文 |
|---|---|---|
| Backup / bootloader unlock / root toolkit | [README.md](README.md) | [README_zh.md](README_zh.md) |
| Android 16 GSI / AVB re-sign / Magisk root | [gsi-a16/README.en.md](gsi-a16/README.en.md) | [gsi-a16/README.md](gsi-a16/README.md) |
| Command reference | [docs/COMMANDS.md](docs/COMMANDS.md) | [docs/COMMANDS.md](docs/COMMANDS.md) |

---

## ⚠️ Disclaimer

Flashing bootloaders and signing bypasses can brick a phone. You do this at
your own risk. **Always run `scripts\backup.ps1` first** — it is your only way
back to a known-good firmware. Keep the resulting folder offline.

---

## Supported device

| Item | Value |
|---|---|
| Model | GigaX Y11 |
| SoC | Unisoc SC9863A (BROM `SPRD3`, uboot target `s9863a1h10_go`) |
| Android | 15 (stock), GKI kernel 5.15.149-android13-8 |
| Partition scheme | A/B, dynamic partitions (`super` = 4100 MB), 72 partitions |
| Boot image | GKI: ramdisk lives in `init_boot_a/b` (not `boot`) |
| userdata | `mmcblk0p72`, ~53 GB |
| Download mode | BROM over USB `VID_1782:PID_4D00` ("SPRD U2S Diag") |
| Exploit | CVE-2022-38694, exec address `0x4ee8` |
| fastbootd | Supported (`is-userspace: yes`) |

Observed partition table (offsets in MB, `r all` order):

```
splloader(4) prodnv(64) miscdata(1) misc(1) trustos_a/b(6) sml_a/b(1)
uboot_a/b(3) uboot_log(4) logo(6) fbootlogo(6) l_fixnv1_a/b(2)
l_fixnv2_a/b(2) l_runtimenv1/2(2) persist(2) l_modem_a/b(25)
l_deltanv_a/b(1) l_gdsp_a/b(10) l_ldsp_a/b(20) pm_sys_a/b(1)
teecfg_a/b(1) hypervsior_a/b(2) boot_a/b(64) vendor_boot_a/b(64)
init_boot_a/b(8) dtb_a/b(8) dtbo_a/b(8) super(4100) cache(64)
blackbox(300) vbmeta_a/b(1) metadata(64) vbmeta_system_a/b(1)
vbmeta_vendor_a/b(1) vbmeta_system_ext_a/b(1) vbmeta_product_a/b(1)
vbmeta_odm_a/b(1) sysdumpdb(10) avbmeta_rs_a/b(1) common_rs1_a/b(8)
common_rs2_a/b(16) common_rs3_a/b(32) reserve1(8) reserve2(16)
calinv(2) userdata(rest)
```

---

## What's in the box

```
GigaX-Y11-Toolkit/
├── README.md                     this file
├── README_zh.md                  Chinese documentation
├── docs/
│   └── COMMANDS.md               single-command reference (EN + 中文)
├── tools/
│   ├── spd_dump.exe              Unisoc download tool (ver 253)
│   ├── adb.exe + DLLs
│   ├── fastboot.exe
│   └── gen_spl-unlock.exe        splloader patcher (if you must regenerate the payload)
├── fdl/
│   ├── fdl1.bin                  SC9863A FDL1 (load @ 0x5000)
│   ├── fdl2.bin                  SC9863A FDL2 (load @ 0x9efffe00)
│   ├── fdl2-cboot.bin            cboot used during the unlock hand-off
│   └── custom_exec_no_verify_4ee8.bin   CVE-2022-38694 payload (0x4ee8)
├── preset/
│   └── spl-unlock.bin            pre-built unlock payload for GigaX Y11
├── images/
│   └── magisk_patched_init_boot.img   Magisk 31.1 patched init_boot (this model only)
└── scripts/
    ├── backup.ps1                full firmware backup over BROM
    ├── unlock-bootloader.ps1     one-click bootloader unlock
    └── flash-root-fastbootd.ps1  flash Magisk init_boot via fastbootd
```

**No full-partition dump files are shipped** (a full backup is ~5 GB of
`super` plus modem/NV partitions). `scripts\backup.ps1` creates one on demand.

---

## Screenshots

### Bootloader unlock / 解锁效果

After the unlock the Unisoc LK shows its unlock notice on every boot:
`LOCK FLAG IS : UNLOCK!!!` + `SKIP VERIFY` + the standard `corrupt` warning
for the unlocked (orange) state. On this platform that warning does **not**
block booting — the phone continues into Android. Pressing POWER skips the
short countdown.

| Boot notice on the phone | Close-up of the notice |
|---|---|
| ![Bootloader unlocked - boot notice](docs/img/unlock-bootloader-warning.jpg) | ![Unlock info text](docs/img/unlock-bootloader-info.jpg) |

### Root (Magisk)

Magisk 31.1 running on the stock Android 15 system: the Superuser tab shows
`Shell (com.android.shell)` granted — root is active right after flashing
`images\magisk_patched_init_boot.img` via fastbootd.

![Magisk superuser tab - Shell granted](docs/img/root-magisk-superuser.jpg)

---

## 1. Backup (BROM download mode)

```
powershell -ExecutionPolicy Bypass -File .\scripts\backup.ps1
```

When prompted, put the phone in BROM download mode:

1. Unplug USB, hold **POWER ~30 s** until the screen stays black.
2. Keep **VOLUME UP** held and plug USB in; keep holding ~20 s.

The script runs `spd_dump ... r all` which dumps every firmware partition
(**userdata, cache and blackbox are excluded** — userdata is 53 GB of user
data; copy it with `adb pull` or cloud backup instead).

Single command equivalent:

```
cd tools
spd_dump.exe --wait 300 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\backup r all reset
```

---

## 2. Bootloader unlock

Prerequisites: a complete backup from step 1.

```
powershell -ExecutionPolicy Bypass -File .\scripts\unlock-bootloader.ps1
```

Flow (all automatic, with retries):

0. backup `splloader`, `uboot_a`, `uboot_b` → `work\`
1. spl-unlock payload (preset, or `-GenerateSpl` to rebuild from your own spl)
2. erase `splloader`, write `fdl2-cboot` into `uboot_a/b` — **the phone can no
   longer boot and stays in download mode. This is expected.**
3. send the payload (up to 3 passes; the first pass often writes the token)
4. verify `miscdata+0x2000` = 64 non-zero bytes
5. restore the original `uboot_a/b` and `splloader`
6. reboot

Success = `ro.boot.flash.locked = 0`, `ro.boot.verifiedbootstate = orange`.

Manual single commands (the raw steps the script runs):

```
:: STEP 2 - erase spl, install cboot hand-off
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec e splloader w_force uboot_a ..\fdl\fdl2-cboot.bin w_force uboot_b ..\fdl\fdl2-cboot.bin reset

:: STEP 3 - write unlock token (twice is normal)
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\work\spl-unlock.bin 0x5000

:: STEP 4 - verify token (64 non-zero bytes expected)
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\work read_part miscdata 8192 64 token.bin reset

:: STEP 5 - restore original spl + uboot
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\work w_force uboot_a ..\work\uboot_a w_force uboot_b ..\work\uboot_a wof splloader 0 ..\work\splloader reset
```

> `splloader` is on spd_dump's write blacklist — use `wof splloader 0 <file>`.

---

## 3. Root (Magisk on init_boot)

Install `Magisk-v31.1.apk` on the phone first (any recent Magisk release works
to manage root; the **patched image is already provided**).

```
powershell -ExecutionPolicy Bypass -File .\scripts\flash-root-fastbootd.ps1
```

What it does:

```
adb reboot fastboot
fastboot flash init_boot_a images\magisk_patched_init_boot.img
fastboot flash init_boot_b images\magisk_patched_init_boot.img
fastboot reboot
```

The image is this model's own stock `init_boot` patched by Magisk 31.1. If you
run a different firmware build, re-patch your own:

```
adb pull /dev/block/by-name/init_boot_a stock_init_boot.img   # needs root or BROM dump
magiskboot / Magisk app:  Install -> Select and patch a file
```

Only `init_boot` is touched. No vbmeta changes are needed: the unlocked
bootloader allows verification errors (`SKIP VERIFY`).

---

## Hard-won notes (read before debugging)

1. **BROM is impatient.** It only answers for ~15-20 s after USB
   enumeration; if nothing talks to it, the SoC boots the OS. The original
   tool's 25 s "settle" made that fail. Use 1-3 s, or start `spd_dump --wait N`
   *before* plugging.
2. **One session per enumeration.** After an `spd_dump` session ends, the USB
   endpoint goes stale ("usb_send failed (0/1)"). Power-cycle before retrying.
3. **`spd_dump` needs `custom_exec_no_verify_4ee8.bin` in its working
   directory** (that is why it lives in `tools\` too, not only `fdl\`).
4. **PowerShell + cmd.exe quoting.** Passing a command string with embedded
   quotes through `cmd.exe /c "..."` can silently drop the whole argument
   list (spd_dump then shows its `BROM >` prompt). The scripts write a
   scratch `.bat` instead — do the same if you script this yourself.
5. **`splloader` cannot be written with `w_force`** (blacklist). Use
   `wof splloader 0 <file>`.
6. **Lock state ↔ metadata encryption keys.** `/metadata` holds the
   vold/keymaster blobs used to mount `/data`; they are bound to the
   verified-boot state. Mixing states (e.g. restoring a pre-unlock `miscdata`
   while keeping an unlocked-era `/metadata`) makes vold fail with
   `keystore2 ... -33 INVALID_KEY_BLOB` → `init_user0_failed` → `Rebooting
   into recovery` boot loop. If that happens:
   - to stay locked: restore full stock `metadata` + `miscdata`, or
   - to stay unlocked: wipe `metadata` and `userdata` together after unlocking.
7. **Corrupt / "Press power button to pause" screen** is the Unisoc LK
   warning for the unlocked (orange) state and for temporary verification
   errors; it does not block boot when the bootloader is unlocked.
8. **Wiping cache** (`fastboot erase cache` / zero the `cache` partition) is a
   normal part of a factory reset and safe.

---

## Recovering a boot loop

1. Try a **cold boot**: unplug, hold POWER 30 s, wait 10 s, tap POWER.
2. If it still loops, use fastbootd (recovery menu → *Enter fastboot*):
   `fastboot erase userdata`, `fastboot erase metadata`, `fastboot reboot`.
3. Worst case: re-flash the backup from step 1 over BROM
   (`w_force <partition> <file>` for each file, then `reset`), **including
   `miscdata`** if you want the factory-locked state back.

---

## Credits

* Unisoc download protocol: [TomKing062/spreadtrum_flash](https://github.com/TomKing062/spreadtrum_flash)
* Exploit: CVE-2022-38694 (splloader signature bypass)
* Magisk: [topjohnwu/Magisk](https://github.com/topjohnwu/Magisk)
