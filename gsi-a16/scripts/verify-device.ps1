$ErrorActionPreference = 'Continue'

$GsiRoot  = Split-Path $PSScriptRoot -Parent
$RepoRoot = Split-Path $GsiRoot -Parent
$Tools    = Join-Path $RepoRoot 'tools'
$Adb = if (Test-Path (Join-Path $Tools 'adb.exe')) { Join-Path $Tools 'adb.exe' } else { 'adb' }

function Section([string]$Name) {
    Write-Host "`n=== $Name ===" -ForegroundColor Yellow
}

function Sh([string]$Command) {
    Write-Host "> $Command" -ForegroundColor DarkGray
    & $Adb shell $Command 2>&1
}

Section 'Device'
& $Adb devices
Sh 'getprop ro.build.version.release'
Sh 'getprop ro.build.version.sdk'
Sh 'getprop ro.build.fingerprint'
Sh 'getprop ro.product.cpu.abilist'
Sh 'getprop ro.boot.slot_suffix'
Sh 'getprop ro.boot.verifiedbootstate'
Sh 'getprop ro.boot.flash.locked'

Section 'Storage'
Sh 'df -h /data/user/0'

Section 'AVB / vbmeta'
Sh "su -c 'sha256sum /dev/block/by-name/vbmeta_a /dev/block/by-name/vbmeta_b'"
Sh "su -c 'sha256sum /dev/block/by-name/vbmeta_system_a /dev/block/by-name/vbmeta_system_b'"
Sh 'getprop ro.boot.vbmeta.digest'

Section 'Root / Magisk'
Sh 'su -v'
Sh "su -c id"
Sh 'pm list packages | grep topjohnwu'

Section 'zram'
Sh "su -c 'cat /sys/block/zram0/disksize'"
Sh "su -c 'cat /proc/swaps'"

Section 'Telephony / DSDS'
Sh 'getprop ro.telephony.sim_slots.count'
Sh 'getprop ro.telephony.phone_count'
Sh 'getprop gsm.sim.state'
Sh 'ps -A | grep com.android.phone'
Sh "logcat -d -b crash | grep -c 'com.android.phone'"

Section 'WiFi / time'
Sh "cmd wifi status | grep -E 'Wifi is|SSID' | head -3"
Sh 'date'
Sh 'ping -c 2 223.5.5.5'

Section 'Refresh rate'
Sh "dumpsys display | grep -E 'mActiveModeId=|mActiveSfDisplayMode=' | head -2"
Sh 'settings get system peak_refresh_rate'
Sh 'settings get system min_refresh_rate'
Sh 'cmd overlay list | grep com.gigax.smoothdisplay'

Section 'WebView'
Sh "dumpsys webviewupdate | head -8"
Sh 'settings get global webview_provider'

Section 'Bluetooth / camera'
Sh "dumpsys bluetooth_manager | grep -E '^  state:|address:' | head -3"
Write-Host "> dumpsys media.camera | Number of camera devices" -ForegroundColor DarkGray
& $Adb shell dumpsys media.camera 2>&1 | Select-String 'Number of camera devices'

Section 'gigax_tweaks log'
Sh "su -c 'tail -20 /cache/gigax_tweaks.log'"

Write-Host "`nDone. Expected: Android 16, 53G /data, vbmeta_a/b f7bb8a7f..., vbmeta_system 29507f40..., su 31.1:MAGISKSU, zram 8589934592, telephony 2/2." -ForegroundColor Green
