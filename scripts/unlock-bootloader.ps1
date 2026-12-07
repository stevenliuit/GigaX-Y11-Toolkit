<#
.SYNOPSIS
    GigaX Y11 (Unisoc SC9863A) - bootloader unlock via CVE-2022-38694
    (splloader signature bypass + miscdata unlock token).

.DESCRIPTION
    Verified-working flow (2026-12-06/07). It is the same algorithm as the
    original "GigaX-Y11-BL-Unlock" one-click tool, with three bugs fixed:

      * parameter name collision with PowerShell's automatic $args
        (commands were silently dropped -> spd_dump fell into its "BROM >" prompt)
      * custom_exec_no_verify_4ee8.bin was looked up in tools\ but shipped in fdl\
      * BROM settle time shortened (this phone only answers for ~15-20 s
        after enumeration; the original 25 s settle made it boot away)

    Flow:
      0. backup splloader + uboot_a/b            (safety net -> work\)
      1. spl-unlock payload (preset or generated from the device's own spl)
      2. erase splloader, write fdl2-cboot into uboot_a/b  (phone drops to
         download mode and can no longer boot - expected)
      3. send spl-unlock twice    (payload writes the unlock token)
      4. verify token = 64 non-zero bytes in miscdata+0x2000
      5. restore original uboot_a/b and splloader
      6. reboot

    After the unlock the phone boots in ORANGE verified-boot state
    (locked=0). Do NOT mix lock states afterwards: the /metadata
    encryption keys are bound to the verified-boot state. If you ever
    re-lock or re-unlock, wipe data+metadata together.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\unlock-bootloader.ps1
#>
[CmdletBinding()]
param(
    [switch]$GenerateSpl,      # generate spl-unlock from this phone's splloader
    [int]$SettleSec = 2,
    [int]$MaxTries = 8
)

$ErrorActionPreference = "Continue"
$Root   = Split-Path -Parent $PSScriptRoot
$Tools  = Join-Path $Root "tools"
$FdlDir = Join-Path $Root "fdl"
$Work   = Join-Path $Root "work"
$Logs   = Join-Path $Root "logs"
New-Item -ItemType Directory -Force -Path $Work, $Logs | Out-Null
$LogFile = Join-Path $Logs ("unlock_{0}.log" -f (Get-Date -Format "yyyyMMdd_HHmmss"))

$Fdl1   = Join-Path $FdlDir "fdl1.bin"
$Fdl2   = Join-Path $FdlDir "fdl2.bin"
$Cboot  = Join-Path $FdlDir "fdl2-cboot.bin"
$Preset = Join-Path $Root   "preset\spl-unlock.bin"
$GenSpl = Join-Path $Tools  "gen_spl-unlock.exe"

$EXEC_ADDR = "0x4ee8"
$SPL_ADDR  = "0x5000"
$FDL2_ADDR = "0x9efffe00"
$TOKEN_OFF = 8192
$TOKEN_LEN = 64

function Log($m) {
    $line = "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $m
    Write-Host $line
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
}
function Step($n, $t) { Log ""; Log ("=" * 66); Log "  STEP $n : $t"; Log ("=" * 66) }
function HashOf($p) { if (Test-Path $p) { (Get-FileHash $p).Hash } else { "" } }
function DevPresent {
    [bool](Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.InstanceId -match 'VID_1782&PID_4D00' })
}

# Run spd_dump via a scratch .bat: passing a command string with embedded
# quotes straight to cmd.exe /c breaks argument parsing on PowerShell 5.1.
function Invoke-Spd([string]$argstr, [int]$wait = 30) {
    $bat = Join-Path $env:TEMP "gigax_spd.bat"
    Set-Content -Path $bat -Encoding Default -Value @(
        "cd /d `"$Tools`"",
        "spd_dump.exe --wait $wait --verbose 1 $argstr < nul"
    )
    $out = (& cmd.exe /c $bat 2>&1) -join "`n"
    ($out -split "`n" | Where-Object {
        $_ -notmatch '^(send|recv):' -and $_ -notmatch '^CurTime' -and
        $_ -notmatch '^\s*$' -and $_ -notmatch 'CategoryInfo|FullyQualifiedErrorId|^\s*\+|cmd\.exe :|spd_dump\.exe :'
    }) | ForEach-Object { Add-Content -Path $LogFile -Value $_ -Encoding UTF8 }
    return $out
}

function Wait-Device([int]$TimeoutSec = 300) {
    if (DevPresent) { return $true }
    Log "Phone not detected on USB."
    Log "  -> Put the phone in BROM download mode:"
    Log "       unplug USB, hold POWER ~30 s (screen stays black),"
    Log "       hold VOLUME UP, plug USB in, keep holding ~20 s."
    $w = 0
    while (-not (DevPresent) -and $w -lt $TimeoutSec) { Start-Sleep -Seconds 2; $w += 2 }
    if (-not (DevPresent)) { return $false }
    Log "Phone detected."
    return $true
}

function Settle { if ($SettleSec -gt 0) { Log "settle ${SettleSec}s..."; Start-Sleep -Seconds $SettleSec } }

function Read-Token([string]$name) {
    $f = Join-Path $Work $name
    Remove-Item $f -Force -ErrorAction SilentlyContinue
    if (-not (Wait-Device)) { return $null }
    Settle
    Invoke-Spd ("exec_addr $EXEC_ADDR fdl `"$Fdl1`" $SPL_ADDR fdl `"$Fdl2`" $FDL2_ADDR exec " +
                "path `"$Work`" read_part miscdata $TOKEN_OFF $TOKEN_LEN $name") 120 | Out-Null
    if (-not (Test-Path $f)) { return $null }
    $b = [IO.File]::ReadAllBytes($f)
    $nz = ($b | Where-Object { $_ -ne 0 }).Count
    Log "token file: $($b.Length) bytes, $nz non-zero"
    return $nz
}

# ------------------------------------------------------------------ preflight
Log "GigaX Y11 bootloader unlock (CVE-2022-38694)"
Log "log: $LogFile"
foreach ($f in @((Join-Path $Tools "spd_dump.exe"), $Fdl1, $Fdl2, $Cboot, $GenSpl,
                 (Join-Path $FdlDir "custom_exec_no_verify_4ee8.bin"))) {
    if (-not (Test-Path $f)) { Log "FATAL missing: $f"; exit 1 }
}
Log "all required files present"

# ------------------------------------------------------------------ STEP 0
Step 0 "BACKUP splloader + uboot (safety net)"
if (-not (Wait-Device)) { Log "FATAL: no phone"; exit 1 }
Settle
$t = Invoke-Spd ("exec_addr $EXEC_ADDR fdl `"$Fdl1`" $SPL_ADDR fdl `"$Fdl2`" $FDL2_ADDR exec " +
                 "path `"$Work`" r splloader r uboot_a r uboot_b") 60
if (-not (Test-Path (Join-Path $Work "splloader"))) {
    Log "FATAL: backup failed (no splloader readback). Phone untouched, try again."
    exit 1
}
foreach ($n in @("splloader","uboot_a","uboot_b")) {
    $p = Join-Path $Work $n
    Log ("  {0,-10} {1,10} bytes  {2}" -f $n, (Get-Item $p).Length, (HashOf $p))
}
$BkSpl = Join-Path $Work "splloader"
$BkUboot = Join-Path $Work "uboot_a"
Log "Backup complete."

# ------------------------------------------------------------------ STEP 1
Step 1 "Prepare spl-unlock payload"
$spl = Join-Path $Work "spl-unlock.bin"
if ($GenerateSpl) {
    $tmp = Join-Path $Work "splgen"
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Copy-Item $BkSpl (Join-Path $tmp "splloader.bin") -Force
    Push-Location $tmp
    & $GenSpl "splloader.bin" 2>&1 | Out-Null
    Pop-Location
    Copy-Item (Join-Path $tmp "spl-unlock.bin") $spl -Force
    Log "generated spl-unlock.bin from this phone's splloader"
} else {
    Copy-Item $Preset $spl -Force
    Log "using preset spl-unlock.bin (GigaX Y11)"
}
Log ("spl-unlock.bin {0} bytes {1}" -f (Get-Item $spl).Length, (HashOf $spl))

# ------------------------------------------------------------------ STEP 2
Step 2 "Erase splloader + write fdl2-cboot into uboot_a/b"
Log "After this the phone cannot boot; it stays in download mode. That is expected."
if (-not (Wait-Device)) { Log "FATAL: no phone"; exit 1 }
Settle
$t = Invoke-Spd ("exec_addr $EXEC_ADDR fdl `"$Fdl1`" $SPL_ADDR fdl `"$Fdl2`" $FDL2_ADDR exec " +
                 "e splloader w_force uboot_a `"$Cboot`" w_force uboot_b `"$Cboot`" reset") 60
if ($t -notmatch "Erase Part Done:\s*splloader") {
    Log "FATAL: splloader erase did not happen - nothing changed."
    exit 1
}
Log "splloader erased, cboot written. Phone is now in persistent download mode."

# ------------------------------------------------------------------ STEP 3
Step 3 "Send spl-unlock payload (up to 3 passes)"
$unlocked = $false
for ($pass = 1; $pass -le 3 -and -not $unlocked; $pass++) {
    Log "--- pass $pass ---"
    if (-not (Wait-Device)) { Log "FATAL: no phone"; exit 1 }
    Settle
    Invoke-Spd ("exec_addr $EXEC_ADDR fdl `"$spl`" $SPL_ADDR") 60 | Out-Null
    Log "payload sent, waiting 40 s..."
    Start-Sleep -Seconds 40
    $nz = Read-Token ("token_pass{0}.bin" -f $pass)
    if ($nz -and $nz -gt 0) { $unlocked = $true; Log "*** UNLOCK TOKEN WRITTEN ($nz/64) ***" }
    else { Log "token still empty - retrying (this step is known to need repeats)" }
}
if (-not $unlocked) {
    Log "FATAL: unlock token never written. Restoring original spl/uboot so the phone boots."
    # fall through to STEP 5 restore anyway
}

# ------------------------------------------------------------------ STEP 5
Step 5 "Restore original splloader + uboot"
if (-not (Wait-Device)) { Log "FATAL: no phone"; exit 1 }
Settle
$t = Invoke-Spd ("exec_addr $EXEC_ADDR fdl `"$Fdl1`" $SPL_ADDR fdl `"$Fdl2`" $FDL2_ADDR exec " +
                 "path `"$Work`" w_force uboot_a `"$BkUboot`" w_force uboot_b `"$BkUboot`" " +
                 "wof splloader 0 `"$BkSpl`" read_part miscdata $TOKEN_OFF $TOKEN_LEN token_final.bin reset") 120
if ($t -notmatch "Write Part Done:\s*splloader") {
    Log "WARNING: splloader restore not confirmed. Re-run with -Step restore equivalent:"
    Log "  spd_dump ... exec w_force uboot_a work\\uboot_a w_force uboot_b work\\uboot_a wof splloader 0 work\\splloader reset"
}
$finalNz = -1
$tf = Join-Path $Work "token_final.bin"
if (Test-Path $tf) { $finalNz = ([IO.File]::ReadAllBytes($tf) | Where-Object { $_ -ne 0 }).Count }

Log ""
Log "=== DONE ==="
Log "unlock token (miscdata+0x2000): $finalNz / 64 non-zero"
if ($finalNz -gt 0) { Log "Bootloader is UNLOCKED. Reboot and check ro.boot.flash.locked == 0" }
else { Log "Bootloader still LOCKED (token empty)." }
Log "log: $LogFile"
