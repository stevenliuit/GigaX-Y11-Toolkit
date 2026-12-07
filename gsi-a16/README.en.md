# GigaX Y11 — Android 16 GSI / AVB re-sign / Magisk root

> Device: **GigaX Y11** (Unisoc SC9863A, `s9863a1h10_go`, stock Android 15, A/B with dynamic partitions, `super` 4100 MB)
> Status: **verified on a real device, 2026-12-07**
> Result: TrebleDroid AOSP 16 arm64 vanilla GSI, 53 GB `/data`, Magisk 31.1, gesture navigation, 8 GB zram, DSDS telephony fix, working Bluetooth/camera/Wi-Fi.

**中文版：[README.md](README.md)**

---

## Disclaimer

Flashing `super`, `vbmeta_system` and `init_boot` can brick the device. **Make a full backup first** (see `../scripts/backup.ps1` in the parent toolkit) and keep the factory `super`, `vbmeta_a/b`, `vbmeta_system_a/b` and `init_boot_a/b` offline. Use at your own risk.

This repository does **not** contain:
- your `super` / `userdata` backup (device-specific and large);
- the GSI image itself (~2.2 GB; official URL below);
- the Magisk binary (the module's `customize.sh` copies it from your installed Magisk).

---

## 1. What this solves

| Problem | Solution |
|---|---|
| Unisoc LK ignores `--disable-verity`; modifying boot/system bootloops | **Don't disable verification — satisfy it**: keep the factory top-level `vbmeta`, rebuild `vbmeta_system` from the GSI's own hashtree, re-sign with TomKing062's public `rsa4096_vbmeta.pem` |
| Native GSI blocked by the AVB chain | Do not touch `vbmeta_a/b`; replace only `vbmeta_system_a/b`. In unlocked state the LK allows verification errors on chain partitions |
| GSI too large for `super` | Delete `product_a` / `system_ext_a`; recreate 16 MB empty ext4 partitions; grow `system_a` to 2.11 GB |
| Magisk App says "not installed" after the GSI | The GSI's built-in PHH su overwrites `/system/xbin/magisk` and `/debug_ramdisk/magisk`; the `gigax_tweaks` module overlays Magisk's binary on those two paths and keeps the `su` symlink |
| `com.android.phone` crashes on a DSDS device | Set `ro.telephony.sim_slots.count=2`, `ro.telephony.phone_count=2` |
| 8 GB zram / gesture navigation | `gigax_tweaks` `post-fs-data.sh` / `service.sh` / `system.prop` |
| Wi-Fi "no internet" | Disable Google captive-portal detection; use a China NTP server / timezone / DNS |

Detailed Chinese docs:
- [docs/01-avb.md](docs/01-avb.md) — AVB chain, keys, why the top-level vbmeta must stay factory
- [docs/02-gsi.md](docs/02-gsi.md) — GSI URL, space math, `vbmeta_system`, fastbootd
- [docs/03-root.md](docs/03-root.md) — Magisk init_boot, PHH su conflict, module overlay
- [docs/04-troubleshooting.md](docs/04-troubleshooting.md) — safe mode, telephony, zram, Wi-Fi, restore
- [docs/05-verify.md](docs/05-verify.md) — verification commands
- [docs/06-refresh-rate.md](docs/06-refresh-rate.md) — 60/90 Hz refresh rate

---

## 2. GSI image

| Item | Value |
|---|---|
| Name | TrebleDroid AOSP 16.0 arm64 vanilla (no GApps) |
| Download | https://github.com/TrebleDroid/treble_experimentations/releases/download/ci-20250617/system-td-arm64-vanilla.img.xz |
| `.xz` size / SHA256 | 774,420,196 bytes / `d06c66e45c6d1e8d61b45d1261a65cb7ccf2e7946739602011e500a12ae55ad6` |
| `.img` size / SHA256 | 2,211,401,728 bytes / `a0704a7909328cc077f314f25ed47c5ce02b4a095cc932dd36060e4a90d333a8` |
| Build | `google/treble_arm64_bvS/tdgsi_arm64_ab:16/BP2A.250605.031.A3/250617` |
| GSI AVB key | `cdbb77177f731920bbe0a0f94f84d9038ae0617d` (SHA256_RSA2048) |
| Root digest | `f403deb9fd471339ef2295b93b9d094d0426f3b397310d605b8cefa35994a7bc` |

The GSI's `system.img` is **not modified**. It is flashed as-is with its own AVB footer; only a separate `vbmeta_system` is rebuilt.

---

## 3. Quick start

Prerequisites: unlocked bootloader (`ro.boot.flash.locked=0`, `ro.boot.verifiedbootstate=orange`), Windows with ADB/fastboot drivers, the phone can enter **fastbootd**, and a full backup exists.

### 3.1 Prepare

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\prepare-gsi.ps1
```

Downloads/verifies/extracts the GSI, fetches TomKing's AVB key, builds `vbmeta_system_td_a16_r0.img` (rollback 0, 1 MB padding), and decompresses the empty `product` ext4.

### 3.2 Low-risk test (no data wipe)

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Test -Execute
```

Flashes `test_vbmeta_system_tk_padded.img` (factory descriptors, TomKing key) to `vbmeta_system_<slot>` and reboots. If it boots, the LK tolerates the non-OEM key. If not, restore the factory `vbmeta_system`.

### 3.3 Full flash (wipes /data)

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Full -Execute
```

Deletes `product_<slot>` / `system_ext_<slot>`, flashes the GSI to `system`, flashes the re-signed `vbmeta_system_a/b`, recreates 16 MB empty `product` / `system_ext`, erases metadata/userdata, reboots. First boot: 2–5 minutes.

### 3.4 Install `gigax_tweaks`

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\install-module.ps1 -Execute
```

The module:
- copies Magisk's binary to `system/bin/phh-su` / `system/xbin/magisk` to fix the Magisk App "not installed" issue;
- sets 8 GB zram;
- sets `qemu.hw.mainkeys=0` and enables gesture navigation;
- sets DSDS telephony props;
- bind-mounts `vendor/etc/fstab.enableswap`.

After reboot, open Magisk App → Superuser and allow **Shell** if needed.

### 3.5 Verify

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\verify-device.ps1
```

### 3.6 Optional: China Wi-Fi/NTP fix

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\fix-network-cn.ps1
```

Sets `captive_portal_mode=0`, a Huawei captive-portal URL, `ntp.aliyun.com`, `private_dns_mode=off`, and `Asia/Shanghai`.

### 3.7 Optional: refresh rate (60 / 90 Hz)

`gigax_tweaks` adds the AOSP **Smooth display** switch to **Settings → Display → Other display controls**: on = 90 Hz, off = 60 Hz. The script is for fixed min=max or temporary changes:

```powershell
# fixed 90 Hz
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 90 -Execute

# fixed 60 Hz (battery saver)
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 60 -Execute

# adaptive 60–90 Hz
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 90 -Adaptive -Execute
```

See [docs/06-refresh-rate.md](docs/06-refresh-rate.md).

---

## 4. File layout

```
gsi-a16/
├── README.md / README.en.md       Chinese / English guide
├── docs/                          detailed docs (Chinese)
├── scripts/                       prepare / flash / install / verify / network
├── module/gigax_tweaks/           Magisk module source
├── prebuilt/                      vbmeta images + empty ext4 (gzip)
├── tools/avbtool.py               AOSP avbtool
├── rro/                           Settings Smooth display RRO source
└── keys/                          key source/hash (private key fetched, not committed)
```

---

## 5. Verified results

| Item | Result |
|---|---|
| System | Android 16, TrebleDroid AOSP arm64 vanilla |
| Build | `google/treble_arm64_bvS/tdgsi_arm64_ab:16/BP2A.250605.031.A3/250617` |
| ABI | arm64-v8a |
| `/data` | 53 GB (physical userdata) |
| `vbmeta_a/b` | factory `364fe7bc…`, untouched |
| `vbmeta_system_a/b` | re-signed `29507f40…` (TomKing key, rollback 0) |
| `system_a` | GSI 2.11 GB, own signature `cdbb7717…` |
| Magisk | `su -v` = `31.1:MAGISKSU`; `su -c id` = `u:r:magisk:s0` |
| Magisk App | shows `31.1 (31100)` installed |
| zram | 8 GB |
| Gestures | left-edge back works |
| Telephony | DSDS props set; `com.android.phone` stable; no SIM shows `ABSENT,ABSENT` |
| Wi-Fi | connected, no "no internet" warning |
| Bluetooth | ON |
| Camera | 2 cameras, Camera2 can capture |
| WebView | `com.android.webview` selected; WebView Shell and home search work |
| Refresh rate | 60/90 Hz supported; default 90 Hz; Settings → Display → Smooth display (on 90/off 60); script can force min=max |

### Screenshots (after the GSI install)

| | |
|---|---|
| ![Android 16 system info](images/android16/android-info.png) | ![Settings system info](images/android16/android-info-settings.png) |
| ![Settings system info 2](images/android16/android-info-settings-2.png) | ![Magisk root](images/android16/android-maskroot.png) |

---

## 6. Restore

Only `vbmeta_system`:

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Restore `
  -VbmetaSystemA ..\..\backup\dump\vbmeta_system_a `
  -VbmetaSystemB ..\..\backup\dump\vbmeta_system_b -Execute
```

Full `super` restore:

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Restore `
  -SuperImage ..\..\backup\dump\super `
  -VbmetaSystemA ..\..\backup\dump\vbmeta_system_a `
  -VbmetaSystemB ..\..\backup\dump\vbmeta_system_b -Execute
```

If fastbootd is unavailable, use BROM / `spd_dump` with the `backup\dump` images.

---

## 7. Credits

- **TomKing062** — Unisoc unlock (CVE-2022-38694) and the public AVB `rsa4096` keys:
  https://github.com/TomKing062/CVE-2022-38694_unlock_bootloader,
  https://github.com/TomKing062/vendor_sprd_proprietories-source_packimage
- **Vicemi / zte-blade-a51-revival** — A51 AVB re-sign / GSI / empty-partition method:
  https://github.com/Vicemi/zte-blade-a51-revival/wiki
- **TrebleDroid / phhusson** — AOSP GSI and PHH su
- **topjohnwu / Magisk** — root
- **AOSP avbtool** — AVB parsing/signing
- **ilyakurdyukov / spd_dump** — Unisoc BROM read/write

---

## 8. License

Docs and scripts: MIT (see [LICENSE](LICENSE)). `tools/avbtool.py` is Apache-2.0. The Magisk binary is not redistributed. Not guaranteed to work on other SC9863A devices: OEM AVB keys, partition layout and LK behavior differ.
