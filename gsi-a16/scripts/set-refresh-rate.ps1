param(
    [ValidateSet('60', '90')]
    [string]$Rate = '90',
    [switch]$Adaptive,
    [switch]$Execute
)

$ErrorActionPreference = 'Stop'

$GsiRoot  = Split-Path $PSScriptRoot -Parent
$RepoRoot = Split-Path $GsiRoot -Parent
$Tools    = Join-Path $RepoRoot 'tools'
$Adb = if (Test-Path (Join-Path $Tools 'adb.exe')) { Join-Path $Tools 'adb.exe' } else { 'adb' }

$min = if ($Adaptive) { '60' } else { $Rate }
$max = $Rate

$commands = @(
    "settings put system peak_refresh_rate $max",
    "settings put system min_refresh_rate $min",
    "settings put system user_refresh_rate $max"
)

Write-Host "=== GigaX Y11 refresh rate ===" -ForegroundColor Yellow
Write-Host "Requested: min=$min Hz, max=$max Hz  (adaptive=$Adaptive)"
$commands | ForEach-Object { Write-Host "  $_" }

if (-not $Execute) {
    Write-Host "`nDry run only. Re-run with -Execute to apply." -ForegroundColor Yellow
    exit 0
}

foreach ($c in $commands) {
    & $Adb shell $c
}

Start-Sleep -Seconds 2
Write-Host "`nCurrent display mode:" -ForegroundColor Cyan
& $Adb shell "dumpsys display | grep -E 'mActiveModeId=|mActiveSfDisplayMode=|supportedRefreshRates' | head -4"
Write-Host "`nSettings:" -ForegroundColor Cyan
& $Adb shell "settings get system peak_refresh_rate; settings get system min_refresh_rate; settings get system user_refresh_rate"
