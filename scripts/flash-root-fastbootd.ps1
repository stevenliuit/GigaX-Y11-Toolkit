<#
.SYNOPSIS
    GigaX Y11 - flash the Magisk-patched init_boot through fastbootd.

.DESCRIPTION
    Prerequisites:
      * bootloader unlocked (see unlock-bootloader.ps1)
      * phone booted into Android with USB debugging enabled and authorized
      * Magisk app APK installed (optional for flashing, required to manage root)

    Steps:
      1. adb reboot fastboot        (userspace fastboot / fastbootd)
      2. fastboot flash init_boot_a images\magisk_patched_init_boot.img
      3. fastboot flash init_boot_b images\magisk_patched_init_boot.img
      4. fastboot reboot
      5. verify: magiskd running

    The patched image in images\ was produced by Magisk 31.1 from this
    device's own stock init_boot, so it is model/firmware specific.
    Only init_boot is touched - nothing else is flashed.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\flash-root-fastbootd.ps1
#>
[CmdletBinding()]
param(
    [string]$Image,
    [switch]$SkipReboot
)

$ErrorActionPreference = "Continue"
$Root  = Split-Path -Parent $PSScriptRoot
$Tools = Join-Path $Root "tools"
$Adb   = Join-Path $Tools "adb.exe"
$Fb    = Join-Path $Tools "fastboot.exe"
if (-not $Image) { $Image = Join-Path $Root "images\magisk_patched_init_boot.img" }

function Log($m) { "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $m | Write-Host }

if (-not (Test-Path $Image)) { Log "FATAL: missing image $Image"; exit 1 }
foreach ($f in @($Adb, $Fb)) { if (-not (Test-Path $f)) { Log "FATAL: missing $f"; exit 1 } }

Log "image: $Image"
Log "1) rebooting to fastbootd..."
& $Adb reboot fastboot 2>&1 | Out-Null

$deadline = (Get-Date).AddSeconds(120)
$found = $false
while ((Get-Date) -lt $deadline) {
    $o = (& $Fb devices 2>&1) -join "`n"
    if ($o -match '\S+\s+fastboot') { $found = $true; break }
    Start-Sleep -Seconds 3
}
if (-not $found) {
    Log "FATAL: fastbootd did not appear."
    Log "Fallback: on the phone press Vol+ + Power -> recovery menu -> Enter fastboot."
    exit 1
}
$isUserspace = (& $Fb getvar is-userspace 2>&1) -join "`n"
Log "fastbootd online ($($isUserspace.Trim()))"

Log "2) flashing init_boot_a..."
& $Fb flash init_boot_a $Image 2>&1 | Where-Object { $_ -match "OKAY|FAILED|error" } | ForEach-Object { Write-Host $_ }
Log "3) flashing init_boot_b..."
& $Fb flash init_boot_b $Image 2>&1 | Where-Object { $_ -match "OKAY|FAILED|error" } | ForEach-Object { Write-Host $_ }

if (-not $SkipReboot) {
    Log "4) rebooting..."
    & $Fb reboot 2>&1 | Out-Null
    $deadline = (Get-Date).AddSeconds(240)
    $booted = $false
    while ((Get-Date) -lt $deadline) {
        $s = (& $Adb get-state 2>&1) -join ""
        if ($s -match "device") {
            $bc = (& $Adb shell getprop sys.boot_completed 2>&1) -join ""
            if ($bc -match "1") { $booted = $true; break }
        }
        Start-Sleep -Seconds 6
    }
    if ($booted) {
        Log "5) system is up - checking root..."
        $ps = (& $Adb shell "ps -A" 2>&1) -join "`n"
        if ($ps -match "magiskd") { Log "*** magiskd is running - ROOT ACTIVE ***" }
        else { Log "magiskd not found - open the Magisk app once, then reboot." }
        Log ("flash.locked = " + ((& $Adb shell getprop ro.boot.flash.locked 2>&1) -join ""))
        Log ("verifiedbootstate = " + ((& $Adb shell getprop ro.boot.verifiedbootstate 2>&1) -join ""))
    } else {
        Log "system did not come back in 4 min - check the phone screen."
    }
}
