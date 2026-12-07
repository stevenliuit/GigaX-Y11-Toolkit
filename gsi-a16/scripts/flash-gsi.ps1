param(
    [ValidateSet('Test', 'Full', 'Restore')]
    [string]$Mode = 'Test',
    [switch]$Execute,

    [string]$GsiImage = '',
    [string]$VbmetaImage = '',
    [string]$TestVbmeta = '',
    [string]$ProductEmpty = '',

    [string]$SuperImage = '',
    [string]$VbmetaSystemA = '',
    [string]$VbmetaSystemB = '',
    [switch]$RestoreInitBoot
)

$ErrorActionPreference = 'Stop'

$GsiRoot  = Split-Path $PSScriptRoot -Parent
$RepoRoot = Split-Path $GsiRoot -Parent
$Tools    = Join-Path $RepoRoot 'tools'

$Adb      = if (Test-Path (Join-Path $Tools 'adb.exe'))      { Join-Path $Tools 'adb.exe' }      else { 'adb' }
$Fastboot = if (Test-Path (Join-Path $Tools 'fastboot.exe')) { Join-Path $Tools 'fastboot.exe' } else { 'fastboot' }

if (-not $GsiImage)     { $GsiImage     = Join-Path $GsiRoot 'system-td-arm64-vanilla.img' }
if (-not $VbmetaImage)  { $VbmetaImage  = Join-Path $GsiRoot 'vbmeta_system_td_a16_r0.img' }
if (-not (Test-Path $VbmetaImage)) { $VbmetaImage = Join-Path $GsiRoot 'prebuilt\vbmeta_system_td_a16_r0.img' }
if (-not $TestVbmeta)   { $TestVbmeta   = Join-Path $GsiRoot 'prebuilt\test_vbmeta_system_tk_padded.img' }
if (-not $ProductEmpty) { $ProductEmpty = Join-Path $GsiRoot 'product_empty.img' }

if (-not $SuperImage) {
    $candidate = Join-Path $RepoRoot '..\backup\dump\super'
    if (Test-Path $candidate) { $SuperImage = $candidate }
}
if (-not $VbmetaSystemA){ $VbmetaSystemA= Join-Path $RepoRoot '..\backup\dump\vbmeta_system_a' }
if (-not $VbmetaSystemB){ $VbmetaSystemB= Join-Path $RepoRoot '..\backup\dump\vbmeta_system_b' }

$GsiSha     = 'a0704a7909328cc077f314f25ed47c5ce02b4a095cc932dd36060e4a90d333a8'
$VbmetaSha  = '29507f40aaa3f9133e6eda75fbe38c40ad2fb93b22b4eb72881c28127c8e3ce2'
$TestSha    = 'f0290ae9af2b4c81a4ae3607e19a052302d156964175d477a66b1880176592ef'
$ProductSha = '21b2e6b27409fb57c871236d696349b5d22a2ff2455c6c281c5b89cfb66899bd'

function Assert-Hash([string]$Path, [string]$Expected, [string]$Label) {
    if (-not (Test-Path $Path)) { throw "Missing $Label : $Path" }
    $actual = (Get-FileHash $Path -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $Expected) {
        throw "Hash mismatch for $Label`n  expected $Expected`n  actual   $actual"
    }
    Write-Host "[OK] $Label" -ForegroundColor Green
}

function Assert-Exists([string]$Path, [string]$Label) {
    if (-not (Test-Path $Path)) { throw "Missing $Label : $Path" }
    Write-Host "[OK] $Label" -ForegroundColor Green
}

function Invoke-Fastboot([string[]]$Arguments) {
    Write-Host "> fastboot $($Arguments -join ' ')" -ForegroundColor Cyan
    & $Fastboot @Arguments
    if ($LASTEXITCODE -ne 0) { throw "fastboot failed: $($Arguments -join ' ')" }
}

function Get-Slot {
    $out = & $Fastboot getvar current-slot 2>&1 | Out-String
    if ($out -match 'current-slot:\s*([ab])') { return $Matches[1] }
    throw "Could not read current-slot.`n$out"
}

function Ensure-Fastbootd {
    & $Adb reboot fastboot
    Start-Sleep -Seconds 8

    $userspace = & $Fastboot getvar is-userspace 2>&1 | Out-String
    if ($userspace -notmatch 'is-userspace:\s*yes') {
        Write-Host "Not in fastbootd. Trying 'fastboot reboot fastboot'..." -ForegroundColor Yellow
        & $Fastboot reboot fastboot
        Start-Sleep -Seconds 8
        $userspace = & $Fastboot getvar is-userspace 2>&1 | Out-String
        if ($userspace -notmatch 'is-userspace:\s*yes') {
            throw "Could not enter fastbootd. Use recovery -> 'Enter fastboot' and retry.`n$userspace"
        }
    }
}

Write-Host "=== GigaX Y11 GSI flasher ===" -ForegroundColor Yellow
Write-Host "Mode: $Mode   Execute: $Execute"

$productImg = $ProductEmpty
if ($Mode -in @('Full') -and -not (Test-Path $productImg)) {
    $gz = Join-Path $GsiRoot 'prebuilt\product_empty.img.gz'
    if (Test-Path $gz) {
        $py = (Get-Command python -ErrorAction SilentlyContinue).Source
        if (-not $py) { throw "product_empty.img missing and python not found; run prepare-gsi.ps1 first." }
        & $py (Join-Path $GsiRoot 'tools\extract_gz.py') $gz $productImg
    }
}

switch ($Mode) {
    'Test' {
        Assert-Hash $TestVbmeta $TestSha 'test vbmeta_system'
        $plan = @(
            'adb reboot fastboot',
            'fastboot getvar current-slot',
            'fastboot flash vbmeta_system_<slot> test_vbmeta_system_tk_padded.img',
            'fastboot reboot'
        )
    }
    'Full' {
        Assert-Hash $GsiImage $GsiSha 'GSI image'
        Assert-Hash $VbmetaImage $VbmetaSha 'vbmeta_system (GSI)'
        Assert-Hash $productImg $ProductSha 'product_empty.img'
        $plan = @(
            'adb reboot fastboot',
            'fastboot getvar current-slot',
            'fastboot delete-logical-partition product_<slot>',
            'fastboot delete-logical-partition system_ext_<slot>',
            'fastboot flash system system-td-arm64-vanilla.img',
            'fastboot flash vbmeta_system_<slot> vbmeta_system_td_a16_r0.img',
            'fastboot flash vbmeta_system_<other> vbmeta_system_td_a16_r0.img',
            'fastboot create-logical-partition product_<slot> 16777216',
            'fastboot flash product_<slot> product_empty.img',
            'fastboot create-logical-partition system_ext_<slot> 16777216',
            'fastboot flash system_ext_<slot> product_empty.img',
            'fastboot erase metadata',
            'fastboot erase userdata',
            'fastboot reboot'
        )
    }
    'Restore' {
        Assert-Exists $VbmetaSystemA 'factory vbmeta_system_a'
        Assert-Exists $VbmetaSystemB 'factory vbmeta_system_b'
        if ($SuperImage) { Assert-Exists $SuperImage 'factory super' }
        $plan = @(
            'adb reboot fastboot',
            'fastboot flash super <super image>   (if provided)',
            'fastboot flash vbmeta_system_a <factory vbmeta_system_a>',
            'fastboot flash vbmeta_system_b <factory vbmeta_system_b>',
            'fastboot erase metadata',
            'fastboot erase userdata',
            'fastboot reboot'
        )
    }
}

Write-Host "`n--- Plan ---" -ForegroundColor Yellow
$plan | ForEach-Object { Write-Host "  $_" }
Write-Host "`n!!! Do NOT flash vbmeta_a / vbmeta_b. Keep the factory top-level vbmeta. !!!" -ForegroundColor Red

if (-not $Execute) {
    Write-Host "`nDry run only. Re-run with -Execute to actually flash." -ForegroundColor Yellow
    exit 0
}

if ($Mode -in @('Full', 'Restore')) {
    Write-Host "`nWARNING: this will erase /data (metadata + userdata)." -ForegroundColor Red
    $answer = Read-Host 'Type YES to continue'
    if ($answer -ne 'YES') { Write-Host 'Aborted.'; exit 1 }
}

Ensure-Fastbootd
$slot = Get-Slot
$other = if ($slot -eq 'a') { 'b' } else { 'a' }
Write-Host "Active slot: $slot (other: $other)" -ForegroundColor Green

switch ($Mode) {
    'Test' {
        Invoke-Fastboot @('flash', "vbmeta_system_$slot", $TestVbmeta)
        Invoke-Fastboot @('reboot')
    }
    'Full' {
        Invoke-Fastboot @('delete-logical-partition', "product_$slot")
        Invoke-Fastboot @('delete-logical-partition', "system_ext_$slot")
        Invoke-Fastboot @('flash', 'system', $GsiImage)
        Invoke-Fastboot @('flash', "vbmeta_system_$slot", $VbmetaImage)
        Invoke-Fastboot @('flash', "vbmeta_system_$other", $VbmetaImage)
        Invoke-Fastboot @('create-logical-partition', "product_$slot", '16777216')
        Invoke-Fastboot @('flash', "product_$slot", $productImg)
        Invoke-Fastboot @('create-logical-partition', "system_ext_$slot", '16777216')
        Invoke-Fastboot @('flash', "system_ext_$slot", $productImg)
        Invoke-Fastboot @('erase', 'metadata')
        Invoke-Fastboot @('erase', 'userdata')
        Invoke-Fastboot @('reboot')
    }
    'Restore' {
        if ($SuperImage) { Invoke-Fastboot @('flash', 'super', $SuperImage) }
        Invoke-Fastboot @('flash', 'vbmeta_system_a', $VbmetaSystemA)
        Invoke-Fastboot @('flash', 'vbmeta_system_b', $VbmetaSystemB)
        if ($RestoreInitBoot) {
            $initA = Join-Path $RepoRoot '..\backup\dump\init_boot_a'
            $initB = Join-Path $RepoRoot '..\backup\dump\init_boot_b'
            Assert-Exists $initA 'factory init_boot_a'
            Assert-Exists $initB 'factory init_boot_b'
            Invoke-Fastboot @('flash', 'init_boot_a', $initA)
            Invoke-Fastboot @('flash', 'init_boot_b', $initB)
        }
        Invoke-Fastboot @('erase', 'metadata')
        Invoke-Fastboot @('erase', 'userdata')
        Invoke-Fastboot @('reboot')
    }
}

Write-Host "`nDone. First boot may take 2-5 minutes." -ForegroundColor Green
