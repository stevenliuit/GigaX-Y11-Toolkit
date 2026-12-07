# 01 · AVB：为什么不“关校验”，而是重签

## 1. 这台设备的 AVB 结构

原厂 `vbmeta_a/b` 是顶层，OEM 自己的一套 RSA4096 key：

```
vbmeta_a/b 顶层              SHA1 364fe7bce962f5fafb859422b1e7404d2ab04287
├─ chain boot               e8e7bc411dc3948c73b366083605c2b68b483a6c
├─ chain dtbo               e8e7bc411dc3948c73b366083605c2b68b483a6c
├─ chain init_boot          f2ae13d6cf5e355c2d2195593981d5991acc0800
├─ chain vbmeta_system      127c229e7a688da5e61ceab4aa4c7d7c257a5f6a
├─ chain vbmeta_system_ext  bde245dc15ef46ebfcae3548fa5e210fb5892087
├─ chain vbmeta_vendor      e7ee9aaba9352cd4583a2e5c50b7b8773849e461
├─ chain vbmeta_product     92aaf8d386bbfd8581b2ddcd1171f90a379671b3
├─ chain vbmeta_odm         54c9172084ab7a3586c412f2bfa278a4a362ec7a
├─ chain vendor_boot        ec84cf1c2757e302c030083b53966a927f7c08a0
└─ chain l_modem/l_ldsp/l_gdsp/pm_sys  9368ab928048ef59ecc40584fc2e0c22a44d336f
```

A/B 两个槽的 key 完全一样（已逐字节核对）。这套 key **不是** TomKing062 公开的展锐 BSP 默认 key（`rsa4096_vbmeta.pem` 的 SHA1 是 `2597c218aae470a130f61162feaae70afd97f011`）。

## 2. 为什么 `--disable-verity` 没用

- Unisoc LK 的 `avb_slot_verify` 不认 AVB header 里的 “verity disabled” flag；
- fastboot 的 `--disable-verity` 还会改 `vbmeta` header，**破坏顶层签名**；
- 顶层 `vbmeta_a` 是唯一仍然被强制校验的东西；改它就会 bootloop / 卡 logo / 进 BROM。

所以路线不是“关”，而是“**让校验通过**”。

## 3. 我们实际做了什么

### 3.1 不碰顶层 `vbmeta_a/b`

顶层必须保持原厂 OEM 签名。**绝对不要**把 GSI 的 `vbmeta.img` 刷到 `vbmeta_a/b`。

### 3.2 只替换 `vbmeta_system_a/b`

GSI 的 `system.img` 尾部自带 AVB footer / hashtree，但设备原厂的 `vbmeta_system` 描述的是原厂 system，二者不匹配。

我们用 GSI 自己的 hashtree 重建一个独立的 `vbmeta_system`：

```bash
python avbtool.py make_vbmeta_image \
  --include_descriptors_from_image system-td-arm64-vanilla.img \
  --rollback_index 0 \
  --padding_size 1048576 \
  --algorithm SHA256_RSA4096 \
  --key rsa4096_vbmeta.pem \
  --output vbmeta_system_td_a16_r0.img
```

关键点：

| 参数 | 值 | 原因 |
|---|---|---|
| `--include_descriptors_from_image` | GSI `.img` | 复制 GSI 的 `system` hashtree（root digest `f403deb9…`） |
| `--rollback_index` | **0** | 本机原厂 `vbmeta_system` 是 0；不是 A51 的 1。用 1 会把 RPMB 计数抬高，回原厂 0 可能被拒 |
| `--padding_size` | `1048576` | 对齐 1 MB 分区 |
| `--key` | `rsa4096_vbmeta.pem` | TomKing062 公开的 BSP test key；不是 OEM key，但解锁 LK 容忍 |
| `--algorithm` | `SHA256_RSA4096` | 与 key 匹配 |

生成结果（本仓库 `prebuilt/vbmeta_system_td_a16_r0.img`）：

```
Public key (sha1): 2597c218aae470a130f61162feaae70afd97f011
Rollback Index:    0
Partition Name:    system
Image Size:        2176430080
Root Digest:       f403deb9fd471339ef2295b93b9d094d0426f3b397310d605b8cefa35994a7bc
```

### 3.3 解锁状态下的“容忍”

U-Boot 里有明确的字符串：

```
WARNNING: LOCK FLAG IS : UNLOCK, SKIP VERIFY!!!
Device Status is unlock, skip %s image verify!.
avb allow verification error in UNLOCK status while normal booting.
```

也就是说：

- 顶层 `vbmeta_a/b` 仍然要原厂；
- chain 分区（`vbmeta_system` 等）的签名/哈希错误在解锁状态被**允许**；
- 因此 `vbmeta_system` 用 TomKing key 签名也能启动；
- 如果重新锁 BL，这个 key 不匹配就会失败。**保持解锁。**

### 3.4 低风险验证

`prebuilt/test_vbmeta_system_tk_padded.img` 是“原厂 `vbmeta_system` 的描述符 + TomKing key”重签版：

- 描述符/哈希和原厂 system/system_ext 完全一致；
- 只是签名 key 不同；
- 刷到 `vbmeta_system_a`，如果能开机，就证明 LK 接受非 OEM key；
- 这个测试不动 `system`、不动 `vbmeta_a`，失败可刷回原厂 `vbmeta_system_a`。

```bash
adb reboot fastboot
fastboot flash vbmeta_system_a test_vbmeta_system_tk_padded.img
fastboot reboot
```

## 4. 怎么确认刷进去了

```bash
# 顶层还是原厂
adb shell "su -c 'sha256sum /dev/block/by-name/vbmeta_a /dev/block/by-name/vbmeta_b'"
# 期望 f7bb8a7fe868c1d0375f5fe009f8b670f7c5f066a2e8c1c4312cbc74f0cc5edf

# vbmeta_system 是我们重签的
adb shell "su -c 'sha256sum /dev/block/by-name/vbmeta_system_a /dev/block/by-name/vbmeta_system_b'"
# 期望 29507f40aaa3f9133e6eda75fbe38c40ad2fb93b22b4eb72881c28127c8e3ce2

# bootloader 计算的 vbmeta chain digest（会变化）
adb shell getprop ro.boot.vbmeta.digest
```

## 5. 不要做的事

- ❌ `fastboot --disable-verity --disable-verification flash vbmeta ...`
- ❌ 把 GSI 的 `vbmeta.img` 刷到 `vbmeta_a/b`
- ❌ 重新锁 BL
- ❌ 刷任何“空白 vbmeta”到顶层（A7s 那篇是 Android 10 的老 LK，不适用于这台 Android 15 的 LK）

## 6. 相关文件

| 文件 | 说明 |
|---|---|
| `prebuilt/vbmeta_system_td_a16_r0.img` | 给 GSI 用的重签 vbmeta_system |
| `prebuilt/test_vbmeta_system_tk_padded.img` | 原厂描述符 + TomKing key，低风险测试 |
| `scripts/prepare-gsi.ps1` | 自动下载 key、重建 vbmeta_system |
| `scripts/fetch-avb-keys.ps1` | 只下载 TomKing AVB key |
