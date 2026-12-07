param(
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$GsiRoot = Split-Path $PSScriptRoot -Parent
$KeyDir  = Join-Path $GsiRoot 'keys'
$KeyPem  = Join-Path $KeyDir 'rsa4096_vbmeta.pem'
$Url     = 'https://raw.githubusercontent.com/TomKing062/vendor_sprd_proprietories-source_packimage/main/sign_image/config-unisoc/rsa4096_vbmeta.pem'
$Sha     = '6a224754880a57ab9cbd308267cd157d94cf05a1c8cb851aec4090e045d24121'

New-Item -ItemType Directory -Force -Path $KeyDir | Out-Null

if ((Test-Path $KeyPem) -and -not $Force) {
    $actual = (Get-FileHash $KeyPem -Algorithm SHA256).Hash.ToLower()
    if ($actual -eq $Sha) {
        Write-Host "[OK] $KeyPem" -ForegroundColor Green
        exit 0
    }
    Write-Warning 'Existing key hash mismatch; re-downloading.'
}

Write-Host "Downloading $Url" -ForegroundColor Cyan
$curl = Get-Command curl.exe -ErrorAction SilentlyContinue
if ($curl) {
    & $curl.Source -L --retry 3 --retry-delay 5 -o $KeyPem $Url
    if ($LASTEXITCODE -ne 0) { throw "curl failed: $LASTEXITCODE" }
} else {
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $KeyPem
}

$actual = (Get-FileHash $KeyPem -Algorithm SHA256).Hash.ToLower()
if ($actual -ne $Sha) {
    throw "Key hash mismatch`n  expected $Sha`n  actual   $actual"
}
Write-Host "[OK] $KeyPem" -ForegroundColor Green
