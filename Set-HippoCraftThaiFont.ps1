# Set-HippoCraftThaiFont.ps1
# Sets CRAFT_FONTS_DIR so HippoCraft renders Thai in Fill & Sign, text boxes,
# form fields, headers/footers, and watermarks (pdfcraft PR #6632).
# Font: TH Sarabun New (Windows Thai language pack).

$ErrorActionPreference = 'Stop'

$fontDestDir = "$env:LOCALAPPDATA\Programs\Dojo-mAn\HippoCraft\fonts"
$winFonts    = "$env:SystemRoot\Fonts"

$sarabunFiles = @(
    'THSarabunNew.ttf',
    'THSarabunNew Bold.ttf',
    'THSarabunNew Italic.ttf',
    'THSarabunNew Bold Italic.ttf'
)

$regularFont = Join-Path $winFonts 'THSarabunNew.ttf'
if (-not (Test-Path $regularFont)) {
    Write-Error @"
TH Sarabun New not found at: $regularFont

Install the Thai language pack first:
  Settings > Time & language > Language & region > Add a language > Thai
  (check "Language pack" + "Basic typing") then re-run this script.
"@
    exit 1
}

New-Item -ItemType Directory -Force -Path $fontDestDir | Out-Null

$copied = 0
foreach ($f in $sarabunFiles) {
    $src = Join-Path $winFonts $f
    if (Test-Path $src) {
        Copy-Item $src $fontDestDir -Force
        Write-Host "  copied  $f"
        $copied++
    } else {
        Write-Warning "not found (skipped): $f"
    }
}

[System.Environment]::SetEnvironmentVariable('CRAFT_FONTS_DIR', $fontDestDir, 'User')
$env:CRAFT_FONTS_DIR = $fontDestDir

Write-Host ""
Write-Host "CRAFT_FONTS_DIR = $fontDestDir  ($copied font(s))"
Write-Host ""
Write-Host "Restart HippoCraft for the change to take effect."
