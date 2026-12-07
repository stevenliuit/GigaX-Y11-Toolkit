# 03 · Root：Magisk init_boot 与 PHH su 冲突修复

## 1. 这台机器的 root 在 `init_boot`，不是 `boot`

GigaX Y11 是 GKI 内核，ramdisk 在 `init_boot_a/b`（8 MB），`boot_a/b` 是 64 MB 的内核/ramdisk 组合。Magisk 要补丁的是 **`init_boot`**，不是 `boot`。

原厂备份：

```
backup\dump\init_boot_a
backup\dump\init_boot_b
```

## 2. 刷 Magisk 补丁

### 2.1 用现成的补丁镜像

父仓库已带：

```
GigaX-Y11-Toolkit/images/Magisk-v31.1.apk
GigaX-Y11-Toolkit/images/magisk_patched_init_boot.img
```

`magisk_patched_init_boot.img` 是针对原厂 Android 15 build `AP3A.240905.015.A2 / 67` 的 `init_boot` 补丁版。固件版本不同请自己重新补丁。

刷入（fastbootd）：

```bash
adb reboot fastboot
fastboot flash init_boot_a images\magisk_patched_init_boot.img
fastboot flash init_boot_b images\magisk_patched_init_boot.img
fastboot reboot
```

### 2.2 自己补丁

1. 安装 `Magisk-v31.1.apk`；
2. 把原厂 `init_boot_a` 推到手机：

   ```bash
   adb push backup\dump\init_boot_a /sdcard/Download/init_boot.img
   ```

3. Magisk App → 安装 → **选择并修补一个文件** → 选 `init_boot.img`；
4. 拉回补丁镜像：

   ```bash
   adb pull /sdcard/Download/magisk_patched-31100_xxxxx.img magisk_patched.img
   ```

5. fastbootd 刷入：

   ```bash
   adb reboot fastboot
   fastboot flash init_boot_a magisk_patched.img
   fastboot flash init_boot_b magisk_patched.img
   fastboot reboot
   ```

> 解锁状态下 LK 对 `init_boot` 的 AVB hash 错误是放行的，所以 Magisk 补丁不需要重新用 OEM key 签名。当前实测 `init_boot_a/b` 的 hash 与原厂 digest 不一致，仍能启动。

## 3. 为什么 Magisk App 会显示“未安装”

这是本项目最绕的一点。

TrebleDroid GSI 自带 **PHH su**：

```
/system/etc/init/su.rc
service sudaemon /system/bin/phh-su --daemon
```

它启动后会把 PHH 的 su 覆盖到：

```
/system/xbin/magisk
/debug_ramdisk/magisk
```

于是：

```bash
su -v
# 17 me.phh.superuser cm-su subind suinit
```

Magisk App 检查 `su -v` / `magisk -v` 时看到 PHH，就认为 Magisk 没安装。**init_boot 的补丁本身没有问题**，Magisk 守护进程也在跑，只是 App 的检测被 PHH 抢了。

## 4. 修复：模块 overlay

`gigax_tweaks` 模块在安装时（`customize.sh`）从你已安装的 Magisk 中复制二进制：

```
system/bin/phh-su   -> Magisk 二进制
system/xbin/magisk  -> Magisk 二进制
```

- `sudaemon` 启动的是 Magisk 二进制（`magisk --daemon`），不再挂 PHH；
- GSI 的 `/system/xbin/su -> ./magisk` 现在解析到 Magisk；
- **不覆盖 `system/xbin/su`**，保留 symlink，避免递归 bind / safe mode；
- `/debug_ramdisk/magisk` 不会被 PHH 覆盖，Magisk App 能正确识别。

### 安装

```powershell
powershell -ExecutionPolicy Bypass -File .\gsi-a16\scripts\install-module.ps1 -Execute
```

或手动：

1. 把 `module/gigax_tweaks` 打包成 zip（`module.prop` 在 zip 根目录）；
2. 推到手机：

   ```bash
   adb push gigax_tweaks.zip /data/local/tmp/
   ```

3. 用 Magisk 安装：

   ```bash
   adb shell su -c "/data/adb/magisk/magisk --install-module /data/local/tmp/gigax_tweaks.zip"
   ```

4. 重启。

> 不要直接 `cp` 模块文件夹到 `/data/adb/modules` 而跳过 `customize.sh`，否则不会生成 `system/bin/phh-su` / `system/xbin/magisk`，App 仍可能显示未安装。

## 5. 授权 Shell

重启后打开 Magisk App：

1. 底部 **超级用户**；
2. 找到 **Shell / SharedUID / com.android.shell**；
3. 把右侧开关打开（如果没自动允许）。

验证：

```bash
su -v
# 31.1:MAGISKSU

su -c id
# uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0
```

Magisk App 首页应显示：

```
Magisk
31.1 (31100)
重新安装
Ramdisk  是
App      31.1 (31100)
```

## 6. 不要做的事

- ❌ 手动 `setprop ctl.stop sudaemon`，再在同一个 `su` 会话里 bind `/system/xbin/su`：
  这会杀掉 PHH su 父进程，导致脚本中断；还可能触发 Magisk safe mode / bootloop 计数。
- ❌ 覆盖 `system/xbin/su` 这个 symlink（之前的 `system/xbin/su` overlay 会导致递归 bind / safe mode）。
- ❌ 直接用 `/debug_ramdisk/magisk` 作为 bind 源去覆盖 `/system/xbin/su`。
- ✅ 用模块 overlay `system/bin/phh-su` + `system/xbin/magisk`，保留 `system/xbin/su` symlink。

## 7. 如果以后移除模块

- PHH su 会回来，Magisk App 可能再次显示“未安装”；
- 重新启用/安装 `gigax_tweaks`，重启即可。

## 8. 模块还做了什么

`gigax_tweaks` 同时负责：

| 功能 | 实现 |
|---|---|
| 8 GB zram | `post-fs-data.sh` 设置 `disksize=8589934592`，`service.sh` 兜底 |
| 手势导航 | `system.prop` / `post-fs-data.sh` 设置 `qemu.hw.mainkeys=0`；`settings put secure navigation_mode 2` + gestural overlay |
| DSDS 电话修复 | `ro.telephony.sim_slots.count=2`、`ro.telephony.phone_count=2` |
| vendor fstab | bind `/data/adb/modules/gigax_tweaks/vendor/etc/fstab.enableswap` 到 `/vendor/etc/fstab.enableswap` |

日志：

```bash
adb shell su -c 'cat /cache/gigax_tweaks.log'
```
