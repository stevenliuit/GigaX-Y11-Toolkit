# GigaX Y11 — Android 16 GSI / AVB 重签 / Magisk Root

**中文** | [English](README.en.md)

> 设备：**GigaX Y11**（Unisoc SC9863A，`s9863a1h10_go`，原厂 Android 15，A/B + 动态分区，`super` 4100 MB）
> 状态：**2026-12-07 真机验证通过**
> 结果：TrebleDroid AOSP 16 arm64 vanilla GSI，`/data` 53 GB，Magisk 31.1，手势导航，8 GB zram，DSDS 电话修复，蓝牙/相机/WiFi 正常。

---

## ⚠️ 免责声明

刷 `super`、`vbmeta_system`、`init_boot` 都有变砖风险。**先做完整备份**（见父目录 `GigaX-Y11-Toolkit/scripts/backup.ps1`），并保留 `super`、`vbmeta_a/b`、`vbmeta_system_a/b` 的原厂文件。操作自负风险。

本仓库**不包含**：
- 你的 `super` / `userdata` 备份（设备特定，体积大）；
- GSI 镜像本体（约 2.2 GB，见下方官方地址）；
- Magisk 二进制（由 `customize.sh` 从你已安装的 Magisk 中复制，避免重复分发）。

---

## 一、这套东西解决了什么

| 问题 | 解决方式 |
|---|---|
| Unisoc LK 不认 `--disable-verity`，改 boot/system 就 bootloop | **不关校验，改为让校验通过**：保留原厂顶层 `vbmeta`，用 GSI 自己的 hashtree 重建 `vbmeta_system`，用 TomKing062 公开的 `rsa4096_vbmeta.pem` 重新签名 |
| 原生刷 GSI 被 AVB 信任链挡住 | 不改顶层 `vbmeta_a/b`；只替换 `vbmeta_system_a/b`。解锁状态下 LK 对 chain 分区允许校验错误 |
| GSI 太大，`super` 放不下 | 删除 `product_a` / `system_ext_a`，各重建 16 MB 空 ext4，把 `system_a` 扩到 2.11 GB |
| 刷完 GSI 后 Magisk 显示“未安装” | GSI 自带 PHH su 会覆盖 `/system/xbin/magisk` 和 `/debug_ramdisk/magisk`；`gigax_tweaks` 模块把 Magisk 二进制覆盖到这两个路径，保留 `su` symlink |
| `com.android.phone` 在 DSDS 设备上崩溃 | 设置 `ro.telephony.sim_slots.count=2`、`ro.telephony.phone_count=2` |
| 8 GB zram / 手势导航 | `gigax_tweaks` 模块的 `post-fs-data.sh` / `service.sh` / `system.prop` |
| WiFi “无法访问互联网” | 关闭 Google captive portal 检测，NTP/时区/私有 DNS 改为国内设置 |

详细原理：
- [docs/01-avb.md](docs/01-avb.md) — AVB 校验链、key、为什么不能刷顶层 vbmeta
- [docs/02-gsi.md](docs/02-gsi.md) — GSI 地址、空间计算、`vbmeta_system` 重建、fastbootd 刷入
- [docs/03-root.md](docs/03-root.md) — Magisk init_boot、PHH su 冲突、模块 overlay、App 授权
- [docs/04-troubleshooting.md](docs/04-troubleshooting.md) — safe mode、电话崩溃、zram、WiFi、恢复
- [docs/05-verify.md](docs/05-verify.md) — 验证命令与预期输出
- [docs/06-refresh-rate.md](docs/06-refresh-rate.md) — 60/90 Hz 刷新率设置

---

## 二、GSI 镜像

| 项目 | 值 |
|---|---|
| 名称 | TrebleDroid AOSP 16.0 arm64 vanilla（无 GApps） |
| 下载 | https://github.com/TrebleDroid/treble_experimentations/releases/download/ci-20250617/system-td-arm64-vanilla.img.xz |
| 压缩包 | `system-td-arm64-vanilla.img.xz`（774,420,196 bytes） |
| 压缩包 SHA256 | `d06c66e45c6d1e8d61b45d1261a65cb7ccf2e7946739602011e500a12ae55ad6` |
| 解压后 | `system-td-arm64-vanilla.img`（2,211,401,728 bytes） |
| 解压后 SHA256 | `a0704a7909328cc077f314f25ed47c5ce02b4a095cc932dd36060e4a90d333a8` |
| Build | `google/treble_arm64_bvS/tdgsi_arm64_ab:16/BP2A.250605.031.A3/250617` |
| 分区 | `system`，Android 16 / SDK 36，arm64 |
| GSI AVB key | `cdbb77177f731920bbe0a0f94f84d9038ae0617d`（SHA256_RSA2048） |
| Root digest | `f403deb9fd471339ef2295b93b9d094d0426f3b397310d605b8cefa35994a7bc` |

> 纯净需求用这个 vanilla 包。要 Google Play 就换 `gN` 版本；本项目不包含 GApps。

---

## 三、快速开始

前提：
- Bootloader 已解锁（`ro.boot.flash.locked=0`，`ro.boot.verifiedbootstate=orange`）；
- Windows 10/11，已装好 ADB/fastboot 驱动；
- 手机能进 **fastbootd**（不是 bootloader fastboot）；
- 已做完整备份（尤其 `super`、`vbmeta_a/b`、`vbmeta_system_a/b`、`init_boot_a/b`）。

### 1. 准备 GSI 和 vbmeta

```powershell
# 在 GigaX-Y11-Toolkit 根目录
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\prepare-gsi.ps1
```

脚本会：
- 下载 TrebleDroid A16 GSI（如未下载）；
- 校验 SHA256；
- 解压 `.xz`；
- 下载 TomKing062 的 `rsa4096_vbmeta.pem`；
- 用 GSI 的 hashtree 生成 `vbmeta_system_td_a16_r0.img`（rollback 0，1 MB padding）；
- 解压 `product_empty.img.gz` 得到 16 MB 空 ext4；
- 打印 `avbtool info_image` 结果。

### 2. 低风险测试（推荐，不清数据）

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Test -Execute
```

只把 `test_vbmeta_system_tk_padded.img` 刷到 `vbmeta_system_<slot>`，重启验证 LK 是否接受非 OEM key。能开机就继续；不能开机用 `-Mode Restore` 或手动刷回原厂 `vbmeta_system`。

### 3. 完整刷入（会清空 /data）

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Full -Execute
```

会执行：
- 删除 `product_<slot>`、`system_ext_<slot>`；
- 刷 GSI 到 `system`；
- 刷重签的 `vbmeta_system_a/b`；
- 重建 16 MB 空 `product` / `system_ext`；
- `erase metadata`、`erase userdata`；
- 重启。第一次开机约 2–5 分钟。

### 4. 安装 `gigax_tweaks` 模块

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\install-module.ps1 -Execute
```

模块会：
- 从你已安装的 Magisk 中复制二进制到 `system/bin/phh-su` 和 `system/xbin/magisk`，修复 Magisk App 显示“未安装”；
- 设置 8 GB zram；
- 设置 `qemu.hw.mainkeys=0`，启用手势导航；
- 设置 DSDS 电话属性，修复 `com.android.phone` 崩溃；
- 绑定 `vendor/etc/fstab.enableswap`。

安装后重启，在 Magisk App → 超级用户里把 **Shell** 打开（如果没自动允许）。

### 5. 验证

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\verify-device.ps1
```

### 6. 可选：WiFi 国内网络修复

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\fix-network-cn.ps1
```

会设置：
- `captive_portal_mode=0`（关闭 Google 联网检测）；
- `captive_portal_*_url` 为华为 `connectivitycheck.platform.hicloud.com`；
- NTP 为 `ntp.aliyun.com`；
- 私有 DNS 关闭；
- 时区 `Asia/Shanghai`；
- 必要时按 PC 时间校正设备时间。

> 切换 WiFi 后如果没自动重连，在设置里点一下已保存的网络即可。

### 7. 可选：刷新率 60 / 90 Hz

`gigax_tweaks` 已通过 RRO 把 AOSP 的 **「流畅画面」** 开关加到 **设置 → 显示 → 其他显示控件**：开 = 90 Hz，关 = 60 Hz。脚本用于强制 min=max 或临时切换。

```powershell
# 固定 90 Hz
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 90 -Execute

# 固定 60 Hz（省电）
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 60 -Execute

# 自适应 60–90 Hz
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\set-refresh-rate.ps1 -Rate 90 -Adaptive -Execute
```

详见 [docs/06-refresh-rate.md](docs/06-refresh-rate.md)。

---

## 四、文件结构

```
gsi-a16/
├── README.md                     本文件
├── docs/
│   ├── 01-avb.md                 AVB 原理、key、重签方法
│   ├── 02-gsi.md                 GSI 下载、vbmeta_system、刷入
│   ├── 03-root.md                Magisk init_boot、PHH su 冲突、模块
│   ├── 04-troubleshooting.md     safe mode、电话、zram、WiFi、恢复
│   ├── 05-verify.md              验证命令
│   └── 06-refresh-rate.md        60 / 90 Hz 刷新率
├── scripts/
│   ├── prepare-gsi.ps1           下载/校验/解压/生成 vbmeta_system
│   ├── flash-gsi.ps1             Test / Full / Restore
│   ├── install-module.ps1        打包并安装 gigax_tweaks
│   ├── fix-network-cn.ps1        国内 captive portal / NTP / DNS
│   ├── verify-device.ps1         只读检查
│   ├── set-refresh-rate.ps1      60 / 90 Hz 刷新率
│   └── fetch-avb-keys.ps1        下载 TomKing062 AVB key
├── module/gigax_tweaks/          Magisk 模块源码
│   ├── module.prop
│   ├── customize.sh              安装时复制 Magisk 二进制
│   ├── post-fs-data.sh
│   ├── service.sh
│   ├── uninstall.sh
│   ├── system.prop
│   ├── files/GigaXSmoothDisplay.apk   Settings「流畅画面」RRO
│   └── vendor/etc/fstab.enableswap
├── rro/                           RRO 源码（Settings 刷新率开关）
├── prebuilt/
│   ├── vbmeta_system_td_a16_r0.img
│   ├── test_vbmeta_system_tk_padded.img
│   ├── product_empty.img.gz
│   └── SHA256SUMS
├── tools/
│   └── avbtool.py                AOSP avbtool
└── keys/
    └── README.md                  key 来源与 SHA256
```

---

## 五、验证结果（真机）

| 项目 | 结果 |
|---|---|
| 系统 | Android 16，TrebleDroid AOSP arm64 vanilla |
| Build | `google/treble_arm64_bvS/tdgsi_arm64_ab:16/BP2A.250605.031.A3/250617` |
| ABI | arm64-v8a |
| `/data` | 53 GB（物理 userdata） |
| `vbmeta_a/b` | 原厂 `364fe7bc…`，未被修改 |
| `vbmeta_system_a/b` | 重签 `29507f40…`（TomKing key，rollback 0） |
| `system_a` | GSI 2.11 GB，自带签名 `cdbb7717…` |
| Magisk | `su -v` = `31.1:MAGISKSU`，`su -c id` = `u:r:magisk:s0` |
| Magisk App | 显示 `31.1 (31100)` 已安装 |
| zram | 8 GB |
| 手势 | 左边缘返回可用 |
| 电话 | DSDS 属性已设置，`com.android.phone` 不崩溃；无 SIM 时显示 `ABSENT,ABSENT` |
| WiFi | 已连接，无“无法访问互联网” |
| 蓝牙 | ON |
| 相机 | 2 个摄像头，Camera2 可拍照 |
| WebView | 已选中 `com.android.webview`；WebView Shell 可打开，首页搜索恢复 |
| 刷新率 | 支持 60 / 90 Hz；默认 90 Hz；设置 → 显示 → 其他显示控件 → 流畅画面（开 90 / 关 60）；脚本可强制 min=max |

---

## 六、截图（刷入 Android 16 GSI 后）

| | |
|---|---|
| ![Android 16 系统信息](images/android16/android-info.png) | ![设置中的系统信息](images/android16/android-info-settings.png) |
| ![设置中的系统信息 2](images/android16/android-info-settings-2.png) | ![Magisk root](images/android16/android-maskroot.png) |

> 实机截图：TrebleDroid AOSP 16 arm64 vanilla，Magisk 31.1，53 GB `/data`。

---

## 七、恢复

### 只恢复 vbmeta_system

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Restore `
  -VbmetaSystemA ..\..\backup\dump\vbmeta_system_a `
  -VbmetaSystemB ..\..\backup\dump\vbmeta_system_b -Execute
```

### 恢复整个 super

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\flash-gsi.ps1 -Mode Restore `
  -SuperImage ..\..\backup\dump\super `
  -VbmetaSystemA ..\..\backup\dump\vbmeta_system_a `
  -VbmetaSystemB ..\..\backup\dump\vbmeta_system_b -Execute
```

> 恢复 `super` 会回到原厂动态分区布局；会清空 `/data`。fastbootd 进不去时用 BROM/`spd_dump` 刷回。

---

## 八、Credits / 来源

- **TomKing062** — Unisoc 解锁（CVE-2022-38694）与公开的 AVB `rsa4096` 签名 key：
  - https://github.com/TomKing062/CVE-2022-38694_unlock_bootloader
  - https://github.com/TomKing062/vendor_sprd_proprietories-source_packimage (`sign_image/config-unisoc`)
- **Vicemi / zte-blade-a51-revival** — A51 的 AVB 重签与 GSI 方法、`super` 空分区技巧：
  - https://github.com/Vicemi/zte-blade-a51-revival/wiki
  - https://xdaforums.com/t/guide-zte-blade-a51-p963f60-unisoc-sc9863a-root-gsi-lineageos-20.4801216/
- **TrebleDroid / phhusson** — AOSP GSI 与 PHH su：
  - https://github.com/TrebleDroid/treble_experimentations
- **topjohnwu / Magisk** — root：
  - https://github.com/topjohnwu/Magisk
- **AOSP avbtool** — AVB 解析与签名：
  - https://android.googlesource.com/platform/external/avb/
- **ilyakurdyukov / spd_dump** — Unisoc BROM 读写。

---

## 九、License / 注意

- 本仓库的文档和脚本：MIT（除非文件头另有说明）。
- `tools/avbtool.py` 来自 AOSP，Apache-2.0。
- `keys/` 不包含私钥；`rsa4096_vbmeta.pem` 由 `fetch-avb-keys.ps1` 从 TomKing062 的公开仓库下载。
- Magisk 二进制不随仓库分发，由 `customize.sh` 从设备现有 Magisk 复制。
- 不保证适用于其他 SC9863A 机型；不同 OEM 的 AVB key、分区布局、LK 行为都可能不同。
