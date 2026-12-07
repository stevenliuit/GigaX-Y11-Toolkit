# 02 · GSI：下载、空间、vbmeta_system、刷入

## 1. 选的是哪个 GSI

| 项目 | 值 |
|---|---|
| 名称 | TrebleDroid AOSP 16.0 arm64 vanilla（无 GApps） |
| 下载 | https://github.com/TrebleDroid/treble_experimentations/releases/download/ci-20250617/system-td-arm64-vanilla.img.xz |
| 压缩包 | `system-td-arm64-vanilla.img.xz`，774,420,196 bytes |
| 压缩包 SHA256 | `d06c66e45c6d1e8d61b45d1261a65cb7ccf2e7946739602011e500a12ae55ad6` |
| 解压后 | `system-td-arm64-vanilla.img`，2,211,401,728 bytes |
| 解压后 SHA256 | `a0704a7909328cc077f314f25ed47c5ce02b4a095cc932dd36060e4a90d333a8` |
| Build | `google/treble_arm64_bvS/tdgsi_arm64_ab:16/BP2A.250605.031.A3/250617` |
| Android | 16 / SDK 36 |
| ABI | arm64-v8a |
| GSI key | `cdbb77177f731920bbe0a0f94f84d9038ae0617d`（SHA256_RSA2048） |
| Hashtree root | `f403deb9fd471339ef2295b93b9d094d0426f3b397310d605b8cefa35994a7bc` |

这是 **vanilla（无 Google 套件）**，符合“干净纯净”的需求。要 Play Store 就换 `gN` 版本；本项目不包含 GApps。

## 2. 我们有没有“改 GSI 镜像”？

**没有改 `system.img` 本身。**

- GSI 镜像自带 AVB footer / hashtree / 签名（key `cdbb7717…`）；
- 我们原样刷入 `system_a`；
- 唯一“改”的是 **单独重建 `vbmeta_system`**，让它描述 GSI 的 hashtree，并用 TomKing key 重签。

所以：

```
system_a          = 原版 GSI（未修改，保留原签名）
vbmeta_system_a/b = 重签的 1 MB vbmeta（rollback 0）
```

## 3. `super` 空间问题

原厂 `super` = **4100 MB**，逻辑分区：

| 分区 | 原厂大小 |
|---|---:|
| `system_a` | 1,215 MiB |
| `product_a` | 1,296 MiB |
| `system_ext_a` | 422 MiB |
| `vendor_a` | 781 MiB |
| `odm_a` | 51 MiB |
| `system_dlkm_a` / `vendor_dlkm_a` | ~9 MiB |

GSI 需要 `system_a` ≥ **2,109 MiB**（2,211,401,728 bytes）。删除 `product_a` 和 `system_ext_a`，各重建 16 MiB 空 ext4：

```
2,109 (system) + 16 (product) + 16 (system_ext)
+ 781 (vendor) + 51 (odm) + 9 (dlkm) = 2,982 MiB  <  4,100 MiB
```

剩余约 1.1 GiB，足够。

> 为什么空分区也要保留：原厂 fstab 对 `product` / `system_ext` 有 `wait`，直接删除会让 first-stage mount 等不到分区而卡住。空 ext4 能被挂载，GSI 自己带的产品/扩展内容不受影响。

## 4. 准备

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\prepare-gsi.ps1
```

脚本做的事：

1. 下载 `system-td-arm64-vanilla.img.xz`（如不存在）；
2. 校验 SHA256；
3. 用 Python `lzma` 解压；
4. 校验解压后 SHA256；
5. 下载 `rsa4096_vbmeta.pem`（TomKing062）；
6. 用 `avbtool.py make_vbmeta_image` 生成 `vbmeta_system_td_a16_r0.img`；
7. 解压 `prebuilt/product_empty.img.gz` 为 `product_empty.img`；
8. 打印 `avbtool info_image`。

也可以手动：

```bash
python tools/avbtool.py info_image --image system-td-arm64-vanilla.img

python tools/avbtool.py make_vbmeta_image \
  --include_descriptors_from_image system-td-arm64-vanilla.img \
  --rollback_index 0 \
  --padding_size 1048576 \
  --algorithm SHA256_RSA4096 \
  --key keys/rsa4096_vbmeta.pem \
  --output vbmeta_system_td_a16_r0.img
```

## 5. 刷入（fastbootd）

**必须在 fastbootd（userspace fastboot）下刷**，不是 bootloader fastboot。bootloader fastboot 在这台 Unisoc 上写 vbmeta 容易卡 USB。

进入：

```bash
adb reboot fastboot
fastboot getvar is-userspace   # 期望 yes
fastboot getvar current-slot   # 期望 a
```

如果 `is-userspace: no`：

```bash
fastboot reboot fastboot
# 或 recovery（音量下 + 电源）→ Enter fastboot
```

### 5.1 低风险测试

```bash
fastboot flash vbmeta_system_a test_vbmeta_system_tk_padded.img
fastboot reboot
```

能开机 → 继续。不能开机 → 刷回原厂 `vbmeta_system_a`。

### 5.2 完整刷入

以下以 active slot `a` 为例：

```bash
adb reboot fastboot

fastboot delete-logical-partition product_a
fastboot delete-logical-partition system_ext_a

fastboot flash system system-td-arm64-vanilla.img
fastboot flash vbmeta_system_a vbmeta_system_td_a16_r0.img
fastboot flash vbmeta_system_b vbmeta_system_td_a16_r0.img

fastboot create-logical-partition product_a 16777216
fastboot flash product_a product_empty.img
fastboot create-logical-partition system_ext_a 16777216
fastboot flash system_ext_a product_empty.img

fastboot erase metadata
fastboot erase userdata
fastboot reboot
```

**不要刷 `vbmeta_a/b`。** 顶层必须保持原厂。

### 5.3 第一次开机

- 2–5 分钟黑屏/logo 是正常的；
- 如果 10 分钟后仍然 logo → 黑 → logo 循环，是 bootloader 拒绝（签名/rollback），走恢复；
- 如果一直停在 logo 不动，先等够 5 分钟。

## 6. 刷完后的状态

```bash
adb shell getprop ro.build.version.release   # 16
adb shell getprop ro.build.fingerprint       # .../treble_arm64_bvS...:16/...
adb shell df -h /data                        # 53G
adb shell getprop ro.boot.verifiedbootstate  # orange
```

## 7. 恢复

- 只恢复 vbmeta_system：

```bash
fastboot flash vbmeta_system_a backup\dump\vbmeta_system_a
fastboot flash vbmeta_system_b backup\dump\vbmeta_system_b
fastboot erase metadata
fastboot reboot
```

- 恢复整个 super：

```bash
fastboot flash super backup\dump\super
fastboot flash vbmeta_system_a backup\dump\vbmeta_system_a
fastboot flash vbmeta_system_b backup\dump\vbmeta_system_b
fastboot erase metadata
fastboot erase userdata
fastboot reboot
```

fastbootd 进不去 → BROM / `spd_dump` 刷回 `backup\dump`。

## 8. 备选 GSI

| GSI | 适用 |
|---|---|
| TrebleDroid A16 arm64 vanilla | 本项目验证通过，纯净 |
| LineageOS 22.2 arm64 vanilla（Android 15） | 与 vendor A15 更贴近；需要另外下载 |
| TrebleDroid A15 arm64-ab vanilla | 更保守的 A15 选择 |

> 不建议用 A7s 文章里的 LineageOS 19.1（Android 12L）：太老，且那篇的“空白 vbmeta”方法不适用于这台 LK。
