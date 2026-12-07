# 05 · 验证命令与预期输出

## 1. 一键只读检查

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\verify-device.ps1
```

不会改任何东西，只读取。

## 2. 系统

```bash
adb shell getprop ro.build.version.release
# 16

adb shell getprop ro.build.version.sdk
# 36

adb shell getprop ro.build.fingerprint
# .../treble_arm64_bvS...:16/...

adb shell getprop ro.product.cpu.abilist
# arm64-v8a,armeabi-v7a,armeabi

adb shell getprop ro.boot.slot_suffix
# _a

adb shell getprop ro.boot.verifiedbootstate
# orange

adb shell getprop ro.boot.flash.locked
# 0
```

## 3. 存储

```bash
adb shell df -h /data
# /dev/block/dm-xx  53G  ...  /data/user/0
```

## 4. AVB / vbmeta

```bash
# 顶层必须是原厂
adb shell "su -c 'sha256sum /dev/block/by-name/vbmeta_a /dev/block/by-name/vbmeta_b'"
# f7bb8a7fe868c1d0375f5fe009f8b670f7c5f066a2e8c1c4312cbc74f0cc5edf

# vbmeta_system 是我们重签的
adb shell "su -c 'sha256sum /dev/block/by-name/vbmeta_system_a /dev/block/by-name/vbmeta_system_b'"
# 29507f40aaa3f9133e6eda75fbe38c40ad2fb93b22b4eb72881c28127c8e3ce2

# bootloader 计算的 chain digest（刷后会变化）
adb shell getprop ro.boot.vbmeta.digest
```

## 5. Magisk / root

```bash
adb shell su -v
# 31.1:MAGISKSU

adb shell su -c id
# uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0

adb shell pm list packages | grep topjohnwu
# package:com.topjohnwu.magisk
```

Magisk App 首页：

```
Magisk
31.1 (31100)
重新安装
Ramdisk  是
App      31.1 (31100)
```

超级用户里 `Shell` 已允许。

## 6. zram

```bash
adb shell su -c 'cat /sys/block/zram0/disksize'
# 8589934592

adb shell su -c 'cat /proc/swaps'
# /dev/block/zram0  partition  8388604  ...
```

## 7. 电话 / DSDS

```bash
adb shell getprop ro.telephony.sim_slots.count   # 2
adb shell getprop ro.telephony.phone_count       # 2
adb shell getprop gsm.sim.state                 # ABSENT,ABSENT（没插卡时）
adb shell ps -A | grep com.android.phone        # 有进程，且 PID 稳定
adb shell logcat -d -b crash | grep -c 'com.android.phone'  # 0
```

## 8. 手势

```bash
adb shell settings get secure navigation_mode
# 2

adb shell cmd overlay list | grep navbar
# [x] com.android.internal.systemui.navbar.gestural
```

实测：从设置页左边缘 `input swipe 5 800 500 800 250` 能返回启动器。

## 9. WiFi / 时间

```bash
adb shell cmd wifi status | grep -E 'Wifi is|SSID'
# Wifi is connected to "..."

adb shell ping -c 3 223.5.5.5
adb shell ping -c 3 ntp.aliyun.com
adb shell date
# 应为当前日期/时间
```

## 10. 蓝牙 / 相机

```bash
adb shell dumpsys bluetooth_manager | grep -E "^  state:|address:"
# state: ON

adb shell dumpsys media.camera | grep "Number of camera devices"
# Number of camera devices: 2
```

相机实拍：

```bash
adb shell am start -n com.android.camera2/com.android.camera.CameraActivity
# 点快门后
adb shell ls -lt /sdcard/Pictures | head
```

## 11. 模块日志

```bash
adb shell su -c 'cat /cache/gigax_tweaks.log'
```

期望包含：

```
qemu.hw.mainkeys=0
sim_slots.count=2
phone_count=2
zram before: 0
zram after: 8589934592
```

## 12. 刷新率

设置 → 显示 → 其他显示控件 → **流畅画面**：开 = 90 Hz，关 = 60 Hz（由 `gigax_tweaks` 的 RRO 显示）。

```bash
adb shell dumpsys display | grep -E 'mActiveModeId=|mActiveSfDisplayMode=' | head -2
adb shell settings get system peak_refresh_rate
adb shell settings get system min_refresh_rate
adb shell settings get system user_refresh_rate
```

- 90 Hz：`mActiveModeId=2`，`vsyncRate=90.0`
- 60 Hz：`mActiveModeId=1`，`vsyncRate=60.0`

切换：`scripts\set-refresh-rate.ps1 -Rate 90 -Execute` / `-Rate 60` / `-Rate 90 -Adaptive`。

## 13. WebView

```bash
adb shell dumpsys webviewupdate | head -8
adb shell settings get global webview_provider
```

期望：

```
Current WebView package (name, version): (com.android.webview, 133.0.6943.137)
Preferred WebView package: (com.android.webview, 133.0.6943.137)
com.android.webview
```

打开 WebView Shell（`org.chromium.webview_shell`）不应再出现：

```
MissingWebViewPackageException: No WebView installed
```

