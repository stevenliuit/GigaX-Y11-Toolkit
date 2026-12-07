param(
    [switch]$Execute,
    [switch]$NoReboot
)

$ErrorActionPreference = 'Stop'

$GsiRoot  = Split-Path $PSScriptRoot -Parent
$RepoRoot = Split-Path $GsiRoot -Parent
$Tools    = Join-Path $RepoRoot 'tools'

$Adb = if (Test-Path (Join-Path $Tools 'adb.exe')) { Join-Path $Tools 'adb.exe' } else { 'adb' }

$ModuleDir = Join-Path $GsiRoot 'module\gigax_tweaks'
$ZipPath   = Join-Path $GsiRoot 'gigax_tweaks.zip'
$RemoteZip = '/data/local/tmp/gigax_tweaks.zip'

if (-not (Test-Path (Join-Path $ModuleDir 'module.prop'))) {
    throw "module.prop not found in $ModuleDir"
}

Write-Host "=== Build gigax_tweaks.zip ===" -ForegroundColor Yellow
if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
# Do NOT use ZipFile.CreateFromDirectory on Windows PowerShell: .NET Framework
# writes entry names with backslashes, which Magisk extracts as literal file
# names instead of directories. Add entries with forward slashes explicitly.
$zip = [System.IO.Compression.ZipFile]::Open($ZipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    Get-ChildItem -Path $ModuleDir -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($ModuleDir.Length).TrimStart('\', '/').Replace('\', '/')
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $_.FullName, $rel,
            [System.IO.Compression.CompressionLevel]::Optimal
        ) | Out-Null
    }
} finally {
    $zip.Dispose()
}
Write-Host "[OK] $ZipPath" -ForegroundColor Green
Get-Item $ZipPath | Select-Object Length

if (-not $Execute) {
    Write-Host "`nDry run only. Re-run with -Execute to push and install." -ForegroundColor Yellow
    Write-Host "It will run:"
    Write-Host "  adb push $ZipPath $RemoteZip"
    Write-Host "  adb shell su -c `"/data/adb/magisk/magisk --install-module $RemoteZip`""
    Write-Host "  adb reboot"
    exit 0
}

$answer = Read-Host 'This installs a Magisk module and reboots. Type YES to continue'
if ($answer -ne 'YES') { Write-Host 'Aborted.'; exit 1 }

Write-Host "Pushing module ..." -ForegroundColor Cyan
& $Adb push $ZipPath $RemoteZip
if ($LASTEXITCODE -ne 0) { throw 'adb push failed' }

Write-Host "Installing module ..." -ForegroundColor Cyan
& $Adb shell "su -c '/data/adb/magisk/magisk --install-module $RemoteZip'"
if ($LASTEXITCODE -ne 0) { throw 'magisk --install-module failed' }

if (-not $NoReboot) {
    Write-Host "Rebooting ..." -ForegroundColor Cyan
    & $Adb reboot
}
Write-Host "Done. After reboot, open Magisk App -> Superuser and allow Shell if needed." -ForegroundColor Green
