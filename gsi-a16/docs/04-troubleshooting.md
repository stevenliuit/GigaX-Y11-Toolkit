# 04 · 故障排查

## 1. Magisk 进入 safe mode / 模块突然不生效

### 现象

- Magisk App 显示模块存在，但 zram 没变、手势没生效；
- `/data/adb/modules/gigax_tweaks/disable` 出现；
- `/cache/magisk.log` 里有：

```
* Safe mode triggered
```

### 原因

Magisk 的 `post-fs-data` 会做：

```
boot_cnt = get_db_setting("bootloop")
set_db_setting("bootloop", boot_cnt + 1)
safe_mode = boot_cnt >= 2
         || persist.sys.safemode == "1"
         || ro.sys.safemode == "1"
         || check_key_combo()
```

只要连续两次启动没有走到 `boot_complete`，下一次就会进 safe mode，并给所有模块创建 `disable` 文件。

本项目里最常见的原因是 `com.android.phone` 在 DSDS 设备上崩溃，导致 system_server 不稳定/重启，bootloop 计数升高。

### 处理

```bash
adb shell su -c 'ls /data/adb/modules/gigax_tweaks/disable'
adb shell su -c 'rm -f /data/adb/modules/gigax_tweaks/disable'
adb reboot
```

如果电话还在崩，先确认模块的 `post-fs-data.sh` 是否设置了：

```bash
adb shell getprop ro.telephony.sim_slots.count   # 2
adb shell getprop ro.telephony.phone_count       # 2
```

如果模块没跑（safe mode），先让设备完成一次正常启动（boot_complete 会把 bootloop 计数重置为 0），再重启一次。

### 不要

- 不要反复强刷 vbmeta；
- 不要手动 `ctl.stop sudaemon` 然后在同一个 su 会话里做 bind（会杀掉 PHH su 父进程，导致脚本中断）。

---

## 2. `com.android.phone` 反复崩溃

### 现象

```
java.lang.ArrayIndexOutOfBoundsException: length=1; index=1
at com.android.internal.telephony.uicc.UiccController.onGetIccCardStatusDone
```

### 原因

vendor 是 DSDS（双卡双待，2 个物理 slot），但 GSI 框架默认按 1 个 physical slot 初始化 `mUiccSlots`；modem 上报 slot 1 时数组越界。

### 修复

`gigax_tweaks` 的 `system.prop` / `post-fs-data.sh` 设置：

```
ro.telephony.sim_slots.count=2
ro.telephony.phone_count=2
```

验证：

```bash
adb shell getprop ro.telephony.sim_slots.count
adb shell getprop ro.telephony.phone_count
```

重启后 `com.android.phone` 应该稳定。当前设备两个卡槽都没插卡时会显示：

```
gsm.sim.state = ABSENT,ABSENT
```

插卡后再测试通话/短信/移动数据。

---

## 3. zram 不是 8 GB

```bash
adb shell su -c 'cat /sys/block/zram0/disksize'
# 期望 8589934592

adb shell su -c 'cat /proc/swaps'
# 期望 /dev/block/zram0 8388604
```

模块日志：

```bash
adb shell su -c 'tail -20 /cache/gigax_tweaks.log'
```

应看到：

```
zram before: 0
zram after: 8589934592
```

如果模块被 safe mode 禁用，先按第 1 节处理。

手动即时扩容（不需要重启）：

```bash
adb shell su -c 'swapoff /dev/block/zram0'
adb shell su -c 'echo 1 > /sys/block/zram0/reset'
adb shell su -c 'echo 8589934592 > /sys/block/zram0/disksize'
adb shell su -c 'mkswap /dev/block/zram0'
adb shell su -c 'swapon /dev/block/zram0'
```

> 2.75 GB 物理内存下 8 GB zram 比较激进，可能加重抖动；可自行改成 4 GB（`4294967296`）。

---

## 4. 手势导航不生效

检查：

```bash
adb shell settings get secure navigation_mode
# 期望 2

adb shell cmd overlay list | grep navbar
# 期望 [x] com.android.internal.systemui.navbar.gestural
```

如果不是：

```bash
adb shell settings put secure navigation_mode 2
adb shell cmd overlay enable com.android.internal.systemui.navbar.gestural
```

`qemu.hw.mainkeys` 可能被 GSI 的 PHH init 重置：

```
/system/etc/init/vndk.rc:
on property:persist.sys.phh.mainkeys=*
    setprop qemu.hw.mainkeys ${persist.sys.phh.mainkeys}
```

可以设置：

```bash
adb shell su -c 'setprop persist.sys.phh.mainkeys 0'
```

实测即使 `qemu.hw.mainkeys` 显示为空，gestural overlay 下左边缘返回仍然可用。

---

## 5. WiFi “无法访问互联网”

原因通常是 GSI 默认用 Google 的 captive portal / NTP，国内网络访问不了。

一键修复：

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\fix-network-cn.ps1
```

它设置：

```
captive_portal_mode = 0
captive_portal_http_url = http://connectivitycheck.platform.hicloud.com/generate_204
captive_portal_https_url = https://connectivitycheck.platform.hicloud.com/generate_204
ntp_server = ntp.aliyun.com
private_dns_mode = off
auto_time = 1
auto_time_zone = 1
persist.sys.timezone = Asia/Shanghai
```

然后切换一次 WiFi。如果没自动重连，在设置里点一下已保存的网络。

验证：

```bash
adb shell ping -c 3 223.5.5.5
adb shell ping -c 3 ntp.aliyun.com
adb shell date
```

设备时间如果差一年，先按 PC 时间校正：

```powershell
$d = Get-Date -Format "MMddHHmmyyyy.ss"
adb shell su -c "settings put global auto_time 0; date $d; settings put global auto_time 1"
```

---

## 6. 相机 / 蓝牙测试

相机：

```bash
adb shell dumpsys media.camera | grep -E "Number of camera devices|Device [01]"
# 期望 Number of camera devices: 2

adb shell am start -n com.android.camera2/com.android.camera.CameraActivity
```

实拍一张后检查：

```bash
adb shell ls -lt /sdcard/Pictures | head
```

蓝牙：

```bash
adb shell dumpsys bluetooth_manager | grep -E "^  state:|address:"
# 期望 state: ON
```

---

## 7. fastboot / fastbootd 问题

- 所有 `vbmeta`、逻辑分区、`erase userdata` 操作都在 **fastbootd** 做；
- 确认：

```bash
fastboot getvar is-userspace   # yes
```

- 如果显示 `no`：

```bash
fastboot reboot fastboot
# 或 recovery（音量下 + 电源）→ Enter fastboot
```

- bootloader fastboot 写 vbmeta 容易卡 USB，不要用。

---

## 8. 恢复原厂

### 只恢复 vbmeta_system

```bash
adb reboot fastboot
fastboot flash vbmeta_system_a backup\dump\vbmeta_system_a
fastboot flash vbmeta_system_b backup\dump\vbmeta_system_b
fastboot erase metadata
fastboot reboot
```

### 恢复 super

```bash
adb reboot fastboot
fastboot flash super backup\dump\super
fastboot flash vbmeta_system_a backup\dump\vbmeta_system_a
fastboot flash vbmeta_system_b backup\dump\vbmeta_system_b
fastboot erase metadata
fastboot erase userdata
fastboot reboot
```

### 恢复原厂 init_boot

```bash
fastboot flash init_boot_a backup\dump\init_boot_a
fastboot flash init_boot_b backup\dump\init_boot_b
```

fastbootd 进不去 → BROM / `spd_dump`。备份在 `backup\dump`，不要只留在电脑上，另外存一份。

## 9. WebView Shell / 首页搜索打不开

### 现象

- 应用列表里的 **WebView Shell**（`org.chromium.webview_shell`）一打开就闪退；
- 桌面/首页搜索没有结果，或搜索应用崩溃；
- `logcat` 里出现：

```
android.webkit.WebViewFactory$MissingWebViewPackageException:
Failed to load WebView provider: No WebView installed
```

### 原因

GSI 里有 `com.android.webview`，但 `WebViewUpdateService` 没有选中任何 provider：

```
adb shell dumpsys webviewupdate
# Current WebView package is null
# Preferred WebView package: none
```

所以任何用 WebView 的 App（WebView Shell、launcher 搜索、部分浏览器/内嵌网页）都会报 “No WebView installed”。

### 修复

```bash
adb shell cmd webviewupdate set-webview-implementation com.android.webview
```

或者：

```bash
adb shell settings put global webview_provider com.android.webview
```

检查：

```bash
adb shell dumpsys webviewupdate | head -8
# Current WebView package (name, version):
#   (com.android.webview, 133.0.6943.137)

adb shell settings get global webview_provider
# com.android.webview
```

然后再打开 WebView Shell，应该能正常加载页面。

`gigax_tweaks` v1.4 的 `service.sh` 会在开机后自动执行这个检查并选中 `com.android.webview`，日志：

```bash
adb shell su -c 'grep webview_provider /cache/gigax_tweaks.log | tail -3'
```

### 注意

如果 `com.android.webview` 不存在，需要先安装一个 WebView provider（Google WebView / Bromite / Mulch 等），并确保它被 `WebViewUpdateService` 识别。

