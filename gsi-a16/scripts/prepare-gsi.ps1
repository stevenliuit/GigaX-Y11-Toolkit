param(
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$GsiRoot  = Split-Path $PSScriptRoot -Parent
$RepoRoot = Split-Path $GsiRoot -Parent
$AvbTool  = Join-Path $GsiRoot 'tools\avbtool.py'
$GsiXz    = Join-Path $GsiRoot 'system-td-arm64-vanilla.img.xz'
$GsiImg   = Join-Path $GsiRoot 'system-td-arm64-vanilla.img'
$KeyDir   = Join-Path $GsiRoot 'keys'
$KeyPem   = Join-Path $KeyDir 'rsa4096_vbmeta.pem'
$OutVbmeta= Join-Path $GsiRoot 'vbmeta_system_td_a16_r0.img'
$ProductGz= Join-Path $GsiRoot 'prebuilt\product_empty.img.gz'
$ProductImg=Join-Path $GsiRoot 'product_empty.img'

$GsiUrl = 'https://github.com/TrebleDroid/treble_experimentations/releases/download/ci-20250617/system-td-arm64-vanilla.img.xz'
$KeyUrl = 'https://raw.githubusercontent.com/TomKing062/vendor_sprd_proprietories-source_packimage/main/sign_image/config-unisoc/rsa4096_vbmeta.pem'

$GsiXzSha  = 'd06c66e45c6d1e8d61b45d1261a65cb7ccf2e7946739602011e500a12ae55ad6'
$GsiImgSha = 'a0704a7909328cc077f314f25ed47c5ce02b4a095cc932dd36060e4a90d333a8'
$KeySha    = '6a224754880a57ab9cbd308267cd157d94cf05a1c8cb851aec4090e045d24121'
$ProductSha= '21b2e6b27409fb57c871236d696349b5d22a2ff2455c6c281c5b89cfb66899bd'
$VbmetaSha = '29507f40aaa3f9133e6eda75fbe38c40ad2fb93b22b4eb72881c28127c8e3ce2'

function Download-File([string]$Url, [string]$Path) {
    if ((Test-Path $Path) -and -not $Force) { return }
    Write-Host "Downloading $Url" -ForegroundColor Cyan
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -L --retry 3 --retry-delay 5 -o $Path $Url
        if ($LASTEXITCODE -ne 0) { throw "curl failed with exit code $LASTEXITCODE" }
    } else {
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Path
    }
}

function Assert-Hash([string]$Path, [string]$Expected, [string]$Label) {
    if (-not (Test-Path $Path)) { throw "Missing $Label : $Path" }
    $actual = (Get-FileHash $Path -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $Expected) {
        throw "Hash mismatch for $Label`n  expected $Expected`n  actual   $actual"
    }
    Write-Host "[OK] $Label" -ForegroundColor Green
}

function Get-Python {
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if (-not $cmd) { throw 'python not found in PATH. Install Python 3 first.' }
    return $cmd.Source
}

function Ensure-OpenSsl {
    if (Get-Command openssl -ErrorAction SilentlyContinue) { return }
    $candidates = @(
        'C:\Program Files\Git\usr\bin\openssl.exe',
        'C:\Program Files\OpenSSL-Win64\bin\openssl.exe'
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) {
            $env:PATH = (Split-Path $c -Parent) + ';' + $env:PATH
            Write-Host "[OK] openssl: $c" -ForegroundColor Green
            return
        }
    }
    throw 'openssl not found. Install Git for Windows or OpenSSL and put openssl in PATH.'
}

$Python = Get-Python

Write-Host "=== GigaX Y11 GSI preparation ===" -ForegroundColor Yellow
Write-Host "GSI dir: $GsiRoot"

New-Item -ItemType Directory -Force -Path $KeyDir | Out-Null

# 1. GSI
Download-File $GsiUrl $GsiXz
Assert-Hash $GsiXz $GsiXzSha 'GSI .xz'

if ((-not (Test-Path $GsiImg)) -or $Force) {
    Write-Host 'Extracting GSI .xz ...' -ForegroundColor Cyan
    & $Python (Join-Path $GsiRoot 'tools\extract_xz.py') $GsiXz $GsiImg
    if ($LASTEXITCODE -ne 0) { throw 'extract_xz.py failed' }
}
Assert-Hash $GsiImg $GsiImgSha 'GSI .img'

# 2. TomKing AVB key
Download-File $KeyUrl $KeyPem
Assert-Hash $KeyPem $KeySha 'rsa4096_vbmeta.pem'

# 3. Build vbmeta_system from the GSI hashtree
Ensure-OpenSsl
Write-Host 'Building vbmeta_system (rollback 0, 1MB padding) ...' -ForegroundColor Cyan
& $Python $AvbTool make_vbmeta_image `
    --include_descriptors_from_image $GsiImg `
    --rollback_index 0 `
    --padding_size 1048576 `
    --algorithm SHA256_RSA4096 `
    --key $KeyPem `
    --output $OutVbmeta
if ($LASTEXITCODE -ne 0) { throw 'avbtool make_vbmeta_image failed' }

$vbHash = (Get-FileHash $OutVbmeta -Algorithm SHA256).Hash.ToLower()
Write-Host "vbmeta_system SHA256: $vbHash"
if ($vbHash -ne $VbmetaSha) {
    Write-Warning "Expected $VbmetaSha for the pinned GSI; got $vbHash. If you changed the GSI, this is expected."
} else {
    Write-Host '[OK] vbmeta_system hash matches the pinned GSI' -ForegroundColor Green
}

& $Python $AvbTool info_image --image $OutVbmeta

# 4. Empty product ext4
if (-not (Test-Path $ProductImg)) {
    Write-Host 'Extracting product_empty.img.gz ...' -ForegroundColor Cyan
    & $Python (Join-Path $GsiRoot 'tools\extract_gz.py') $ProductGz $ProductImg
    if ($LASTEXITCODE -ne 0) { throw 'extract_gz.py failed' }
}
Assert-Hash $ProductImg $ProductSha 'product_empty.img'

Write-Host "`nDone." -ForegroundColor Green
Write-Host "GSI:              $GsiImg"
Write-Host "vbmeta_system:    $OutVbmeta"
Write-Host "product_empty:    $ProductImg"
Write-Host "`nNext: scripts\flash-gsi.ps1 -Mode Test -Execute" -ForegroundColor Yellow
