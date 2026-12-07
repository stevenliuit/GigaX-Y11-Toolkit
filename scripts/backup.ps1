<#
.SYNOPSIS
    GigaX Y11 (Unisoc SC9863A) - full partition backup over BROM download mode.

.DESCRIPTION
    Backs up every firmware partition (super, boot, init_boot, vbmeta, modem/NV, ...)
    to a timestamped folder using spd_dump.

    It uses  spd_dump ... r all  which is the vendor-tool definition of a full
    firmware backup: it EXCLUDES userdata, cache and blackbox (userdata is ~53 GB
    of user data - copy it with adb pull / cloud backup instead).

    The phone must be put into BROM download mode when prompted:
      1. unplug USB, hold POWER ~30 s until the screen stays black
      2. keep VOLUME UP held, plug USB in, keep holding ~20 s

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\backup.ps1
#>
[CmdletBinding()]
param(
    [string]$OutDir,
    [int]$WaitSec = 300
)

$ErrorActionPreference = "Continue"
$Root = Split-Path -Parent $PSScriptRoot
$Tools = Join-Path $Root "tools"
$Spd = Join-Path $Tools "spd_dump.exe"
$Fdl = Join-Path $Root "fdl"
$Fdl1 = Join-Path $Fdl "fdl1.bin"
$Fdl2 = Join-Path $Fdl "fdl2.bin"

if (-not $OutDir) {
    $OutDir = Join-Path $Root ("backup_{0}" -f (Get-Date -Format "yyyyMMdd_HHmmss"))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Log($m) { "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $m | Write-Host }
function DevPresent {
    [bool](Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.InstanceId -match 'VID_1782&PID_4D00' })
}

# spd_dump needs its cwd to contain custom_exec_no_verify_4ee8.bin and to be able
# to create the partition-table scratch; run it from the tools folder.
function Invoke-Spd([string]$argstr, [int]$wait) {
    $bat = Join-Path $env:TEMP "gigax_spd.bat"
    Set-Content -Path $bat -Encoding Default -Value @(
        "cd /d `"$Tools`"",
        "spd_dump.exe --wait $wait --verbose 1 $argstr < nul"
    )
    & cmd.exe /c $bat 2>&1
}

foreach ($f in @($Spd, $Fdl1, $Fdl2)) {
    if (-not (Test-Path $f)) { throw "missing required file: $f" }
}

Log "GigaX Y11 full firmware backup"
Log "Output: $OutDir"
Log ""
Log "=== ACTION REQUIRED ==="
Log "Put the phone in BROM download mode:"
Log "  1. unplug USB, hold POWER ~30 s (screen must stay black)"
Log "  2. hold VOLUME UP, plug USB in, keep holding ~20 s"
Log ""

$args = "exec_addr 0x4ee8 fdl `"$Fdl1`" 0x5000 fdl `"$Fdl2`" 0x9efffe00 exec path `"$OutDir`" r all reset"
Log "cmd: $args"
$out = Invoke-Spd $args $WaitSec
$out | Where-Object { $_ -notmatch '^(send|recv):' -and $_ -notmatch '^CurTime' -and $_.Trim() } |
    ForEach-Object { Write-Host $_ }

$files = Get-ChildItem $OutDir -File -ErrorAction SilentlyContinue
if (-not $files) {
    Write-Host ""
    Write-Host "No files were written. Re-run and make sure the phone is in BROM mode."
    exit 1
}

Log ""
Log "=== BACKUP COMPLETE ==="
$total = 0
foreach ($f in ($files | Sort-Object Name)) {
    "{0,-28} {1,12:N0} bytes" -f $f.Name, $f.Length | Write-Host
    $total += $f.Length
}
Log ("TOTAL: {0:N2} GB in {1} files" -f ($total / 1GB), $files.Count)
Log "Keep this folder safe - it is your only way back to a known-good firmware."
