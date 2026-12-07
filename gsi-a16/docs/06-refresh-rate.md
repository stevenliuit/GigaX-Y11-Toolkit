# 06 · 刷新率（60 / 90 Hz）

## 1. 硬件支持

`dumpsys display` 显示这台机器的内屏支持：

```
supportedRefreshRates [60.0, 90.0]
supportedModes:
  id=1 720x1600 60 Hz
  id=2 720x1600 90 Hz
defaultModeId 2   ← 默认就是 90 Hz
```

所以硬件确实支持 **60 / 90 Hz**，而且 GSI 默认模式是 **90 Hz**。

## 2. 为什么设置里找不到

当前 TrebleDroid AOSP 16 GSI 的 **设置 → 显示** 只有：

- 亮度
- 锁定显示屏
- 深色主题
- 显示大小和文字
- 颜色

**没有“刷新率 / 平滑显示”选项**。这是 GSI 的 Settings 没有包含 `RefreshRatePreferenceController` / 对应 overlay，不是硬件不支持。

## 3. 用 adb 设置

Android framework 直接读取三个 System 设置：

```
peak_refresh_rate
min_refresh_rate
user_refresh_rate
```

### 强制 90 Hz

```bash
adb shell settings put system peak_refresh_rate 90
adb shell settings put system min_refresh_rate 90
adb shell settings put system user_refresh_rate 90
```

### 强制 60 Hz（省电）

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

> 这三个设置会持久化，重启后仍然有效。

## 4. 脚本

```powershell
# 固定 90 Hz
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 90 -Execute

# 固定 60 Hz
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 60 -Execute

# 自适应 60–90 Hz
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 90 -Adaptive -Execute
```

不带 `-Execute` 只打印计划。

## 5. 固化 90 Hz（Magisk 模块）

`gigax_tweaks` 模块的 `service.sh` 在 `sys.boot_completed=1` 后执行：

```sh
settings put system peak_refresh_rate 90
settings put system min_refresh_rate 90
settings put system user_refresh_rate 90
```

所以**每次开机都会强制 90 Hz**，即使之前手动改成 60，重启后也会回到 90。

安装/更新模块：

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\install-module.ps1 -Execute
```

验证：

```bash
adb shell su -c 'tail -20 /cache/gigax_tweaks.log'
# 应看到 refresh_rate max=90 min=90 user=90

adb shell dumpsys display | grep -E 'mActiveModeId=|mActiveSfDisplayMode=' | head -2
# mActiveModeId=2, vsyncRate=90.0
```

如果你想**永久 60 Hz**：把 `gsi-a16/module/gigax_tweaks/service.sh` 里这三个 `90` 改成 `60`，重新安装模块并重启；或者直接停用 `gigax_tweaks` 模块（但会同时失去 zram/手势/电话修复）。

## 6. 验证

```bash
adb shell dumpsys display | grep -E 'mActiveModeId=|mActiveSfDisplayMode=' | head -2
adb shell settings get system peak_refresh_rate
adb shell settings get system min_refresh_rate
adb shell settings get system user_refresh_rate
```

90 Hz 时应看到：

```
mActiveModeId=2
mActiveSfDisplayMode=DisplayMode{... vsyncRate=90.0 ...}
```

60 Hz 时：

```
mActiveModeId=1
mActiveSfDisplayMode=DisplayMode{... vsyncRate=60.0 ...}
```

## 7. 想要 UI 开关？

GSI 设置里没有，可以用：

- 第三方“Refresh Rate”类 App / Quick Settings tile；
- 自己写一个小的快捷设置 tile 或 Magisk 模块（开机根据设置值切换）。

本项目只提供 adb 脚本；不额外塞一个常驻 App，避免增加变量。

## 8. 建议

- 90 Hz 更顺滑，但更耗电；
- 60 Hz 更省电；
- 想平衡就用自适应 60–90 Hz；
- 如果发现某些 App 动画掉帧，先确认 `mActiveModeId` 是 2（90 Hz），再排查 App 自身限帧。
