# Single-command reference / 单独命令速查

All commands are run from the `tools\` folder (spd_dump needs its CWD there).
Paths assume the toolkit layout. `/ 所有命令都在 `tools\` 目录下执行（spd_dump 需要
该工作目录）。路径按工具包结构给出。

Constants / 常量:

```
exec_addr   0x4ee8        exploit (CVE-2022-38694) entry
fdl1        0x5000        FDL1 load address
fdl2        0x9efffe00    FDL2 load address
token       miscdata + 0x2000, 64 bytes
```

---

## 1. Backup / 备份

```
spd_dump.exe --wait 300 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\backup r all reset
```
`r all` = every firmware partition except userdata/cache/blackbox.
`r all` = 除 userdata/cache/blackbox 外的全部固件分区。

Backup one partition / 单分区备份:
```
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\out r super reset
```

---

## 2. Unlock / 解锁

```
:: STEP 2 - erase spl, put cboot into uboot (phone stops booting = normal)
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec e splloader w_force uboot_a ..\fdl\fdl2-cboot.bin w_force uboot_b ..\fdl\fdl2-cboot.bin reset

:: STEP 3 - write unlock token (run up to 3 times)
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\preset\spl-unlock.bin 0x5000

:: STEP 4 - verify token (64 non-zero bytes)
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\work read_part miscdata 8192 64 token.bin reset

:: STEP 5 - restore original spl + uboot
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\work w_force uboot_a ..\work\uboot_a w_force uboot_b ..\work\uboot_a wof splloader 0 ..\work\splloader reset
```

STEP 0 (before unlocking) - read the originals into `work\` / 解锁前先读取原厂
spl+uboot 到 `work\`:
```
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\work r splloader r uboot_a r uboot_b reset
```

---

## 3. Root / 刷 Magisk init_boot

```
adb reboot fastboot
fastboot devices                       (fastbootd: is-userspace=yes)
fastboot flash init_boot_a ..\images\magisk_patched_init_boot.img
fastboot flash init_boot_b ..\images\magisk_patched_init_boot.img
fastboot reboot
```

Verify / 验证 (device booted, USB debugging on):
```
adb shell getprop ro.boot.flash.locked          -> 0
adb shell getprop ro.boot.verifiedbootstate     -> orange
adb shell ps -A | findstr magiskd               -> magiskd running
```

---

## 4. Restore one or all partitions / 恢复分区

```
:: single partition
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec w_force boot_a ..\backup\boot_a reset

:: every file in a backup folder (PowerShell)
$w = (Get-ChildItem ..\backup -File | Where-Object { $_.Name -notmatch '^(partition\.xml|SHA256SUMS\.txt)$' } | ForEach-Object { "w_force $($_.Name) `"$($_.FullName)`"" }) -join ' '
spd_dump.exe --wait 300 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec $w reset
```

`splloader` must be written with `wof`:
```
spd_dump.exe --wait 120 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec wof splloader 0 ..\backup\splloader reset
```

Wipe user data / metadata / cache (fastbootd) / 清空数据:
```
fastboot erase userdata
fastboot erase metadata
fastboot erase cache
fastboot reboot
```

---

## 5. Device facts / 设备信息

```
BROM USB ID     VID_1782 PID_4D00   ("SPRD U2S Diag")
fastboot(d)     adb interface, VID_1782 PID_D001
slot suffix     _a (current), slot-count 2
super           4100 MB (dynamic partitions: system/vendor/product/odm/system_ext/vendor_dlkm/system_dlkm)
init_boot       8 MB, patched image provided for Magisk 31.1
userdata        mmcblk0p72, ~53 GB
metadata        mmcblk0p49, 64 MB (vold/keymaster state - see README note 6)
```
