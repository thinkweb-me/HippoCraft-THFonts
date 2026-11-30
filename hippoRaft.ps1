<#
.SYNOPSIS
    Removes Adobe Acrobat / Acrobat Reader and does a full install of HippoCraft (.msi).

.DESCRIPTION
    1. Downloads the HippoCraft .msi for this PC (x64 / x86 / ARM64) and checks it.
       If the download fails it falls back to the Microsoft Store build (via winget).
       If neither is possible it stops BEFORE touching Acrobat.
    2. Uninstalls every Adobe Acrobat / Acrobat Reader / Adobe Refresh Manager product,
       then removes leftovers (update task, update service, program folders).
       Other Adobe apps (Photoshop, Creative Cloud, ...) are not touched.
    3. Installs HippoCraft silently for all users (includes "Edit with HippoCraft"
       in the right-click menu).
    Log files: C:\ProgramData\HippoCraft-Setup\

.PARAMETER MsiPath
    Use a local .msi instead of downloading.
.PARAMETER Source
    Msi (default, full install) or Store (Microsoft Store build, no right-click menu).
.PARAMETER KeepAcrobat
    Install HippoCraft but leave Acrobat alone.
.PARAMETER PerUser
    Install for the current user only ("Only for me").
.PARAMETER ExpectedSha256
    Abort if the .msi hash doesn't match (hash list: SHA256SUMS on the download page).

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-HippoCraft.ps1
.EXAMPLE
    .\Install-HippoCraft.ps1 -MsiPath D:\hippocraft-0.18.1-th27.1.b4713-windows-x64.msi
#>
[CmdletBinding()]
param(
    [ValidateSet('Msi', 'Store')][string]$Source = 'Msi',
    [string]$MsiPath,
    [switch]$KeepAcrobat,
    [switch]$PerUser,
    [string]$ExpectedSha256,
    [switch]$NoPause,
    [switch]$Relaunched
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

# ------------------------------------------------------------------ settings
$Version = '0.18.1-th27.1.b4713'
# Google Drive file IDs behind https://dojojin.tech/hippocraft/downloads/
# (update these when a new HippoCraft build is released)
$DriveIds = @{
    'x64'   = '1GB5L6EIpLyKH3b2y8Ihb29t21xgqyUr_'   # upl.dojojin.tech/pub/fil/ux5v3u46
    'x86'   = '15-ImYqq7vmaehvWoudBWAcz_ApVuuJZm'   # upl.dojojin.tech/pub/fil/1xfrmles
    'arm64' = '16ybhWTNct_2R9K8NPYoq_3AKRfuNXce2'   # upl.dojojin.tech/pub/fil/oowxgic2
}
$StoreId        = '9PLQ0VDJ6NW4'
$WorkDir        = Join-Path $env:ProgramData 'HippoCraft-Setup'
$AcrobatPattern = '^(Adobe Acrobat|Adobe Reader|Acrobat Reader|Adobe Refresh Manager)'
$AcrobatProcs   = @('Acrobat', 'AcroRd32', 'AcroCEF', 'RdrCEF', 'AcroBroker', 'AcroTray',
                    'AdobeCollabSync', 'AdobeARM', 'AdobeARMHelper', 'armsvc',
                    'AcrobatNotificationClient', 'AcroServicesUpdater', 'LogTransport2')
$UninstallRoots = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
)

# ------------------------------------------------------------------ elevation
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Make -MsiPath absolute (the elevated window starts in System32)
if ($MsiPath) {
    if (-not (Test-Path -LiteralPath $MsiPath)) {
        Write-Host "File not found: $MsiPath" -ForegroundColor Red
        exit 1
    }
    $MsiPath = (Resolve-Path -LiteralPath $MsiPath).Path
    $PSBoundParameters['MsiPath'] = $MsiPath
}

if (-not (Test-Admin)) {
    Write-Host 'Requesting administrator rights...' -ForegroundColor Yellow
    $fwd = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Relaunched')
    foreach ($k in $PSBoundParameters.Keys) {
        $v = $PSBoundParameters[$k]
        if ($v -is [System.Management.Automation.SwitchParameter]) {
            if ($v.IsPresent) { $fwd += "-$k" }
        } else {
            $fwd += "-$k"; $fwd += "`"$v`""
        }
    }
    try {
        $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $fwd -Wait -PassThru
        exit $p.ExitCode
    } catch {
        Write-Host 'Administrator rights are required. Nothing was changed.' -ForegroundColor Red
        exit 1
    }
}

# ------------------------------------------------------------------ helpers
New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
$Stamp   = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogFile = Join-Path $WorkDir "setup-$Stamp.log"
Start-Transcript -Path $LogFile -Force | Out-Null

$script:RebootNeeded = $false
$script:ExitCode     = 0

function Write-Step([string]$m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Write-Ok([string]$m)   { Write-Host "    [OK] $m" -ForegroundColor Green }
function Write-Warn([string]$m) { Write-Host "    [!]  $m" -ForegroundColor Yellow }
function Write-Info([string]$m) { Write-Host "    $m" }

function Get-NativeArch {
    # Registry value shows the real CPU even when PowerShell runs under emulation
    $a = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment').PROCESSOR_ARCHITECTURE
    switch ($a) {
        'ARM64' { 'arm64' }
        'x86'   { 'x86' }
        default { 'x64' }
    }
}

function Get-InstalledApp([string]$Pattern) {
    foreach ($r in $UninstallRoots) {
        if (-not (Test-Path $r)) { continue }
        Get-ChildItem $r -ErrorAction SilentlyContinue | ForEach-Object {
            $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            if ($p -and $p.DisplayName -and ($p.DisplayName -match $Pattern)) { $p }
        }
    }
}

function Invoke-Exe([string]$File, [string]$Arguments) {
    # Retries while another installer is busy (MSI error 1618)
    for ($i = 1; $i -le 5; $i++) {
        $p = Start-Process -FilePath $File -ArgumentList $Arguments -Wait -PassThru -WindowStyle Hidden
        if ($p.ExitCode -ne 1618) { return $p.ExitCode }
        Write-Warn "Another installation is running - waiting 20 s (try $i of 5)"
        Start-Sleep -Seconds 20
    }
    return 1618
}

function Test-MsiFile([string]$Path) {
    # Real .msi files start with the OLE header D0 CF 11 E0 A1 B1 1A E1
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $false }
    $fs = [IO.File]::OpenRead($Path)
    try { $b = New-Object byte[] 8; [void]$fs.Read($b, 0, 8) } finally { $fs.Close() }
    return (($b -join ',') -eq '208,207,17,224,161,177,26,225')
}

function Get-WingetPath {
    $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $alias = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path $alias) { return $alias }
    return $null
}

# ------------------------------------------------------------------ download
function Get-HippoCraftMsi([string]$Arch) {
    $dest = Join-Path $WorkDir "hippocraft-$Version-windows-$Arch.msi"
    if (Test-MsiFile $dest) { Write-Info "Using cached $dest"; return $dest }

    $url = "https://drive.usercontent.google.com/download?id=$($DriveIds[$Arch])&export=download&confirm=t"
    Write-Info "Downloading HippoCraft $Version ($Arch) ..."
    [Net.ServicePointManager]::SecurityProtocol =
        [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    try {
        $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
        if (Test-Path $curl) {
            & $curl -fsSL --retry 3 -o "$dest" "$url"
        } else {
            Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
        }
    } catch {
        Write-Warn "Download error: $($_.Exception.Message)"
    }
    if (Test-MsiFile $dest) { return $dest }
    # Google Drive sometimes returns an HTML page (quota / virus-scan notice) instead of the file
    Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
    return $null
}

# ------------------------------------------------------------------ Acrobat removal
function Remove-Acrobat {
    $apps = @(Get-InstalledApp $AcrobatPattern | Sort-Object PSChildName -Unique)
    $appx = @()
    try { $appx = @(Get-AppxPackage -AllUsers | Where-Object { $_.Name -match 'Acrobat' }) } catch { }

    if ($apps.Count -eq 0 -and $appx.Count -eq 0) {
        Write-Ok 'No Adobe Acrobat / Reader found'
    } else {
        Write-Info 'Closing Acrobat processes ...'
        Get-Process -Name $AcrobatProcs -ErrorAction SilentlyContinue |
            Stop-Process -Force -ErrorAction SilentlyContinue
        Stop-Service -Name 'AdobeARMservice' -Force -ErrorAction SilentlyContinue

        # Acrobat / Reader first, Refresh Manager last
        $apps = $apps | Sort-Object { if ($_.DisplayName -match 'Refresh Manager') { 1 } else { 0 } }

        foreach ($a in $apps) {
            Write-Info "Removing: $($a.DisplayName) $($a.DisplayVersion)"
            $guid  = $a.PSChildName
            $isMsi = ($guid -match '^\{[0-9A-Fa-f-]{36}\}$') -and
                     (($a.WindowsInstaller -eq 1) -or ($a.UninstallString -match 'msiexec'))
            if ($isMsi) {
                $code = Invoke-Exe 'msiexec.exe' "/x $guid /qn /norestart REBOOT=ReallySuppress"
            } elseif ($a.QuietUninstallString) {
                $code = Invoke-Exe 'cmd.exe' "/c `"$($a.QuietUninstallString)`""
            } elseif ($a.UninstallString) {
                $code = Invoke-Exe 'cmd.exe' "/c `"$($a.UninstallString)`""
            } else {
                Write-Warn 'No uninstall command found - skipped'
                continue
            }
            switch ($code) {
                0       { Write-Ok 'Removed' }
                3010    { Write-Ok 'Removed (restart needed)'; $script:RebootNeeded = $true }
                1605    { Write-Ok 'Already removed' }
                default { Write-Warn "Uninstaller returned exit code $code" }
            }
        }

        foreach ($pkg in $appx) {
            Write-Info "Removing Store app: $($pkg.Name)"
            try { Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers; Write-Ok 'Removed' }
            catch { Write-Warn "Could not remove $($pkg.Name): $($_.Exception.Message)" }
        }
    }

    # Leftovers - only once no Acrobat product is registered any more
    Get-ScheduledTask -ErrorAction SilentlyContinue |
        Where-Object { $_.TaskName -like 'Adobe Acrobat Update Task*' } |
        Unregister-ScheduledTask -Confirm:$false -ErrorAction SilentlyContinue

    if (@(Get-InstalledApp $AcrobatPattern).Count -eq 0) {
        if (Get-Service -Name 'AdobeARMservice' -ErrorAction SilentlyContinue) {
            Stop-Service -Name 'AdobeARMservice' -Force -ErrorAction SilentlyContinue
            & sc.exe delete AdobeARMservice | Out-Null
            Write-Ok 'Removed Acrobat update service'
        }
        $pf = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }
        $dirs = @()
        foreach ($base in $pf) {
            $adobe = Join-Path $base 'Adobe'
            if (Test-Path $adobe) {
                $dirs += Get-ChildItem $adobe -Directory -ErrorAction SilentlyContinue |
                         Where-Object { $_.Name -match '^(Acrobat|Reader \d)' } |
                         ForEach-Object { $_.FullName }
            }
            $dirs += Join-Path $base 'Common Files\Adobe\ARM'
        }
        $dirs += Join-Path $env:ProgramData 'Adobe\ARM'
        foreach ($d in $dirs) {
            if (Test-Path -LiteralPath $d) {
                Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue
                if (-not (Test-Path -LiteralPath $d)) { Write-Ok "Deleted leftover folder $d" }
                else { Write-Warn "Could not fully delete $d (files in use - try after restart)" }
            }
        }
    }
}

# ------------------------------------------------------------------ HippoCraft install
function Install-HippoMsi([string]$Msi) {
    Unblock-File -LiteralPath $Msi -ErrorAction SilentlyContinue   # installers are not code-signed
    $msiLog = Join-Path $WorkDir "hippocraft-msi-$Stamp.log"
    if ($PerUser) { $scope = 'ALLUSERS=2 MSIINSTALLPERUSER=1' } else { $scope = 'ALLUSERS=1' }

    $code = Invoke-Exe 'msiexec.exe' "/i `"$Msi`" /qn /norestart $scope /l*v `"$msiLog`""
    if (($code -ne 0) -and ($code -ne 3010) -and -not $PerUser) {
        Write-Warn "All-users install failed (exit $code) - retrying as current user only"
        $code = Invoke-Exe 'msiexec.exe' "/i `"$Msi`" /qn /norestart ALLUSERS=2 MSIINSTALLPERUSER=1 /l*v `"$msiLog`""
    }
    switch ($code) {
        0       { Write-Ok 'HippoCraft installed' }
        3010    { Write-Ok 'HippoCraft installed (restart needed)'; $script:RebootNeeded = $true }
        default { throw "HippoCraft .msi failed with exit code $code - see $msiLog" }
    }
}

function Install-HippoStore {
    $wg = Get-WingetPath
    if (-not $wg) { throw 'winget is not available, so the Microsoft Store build cannot be installed.' }
    Write-Info 'Installing HippoCraft from the Microsoft Store ...'
    & $wg install --id $StoreId --source msstore --silent --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) { throw "winget failed with exit code $LASTEXITCODE" }
    Write-Ok 'HippoCraft (Store) installed - note: no "Edit with HippoCraft" right-click menu'
}

# ------------------------------------------------------------------ main
try {
    Write-Step "HippoCraft $Version - full install"
    $arch = Get-NativeArch
    Write-Info "Windows architecture: $arch"

    # 1. Get the installer first, so nothing is removed if it can't be had
    $msi = $null
    if ($Source -eq 'Msi') {
        Write-Step 'Getting the HippoCraft installer'
        if ($MsiPath) {
            if (-not (Test-MsiFile $MsiPath)) { throw "Not a valid .msi file: $MsiPath" }
            $msi = (Resolve-Path -LiteralPath $MsiPath).Path
        } else {
            $msi = Get-HippoCraftMsi $arch
        }
        if ($msi) {
            $hash = (Get-FileHash -LiteralPath $msi -Algorithm SHA256).Hash
            Write-Ok "Installer ready: $msi"
            Write-Info "SHA256: $hash"
            if ($ExpectedSha256 -and ($hash -ne $ExpectedSha256.Trim().ToUpper())) {
                throw "SHA256 mismatch - expected $ExpectedSha256. Aborted, nothing changed."
            }
        } elseif (Get-WingetPath) {
            Write-Warn 'Download failed (Google Drive may be limiting downloads). Using the Microsoft Store build instead.'
            $Source = 'Store'
        } else {
            throw ('Could not download the .msi and winget is not available. Nothing was changed. ' +
                   'Download it manually from https://dojojin.tech/hippocraft/downloads/ and run: ' +
                   '.\Install-HippoCraft.ps1 -MsiPath <file.msi>')
        }
    }

    # 2. Remove Adobe Acrobat / Reader
    if ($KeepAcrobat) {
        Write-Step 'Skipping Adobe Acrobat removal (-KeepAcrobat)'
    } else {
        Write-Step 'Removing Adobe Acrobat / Acrobat Reader'
        Remove-Acrobat
    }

    # 3. Install HippoCraft
    Write-Step 'Installing HippoCraft'
    if ($Source -eq 'Msi') { Install-HippoMsi $msi } else { Install-HippoStore }
}
catch {
    Write-Host "`n    ERROR: $($_.Exception.Message)" -ForegroundColor Red
    $script:ExitCode = 1
}
finally {
    Write-Step 'Summary'
    $left = @(Get-InstalledApp $AcrobatPattern)
    if ($KeepAcrobat) {
        Write-Info 'Adobe Acrobat: left in place'
    } elseif ($left.Count -eq 0) {
        Write-Ok 'Adobe Acrobat / Reader: not installed'
    } else {
        Write-Warn ('Still installed: ' + (($left | ForEach-Object { $_.DisplayName }) -join ', '))
        Write-Info "If it won't uninstall, use Adobe's Acrobat Cleaner Tool."
    }

    $hc = Get-InstalledApp 'HippoCraft' | Select-Object -First 1
    $hcStore = $null
    try { $hcStore = Get-AppxPackage -Name '*HippoCraft*' -ErrorAction SilentlyContinue | Select-Object -First 1 } catch { }
    if ($hc) {
        Write-Ok "HippoCraft $($hc.DisplayVersion) installed"
        if ($hc.InstallLocation) { Write-Info "Location: $($hc.InstallLocation)" }
    } elseif ($hcStore) {
        Write-Ok "HippoCraft (Store) $($hcStore.Version) installed"
    } else {
        Write-Warn 'HippoCraft not detected'
        if ($script:ExitCode -eq 0) { $script:ExitCode = 1 }
    }

    if ($script:ExitCode -eq 0) {
        Write-Info 'To make HippoCraft the default PDF app: right-click any PDF > Open with >'
        Write-Info 'Choose another app > HippoCraft > Always. (Windows blocks scripts from setting this.)'
    }
    if ($script:RebootNeeded) {
        Write-Warn 'Restart Windows to finish.'
        if ($script:ExitCode -eq 0) { $script:ExitCode = 3010 }
    }
    Write-Info "Log: $LogFile"
    Stop-Transcript | Out-Null

    if ($Relaunched -and -not $NoPause) { [void](Read-Host "`nPress Enter to close") }
}
exit $script:ExitCode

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
