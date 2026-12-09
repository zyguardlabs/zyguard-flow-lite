<#
.SYNOPSIS
    Automated setup script to download official Windows scrcpy + adb binaries into .\scrcpy\
#>
$ErrorActionPreference = "Stop"

$targetDir = Join-Path $PSScriptRoot "scrcpy"
$adbExe = Join-Path $targetDir "adb.exe"
$scrcpyExe = Join-Path $targetDir "scrcpy.exe"

if ((Test-Path $adbExe) -and (Test-Path $scrcpyExe)) {
    Write-Host "[OK] scrcpy and adb already exist at: $targetDir" -ForegroundColor Green
    exit 0
}

Write-Host "Fetching latest official scrcpy Windows release from GitHub (Genymobile/scrcpy)..." -ForegroundColor Cyan
$release = Invoke-RestMethod -Uri "https://api.github.com/repos/Genymobile/scrcpy/releases/latest" -Headers @{ "User-Agent" = "Zyguard-v1-Setup" }
$asset = $release.assets | Where-Object { $_.name -match '^scrcpy-win64-v.*\.zip$' } | Select-Object -First 1

if (-not $asset) {
    throw "Could not find official scrcpy-win64-v*.zip asset in latest release."
}

$zipPath = Join-Path $PSScriptRoot $asset.name
$tempExtract = Join-Path $PSScriptRoot "_scrcpy_tmp"

Write-Host "Downloading $($asset.name)..." -ForegroundColor Cyan
$ProgressPreference = "SilentlyContinue"
Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zipPath

if (Test-Path $tempExtract) { Remove-Item -Path $tempExtract -Recurse -Force }
Expand-Archive -Path $zipPath -DestinationPath $tempExtract -Force

$innerDir = Get-ChildItem -Path $tempExtract -Directory | Select-Object -First 1
if (-not $innerDir) { throw "Extracted archive layout unexpected." }

if (-not (Test-Path $targetDir)) { New-Item -ItemType Directory -Path $targetDir | Out-Null }
Copy-Item -Path (Join-Path $innerDir.FullName "*") -Destination $targetDir -Recurse -Force

Remove-Item -Path $tempExtract -Recurse -Force
Remove-Item -Path $zipPath -Force

if ((Test-Path $adbExe) -and (Test-Path $scrcpyExe)) {
    Write-Host "[DONE] Installed scrcpy & adb into: $targetDir" -ForegroundColor Green
} else {
    throw "Setup completed but adb.exe or scrcpy.exe missing."
}
