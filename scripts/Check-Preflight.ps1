<#
.SYNOPSIS
    Pre-flight check before building an Omarchy install USB and installing to a spare drive.

.DESCRIPTION
    Read-only. Changes nothing. Reports the four things that decide whether this install
    goes smoothly:

      1. BitLocker state per volume  - you must suspend it before touching Secure Boot
      2. Firmware mode + Secure Boot - UEFI is required; Secure Boot must be off to install
      3. Internal drives with serials - so you can identify the spare drive in the installer
      4. Removable drives            - so you flash the USB stick and not something else

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Check-Preflight.ps1
#>

[CmdletBinding()]
param()

$ErrorActionPreference = 'Continue'

$script:Problems = @()
$script:Warnings = @()

function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host "=== $Title " -ForegroundColor Cyan -NoNewline
    Write-Host ('=' * [Math]::Max(0, 60 - $Title.Length)) -ForegroundColor Cyan
}

function Add-Problem { param([string]$m) $script:Problems += $m; Write-Host "  [BLOCKER] $m" -ForegroundColor Red }
function Add-Warning { param([string]$m) $script:Warnings += $m; Write-Host "  [WARN]    $m" -ForegroundColor Yellow }
function Add-Ok      { param([string]$m) Write-Host "  [OK]      $m" -ForegroundColor Green }
function Add-Info    { param([string]$m) Write-Host "            $m" -ForegroundColor Gray }

$isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Write-Host ''
Write-Host 'Omarchy install pre-flight' -ForegroundColor White
Write-Host ('Host: {0}   User: {1}   Admin: {2}' -f $env:COMPUTERNAME, $env:USERNAME, $isAdmin) -ForegroundColor Gray

if (-not $isAdmin) {
    Write-Host ''
    Write-Host '  Not running as Administrator - BitLocker and disk serials may be unavailable.' -ForegroundColor Yellow
    Write-Host '  Re-run from an elevated PowerShell for the full picture.' -ForegroundColor Yellow
}

# ---------------------------------------------------------------- firmware --
Write-Section 'Firmware and Secure Boot'

$firmware = $env:firmware_type
if (-not $firmware) {
    try { $firmware = (Get-ComputerInfo -Property BiosFirmwareType -ErrorAction Stop).BiosFirmwareType } catch { $firmware = 'Unknown' }
}

if ($firmware -match 'UEFI') {
    Add-Ok "Firmware mode: UEFI"
} elseif ($firmware -match 'Legacy|BIOS') {
    Add-Problem "Firmware mode is $firmware (legacy BIOS). Omarchy's Secure Boot path needs UEFI."
} else {
    Add-Warning "Could not determine firmware mode (reported: '$firmware'). Check your BIOS directly."
}

try {
    $sb = Confirm-SecureBootUEFI -ErrorAction Stop
    if ($sb) {
        Add-Info 'Secure Boot: ON'
        Add-Info 'Expected right now. You will turn it OFF to install, then back ON at the end.'
    } else {
        Add-Info 'Secure Boot: OFF'
        Add-Info 'Ready to install. Remember to re-enable it after enrolling keys (docs/04).'
    }
} catch {
    Add-Warning "Could not read Secure Boot state: $($_.Exception.Message)"
    Add-Info 'Usually means legacy BIOS mode, or the cmdlet needs elevation.'
}

# --------------------------------------------------------------- bitlocker --
Write-Section 'BitLocker'

$blAvailable = $null -ne (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)

if (-not $blAvailable) {
    Add-Warning 'Get-BitLockerVolume not available (common on Windows Home).'
    Add-Info 'Check manually: Settings > Privacy & security > Device encryption.'
    Add-Info 'If "Device encryption" is On, turn it off before changing Secure Boot.'
} elseif (-not $isAdmin) {
    Add-Warning 'Need Administrator to read BitLocker state.'
} else {
    try {
        $vols = @(Get-BitLockerVolume -ErrorAction Stop)
        if ($vols.Count -eq 0) {
            Add-Ok 'No BitLocker-managed volumes found.'
        }
        foreach ($v in $vols) {
            $mp  = $v.MountPoint
            $pct = $v.EncryptionPercentage
            $st  = $v.ProtectionStatus

            if ($st -eq 'On') {
                Add-Problem "$mp is BitLocker-protected (encryption $pct%)."
                Add-Info    "  Suspend it before changing Secure Boot, or Windows will demand a recovery key:"
                Add-Info    "      Suspend-BitLocker -MountPoint '$mp' -RebootCount 0"
                Add-Info    "  Save the recovery key first:"
                Add-Info    "      (Get-BitLockerVolume -MountPoint '$mp').KeyProtector |"
                Add-Info    "        Where-Object KeyProtectorType -eq 'RecoveryPassword' |"
                Add-Info    "        Select-Object KeyProtectorId, RecoveryPassword"
            } elseif ($pct -gt 0) {
                Add-Warning "$mp protection is $st but disk is $pct% encrypted - verify it is fully decrypted or suspended."
            } else {
                Add-Ok "$mp is not BitLocker-protected."
            }
        }
    } catch {
        Add-Warning "BitLocker query failed: $($_.Exception.Message)"
    }
}

# ------------------------------------------------------------------- disks --
Write-Section 'Internal drives - identify your spare'

try {
    $disks = @(Get-Disk -ErrorAction Stop | Sort-Object Number)
    foreach ($d in $disks) {
        $removable = ($d.BusType -eq 'USB')
        if ($removable) { continue }

        $sizeGB = [Math]::Round($d.Size / 1GB, 1)
        $serial = if ($d.SerialNumber) { $d.SerialNumber.Trim() } else { '(none reported)' }

        Write-Host ("  Disk {0}: {1}" -f $d.Number, $d.FriendlyName) -ForegroundColor White
        Add-Info ("Size          : {0} GB" -f $sizeGB)
        Add-Info ("Serial        : {0}" -f $serial)
        Add-Info ("Partition tbl : {0}" -f $d.PartitionStyle)
        Add-Info ("Bus           : {0}" -f $d.BusType)
        Add-Info ("Is boot disk  : {0}" -f $d.IsBoot)

        if ($d.PartitionStyle -eq 'MBR') {
            Add-Warning ("Disk {0} is MBR. A UEFI Omarchy install wants GPT; the installer will repartition it." -f $d.Number)
        }
        if ($d.IsBoot) {
            Add-Info '^ This is your Windows boot disk. Do NOT select this one in the Omarchy installer.'
        }
        Write-Host ''
    }

    $nonBoot = @($disks | Where-Object { -not $_.IsBoot -and $_.BusType -ne 'USB' })
    if ($nonBoot.Count -eq 0) {
        Add-Problem 'No spare internal drive found. Only the Windows boot disk is present.'
        Add-Info    'You said you are installing to a second drive - it is not showing up. Check it is connected and initialised.'
    } elseif ($nonBoot.Count -eq 1) {
        Add-Ok ("Exactly one spare internal drive: Disk {0} ({1}). This is your Omarchy target." -f $nonBoot[0].Number, $nonBoot[0].FriendlyName)
        Add-Info ("Write down its serial: {0}" -f $nonBoot[0].SerialNumber)
        Add-Info 'You will match on model + size + serial in the installer, which shows Linux names like /dev/nvme1n1.'
    } else {
        Add-Warning ("{0} non-boot internal drives found. Be certain which one you intend to erase." -f $nonBoot.Count)
    }
} catch {
    Add-Warning "Could not enumerate disks: $($_.Exception.Message)"
}

# --------------------------------------------------------------- usb stick --
Write-Section 'Removable drives - your USB target'

$isoBytes = 6273040384
try {
    $usb = @(Get-Disk -ErrorAction Stop | Where-Object BusType -eq 'USB')
    if ($usb.Count -eq 0) {
        Add-Problem 'No USB drive detected. Plug in the thumb drive you intend to use.'
    }
    foreach ($u in $usb) {
        $sizeGB = [Math]::Round($u.Size / 1GB, 1)
        Write-Host ("  Disk {0}: {1}" -f $u.Number, $u.FriendlyName) -ForegroundColor White
        Add-Info ("Size   : {0} GB" -f $sizeGB)

        $letters = @(Get-Partition -DiskNumber $u.Number -ErrorAction SilentlyContinue |
                     Where-Object DriveLetter |
                     ForEach-Object { "$($_.DriveLetter):" })
        if ($letters.Count -gt 0) { Add-Info ("Letters: {0}" -f ($letters -join ', ')) }

        if ($u.Size -lt $isoBytes) {
            Add-Problem ("Disk {0} is too small. Need at least 8 GB; the ISO alone is 5.84 GiB." -f $u.Number)
        } else {
            Add-Ok ("Disk {0} is large enough for the Omarchy ISO." -f $u.Number)
            Add-Warning ("Flashing Disk {0} ERASES it completely. Copy anything you want off it now." -f $u.Number)
        }
        Write-Host ''
    }
} catch {
    Add-Warning "Could not enumerate USB drives: $($_.Exception.Message)"
}

# ------------------------------------------------------------------ verdict --
Write-Section 'Verdict'

if ($script:Problems.Count -eq 0 -and $script:Warnings.Count -eq 0) {
    Write-Host '  Clear. Continue to docs/02-create-usb.md.' -ForegroundColor Green
} else {
    if ($script:Problems.Count -gt 0) {
        Write-Host ("  {0} blocker(s) - resolve before continuing:" -f $script:Problems.Count) -ForegroundColor Red
        $script:Problems | ForEach-Object { Write-Host "    - $_" -ForegroundColor Red }
    }
    if ($script:Warnings.Count -gt 0) {
        Write-Host ("  {0} warning(s) - read, then decide:" -f $script:Warnings.Count) -ForegroundColor Yellow
        $script:Warnings | ForEach-Object { Write-Host "    - $_" -ForegroundColor Yellow }
    }
}

Write-Host ''
Write-Host '  Reminder: save your BitLocker recovery key somewhere OFF this machine' -ForegroundColor White
Write-Host '  (phone photo, another device, printed) before you change any BIOS setting.' -ForegroundColor White
Write-Host ''
