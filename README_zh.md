# GigaX Y11 — 备份 / 解锁 Bootloader / Root 工具包

适用于 **GigaX Y11**（紫光展锐 Unisoc SC9863A，`s9863a1h10_go` /
"Spreadtrum SP9863A-1H10 Board"，Android 15，GKI，A/B + 动态分区）的
完整工具、脚本与文档。

所有流程均于 2026-12-06/07 在真机上验证通过。

## 文档导航

| 文档 | English | 中文 |
|---|---|---|
| 备份 / 解锁 / Root 工具包 | [README.md](README.md) | [README_zh.md](README_zh.md) |
| Android 16 GSI / AVB 重签 / Magisk Root | [gsi-a16/README.en.md](gsi-a16/README.en.md) | [gsi-a16/README.md](gsi-a16/README.md) |
| 命令速查 | [docs/COMMANDS.md](docs/COMMANDS.md) | [docs/COMMANDS.md](docs/COMMANDS.md) |

---

## ⚠️ 免责声明

刷写 bootloader 与绕过签名存在变砖风险，操作自负。**务必先运行
`scripts\backup.ps1` 完整备份** —— 这是你回到已知良好固件的唯一途径，
备份文件夹请离线保存。

---

## 设备信息

| 项目 | 值 |
|---|---|
| 型号 | GigaX Y11 |
| 芯片 | Unisoc SC9863A（BROM 返回 `SPRD3`，uboot target `s9863a1h10_go`）|
| 系统 | Android 15 原厂，GKI 内核 5.15.149-android13-8 |
| 分区方案 | A/B，动态分区（`super` 4100MB），共 72 个分区 |
| 启动镜像 | GKI：ramdisk 在 `init_boot_a/b`（不是 `boot`）|
| userdata | `mmcblk0p72`，约 53GB |
| 下载模式 | BROM，USB `VID_1782:PID_4D00`（"SPRD U2S Diag"）|
| 漏洞 | CVE-2022-38694，执行地址 `0x4ee8` |
| fastbootd | 支持（`is-userspace: yes`）|

分区表（按 `r all` 顺序，单位 MB）：见英文文档中的完整列表。

---

## 目录结构

```
GigaX-Y11-Toolkit/
├── README.md                     英文主文档
├── README_zh.md                  本文件
├── docs/COMMANDS.md              单独命令速查（中英）
├── tools/                        spd_dump / adb / fastboot / gen_spl-unlock
├── fdl/                          fdl1 / fdl2 / fdl2-cboot / 漏洞 payload
├── preset/spl-unlock.bin         GigaX Y11 预置解锁 payload
├── images/magisk_patched_init_boot.img   Magisk 31.1 补丁后的 init_boot
└── scripts/
    ├── backup.ps1                完整固件备份（BROM）
    ├── unlock-bootloader.ps1     一键解锁 Bootloader
    └── flash-root-fastbootd.ps1  用 fastbootd 刷入 Magisk init_boot
```

**不附带全分区备份文件**（完整备份约 5GB 以上），请用 `backup.ps1` 自行生成。

---

## 效果图

### 解锁 Bootloader / Unlock

解锁完成后，Unisoc LK 每次开机会显示解锁提示：
`LOCK FLAG IS : UNLOCK!!!` + `SKIP VERIFY` + 解锁（orange）状态的标准
`corrupt` 警告。该警告**不阻挡启动**，手机会继续进入 Android；按电源键可跳过倒计时。

| 手机开机提示 | 提示文字特写 |
|---|---|
| ![解锁后的开机提示](docs/img/unlock-bootloader-warning.jpg) | ![解锁提示文字](docs/img/unlock-bootloader-info.jpg) |

### Root（Magisk）

原厂 Android 15 系统上运行 Magisk 31.1：超级用户页显示
`Shell (com.android.shell)` 已授权 —— 用 fastbootd 刷入
`images\magisk_patched_init_boot.img` 后 root 立即生效。

![Magisk 超级用户 - Shell 已授权](docs/img/root-magisk-superuser.jpg)

---

## 1. 备份（BROM 下载模式）

```
powershell -ExecutionPolicy Bypass -File .\scripts\backup.ps1
```

提示时把手机进入 BROM：

1. 拔掉 USB，**长按电源键约 30 秒**直到屏幕保持全黑；
2. **按住音量上键**再插 USB，保持约 20 秒。

脚本执行 `spd_dump ... r all`：备份全部固件分区，**不含 userdata/cache/blackbox**
（userdata 是 53GB 用户数据，请用 adb pull 或云备份）。

单独命令：

```
cd tools
spd_dump.exe --wait 300 exec_addr 0x4ee8 fdl ..\fdl\fdl1.bin 0x5000 fdl ..\fdl\fdl2.bin 0x9efffe00 exec path ..\backup r all reset
```

---

## 2. 解锁 Bootloader

前置：完成第 1 步完整备份。

```
powershell -ExecutionPolicy Bypass -File .\scripts\unlock-bootloader.ps1
```

自动流程（带重试）：

0. 备份 `splloader` / `uboot_a` / `uboot_b` → `work\`
1. 准备 spl-unlock payload（默认用预置版本；`-GenerateSpl` 从本机 spl 重新生成）
2. 擦除 `splloader`，把 `fdl2-cboot` 写进 `uboot_a/b`
   —— **此时手机无法开机、停在下载模式，这是正常现象**
3. 发送 payload（最多 3 轮，通常第 1 轮就写入 token）
4. 验证 `miscdata+0x2000` = 64 个非零字节
5. 恢复原厂 `uboot_a/b` 与 `splloader`
6. 重启

成功标志：`ro.boot.flash.locked = 0`、`ro.boot.verifiedbootstate = orange`。

---

## 3. Root（Magisk 刷入 init_boot）

先在手机上安装 `Magisk-v31.1.apk`（用于管理 root；**补丁镜像已附带**）。

```
powershell -ExecutionPolicy Bypass -File .\scripts\flash-root-fastbootd.ps1
```

脚本动作：

```
adb reboot fastboot
fastboot flash init_boot_a images\magisk_patched_init_boot.img
fastboot flash init_boot_b images\magisk_patched_init_boot.img
fastboot reboot
```

补丁镜像是本机型原厂 init_boot 经 Magisk 31.1 修补而来；其它固件版本请重新
用 Magisk 修补自己的 init_boot。只动 init_boot，无需改 vbmeta（解锁状态允许
校验错误 `SKIP VERIFY`）。

---

## 踩坑记录（调试前必读）

1. **BROM 没耐心**：USB 枚举后只应答约 15-20 秒，超时就直接开机。原工具
   25 秒静置会失败；应改为 1-3 秒，或先启动 `spd_dump --wait N` 再插线。
2. **每次枚举只能一个会话**：会话结束后端口会僵死
   （`usb_send failed (0/1)`），必须重新断电进 BROM。
3. **`spd_dump` 需要工作目录里有
   `custom_exec_no_verify_4ee8.bin`**（所以 `tools\` 里也放了一份）。
4. **PowerShell + cmd.exe 引号问题**：带引号的命令串直接传给 `cmd.exe /c "..."`
   会整段丢失参数（spd_dump 掉进 `BROM >` 交互符）。脚本改用临时 `.bat`
   执行 —— 自己写脚本时照做。
5. **`splloader` 不能用 `w_force` 写**（黑名单），必须用
   `wof splloader 0 <文件>`。
6. **锁定状态 ↔ metadata 加密密钥**：`/metadata` 里的 vold/keymaster 密钥
   与"验证启动状态"绑定。混用不同锁状态（例如恢复了解锁前的 `miscdata`，
   却保留解锁后创建的 `/metadata`）会导致 vold 报
   `keystore2 ... -33 INVALID_KEY_BLOB` → `init_user0_failed` →
   `Rebooting into recovery` 无限重启。处理：
   - 想保持锁定：恢复原厂 `metadata` + `miscdata`（全量还原）；
   - 想保持解锁：解锁后同时清空 `metadata` 和 `userdata`。
7. **"your device is corrupt / Press power button to pause"** 是 Unisoc LK
   对解锁（orange）状态的固定警告，解锁状态下不阻挡启动。
8. **清空 cache** 是恢复出厂的标准步骤之一，安全。

---

## 无限重启的抢救

1. 先冷启动：拔线 → 长按电源 30 秒 → 等 10 秒 → 短按开机。
2. 仍不行 → 进 fastbootd（recovery 菜单 → Enter fastboot）：
   依次 `fastboot erase userdata`、`fastboot erase metadata`、`fastboot reboot`。
3. 最坏情况：用第 1 步的备份通过 BROM 全量刷回（`w_force <分区> <文件>`，
   最后 `reset`）；**要回到原厂锁定状态请连 `miscdata` 一起刷**。

---

## 致谢

* Unisoc 下载协议：[TomKing062/spreadtrum_flash](https://github.com/TomKing062/spreadtrum_flash)
* 漏洞：CVE-2022-38694（splloader 签名绕过）
* Magisk：[topjohnwu/Magisk](https://github.com/topjohnwu/Magisk)
