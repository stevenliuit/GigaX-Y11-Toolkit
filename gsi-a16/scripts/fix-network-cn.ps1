param(
    [switch]$Execute
)

$ErrorActionPreference = 'Stop'

$GsiRoot  = Split-Path $PSScriptRoot -Parent
$RepoRoot = Split-Path $GsiRoot -Parent
$Tools    = Join-Path $RepoRoot 'tools'
$Adb = if (Test-Path (Join-Path $Tools 'adb.exe')) { Join-Path $Tools 'adb.exe' } else { 'adb' }

$commands = @(
    "settings put global captive_portal_mode 0",
    "settings put global captive_portal_http_url http://connectivitycheck.platform.hicloud.com/generate_204",
    "settings put global captive_portal_https_url https://connectivitycheck.platform.hicloud.com/generate_204",
    "settings put global captive_portal_fallback_url http://connectivitycheck.platform.hicloud.com/generate_204",
    "settings put global captive_portal_use_https 0",
    "settings put global ntp_server ntp.aliyun.com",
    "settings put global auto_time 1",
    "settings put global auto_time_zone 1",
    "settings put global private_dns_mode off",
    "settings delete global private_dns_specifier",
    "setprop persist.sys.timezone Asia/Shanghai"
)

Write-Host "=== WiFi / NTP / DNS -> China ===" -ForegroundColor Yellow
$commands | ForEach-Object { Write-Host "  $_" }

if (-not $Execute) {
    Write-Host "`nDry run only. Re-run with -Execute to apply." -ForegroundColor Yellow
    exit 0
}

foreach ($c in $commands) {
    Write-Host "> $c" -ForegroundColor Cyan
    & $Adb shell "su -c '$c'"
}

# Correct a badly wrong clock before NTP/TLS checks.
$date = (Get-Date).ToString('MMddHHmmyyyy.ss')
Write-Host "> set date $date" -ForegroundColor Cyan
& $Adb shell "su -c 'settings put global auto_time 0; date $date; settings put global auto_time 1'"

Write-Host "Toggling WiFi ..." -ForegroundColor Cyan
& $Adb shell "su -c 'svc wifi disable; sleep 3; svc wifi enable'"
Start-Sleep -Seconds 15

Write-Host "`n=== Status ===" -ForegroundColor Yellow
& $Adb shell "cmd wifi status | grep -E 'Wifi is|SSID' | head -3"
& $Adb shell "settings get global captive_portal_mode"
& $Adb shell "settings get global ntp_server"
& $Adb shell "getprop persist.sys.timezone"
& $Adb shell date
& $Adb shell "ping -c 2 223.5.5.5"
& $Adb shell "ping -c 2 ntp.aliyun.com"

Write-Host "`nIf WiFi did not reconnect, open Settings -> WiFi and tap the saved network." -ForegroundColor Yellow
