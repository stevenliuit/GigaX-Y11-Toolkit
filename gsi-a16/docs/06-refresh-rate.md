# 06 · 刷新率（60 / 90 Hz）

## 1. 硬件支持

`dumpsys display` 显示这台机器的内屏支持：

```
supportedRefreshRates [60.0, 90.0]
supportedModes:
  id=1 720x1600 60 Hz
  id=2 720x1600 90 Hz
defaultModeId 2   ← 默认 90 Hz
```

硬件确实支持 **60 / 90 Hz**，GSI 默认模式是 90 Hz。

## 2. 为什么原厂 GSI 设置里没有

AOSP Settings 的 `display_settings.xml` 里其实已经有这个开关：

```xml
<SwitchPreferenceCompat
    android:title="@string/peak_refresh_rate_title"
    android:key="peak_refresh_rate"
    android:summary="@string/peak_refresh_rate_summary"
    settings:controller="com.android.settings.display.PeakRefreshRatePreferenceController" />
```

但 `PeakRefreshRatePreferenceController.getAvailabilityStatus()` 会检查：

```
com.android.settings:bool/config_show_smooth_display
```

这个 GSI 的默认值是 `false`，所以开关被隐藏。不是硬件问题。

## 3. Magisk 模块做了什么

`gigax_tweaks` v1.3 内置一个 **RRO（Runtime Resource Overlay）**：

- 包名：`com.gigax.smoothdisplay`
- 目标：`com.android.settings`
- 覆盖：`bool/config_show_smooth_display = true`
- APK 签名：AOSP **platform key**（与 GSI 的 `Settings.apk`  同一证书，SHA256 `C8:A2:E9:BC:…:19:2A:B8`）

模块的 `service.sh` 在开机后：

```sh
pm install -r /data/adb/modules/gigax_tweaks/files/GigaXSmoothDisplay.apk   # 如未安装
cmd overlay enable --user 0 com.gigax.smoothdisplay
```

安装/更新模块：

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\install-module.ps1 -Execute
```

重启后打开：

**设置 → 显示 → 其他显示控件 → 流畅画面（Smooth display）**

- 开：峰值 90 Hz
- 关：峰值 60 Hz

开关状态会持久化。

## 4. 想“固定 90 Hz”（min=max=90）

“流畅画面”开关控制的是 **peak_refresh_rate**（允许的最高值），默认允许 60–90 自适应。如果你要连最低也锁 90：

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 90 -Execute
```

这会设置：

```
peak_refresh_rate = 90
min_refresh_rate  = 90
user_refresh_rate = 90
```

模块第一次升级时会做一次迁移（删除旧的强制 min/user），之后不再覆盖你的设置；迁移标记：

```
/data/adb/gigax_refresh_migrated
```

如果以后把“流畅画面”关掉（peak 60），但之前用脚本锁过 min=90，可能出现 min > peak 的不一致；这时再执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 60 -Execute
```

## 5. 纯 adb 设置（不依赖模块 UI）

### 固定 90 Hz

```bash
adb shell settings put system peak_refresh_rate 90
adb shell settings put system min_refresh_rate 90
adb shell settings put system user_refresh_rate 90
```

### 固定 60 Hz

```bash
adb shell settings put system peak_refresh_rate 60
adb shell settings put system min_refresh_rate 60
adb shell settings put system user_refresh_rate 60
```

### 自适应 60–90 Hz

```bash
adb shell settings put system peak_refresh_rate 90
adb shell settings put system min_refresh_rate 60
adb shell settings put system user_refresh_rate 90
```

> 只改系统设置，不依赖模块；但 `gigax_tweaks` 的 RRO 让设置里的开关也能操作 peak。

## 6. 验证

```bash
adb shell settings get system peak_refresh_rate
adb shell settings get system min_refresh_rate
adb shell settings get system user_refresh_rate

adb shell dumpsys display | grep -E 'mActiveModeId=|mActiveSfDisplayMode=' | head -2
```

- 90 Hz：`mActiveModeId=2`，`vsyncRate=90.0`
- 60 Hz：`mActiveModeId=1`，`vsyncRate=60.0`

模块日志：

```bash
adb shell su -c 'grep -E "smooth_display|refresh_rate" /cache/gigax_tweaks.log | tail -5'
```

## 7. RRO 细节

- 源码：`gsi-a16/rro/`
- 模块内置 APK：`gsi-a16/module/gigax_tweaks/files/GigaXSmoothDisplay.apk`
- 为什么必须用 platform key：Settings 是系统应用；不同证书的 RRO 会被 PackageManager 拒绝：

```
Overlay ... and target com.android.settings signed with different certificates,
and the overlay lacks <overlay android:targetName>
```

- 卸载模块时 `uninstall.sh` 会 `cmd overlay disable` + `pm uninstall` 这个 RRO。

## 8. 建议

- 90 Hz 更顺滑，更耗电；60 Hz 更省电；
- 日常用“流畅画面”开关即可；
- 想强制 90 Hz 不掉 60，用 `set-refresh-rate.ps1 -Rate 90`（min=max=90）；
- 某些 App 自身限制 60 帧，系统刷新率仍是 90，不代表设置没生效。
