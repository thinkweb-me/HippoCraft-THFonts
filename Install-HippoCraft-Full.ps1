# Install-HippoCraft-Full.ps1
# Installs/upgrades HippoCraft (latest) + sets CRAFT_FONTS_DIR to TH Sarabun New.
# Target: Windows IT PC (no admin — per-user install).
# HippoCraft 0.18.1-th27.1+ bundles TH12: Thai in Fill & Sign, text boxes,
# form fields, watermarks, headers/footers.

$msiUrl     = 'https://upl.dojojin.tech/pub/fil/ux5v3u46'
$msiPath    = "$env:TEMP\hippocraft.msi"
$fontsDir   = "$env:LOCALAPPDATA\Programs\Dojo-mAn\HippoCraft\fonts"
$winFonts   = "$env:SystemRoot\Fonts"

# --- 1. Install / upgrade HippoCraft ---
Write-Host "Downloading HippoCraft..."
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
Invoke-WebRequest -Uri $msiUrl -OutFile $msiPath -UseBasicParsing
Write-Host "Installing..."
Start-Process msiexec -ArgumentList "/i `"$msiPath`" ALLUSERS=0 /quiet /norestart" -Wait
Remove-Item $msiPath -Force
Write-Host "HippoCraft installed."

# --- 2. Set up CRAFT_FONTS_DIR with TH Sarabun New ---
New-Item -ItemType Directory -Force -Path $fontsDir | Out-Null

$sarabunFiles = @(
    'THSarabunNew.ttf',
    'THSarabunNew Bold.ttf',
    'THSarabunNew BoldItalic.ttf',
    'THSarabunNew Italic.ttf'
)

$copied = 0
foreach ($f in $sarabunFiles) {
    $src = Join-Path $winFonts $f
    if (Test-Path $src) {
        Copy-Item $src $fontsDir -Force
        Write-Host "  copied $f"
        $copied++
    }
}

if ($copied -eq 0) {
    Write-Warning "TH Sarabun New not found in $winFonts (Thai language pack not installed)."
    Write-Warning "Copy THSarabunNew*.ttf manually to: $fontsDir"
} else {
    Write-Host "$copied Sarabun font(s) copied."
}

# Remove __MACOSX artifact if present (from zip extraction)
$macosx = Join-Path $fontsDir '__MACOSX'
if (Test-Path $macosx) { Remove-Item $macosx -Recurse -Force; Write-Host "Removed __MACOSX artifact." }

[System.Environment]::SetEnvironmentVariable('CRAFT_FONTS_DIR', $fontsDir, 'User')
$env:CRAFT_FONTS_DIR = $fontsDir

Write-Host ""
Write-Host "CRAFT_FONTS_DIR = $fontsDir"
Write-Host "Done. Restart HippoCraft to apply."
