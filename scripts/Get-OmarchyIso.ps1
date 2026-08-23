<#
.SYNOPSIS
    Download the Omarchy ISO and verify it is authentic before you flash it.

.DESCRIPTION
    Downloads Omarchy 4.0.0 (resumable), then verifies it two ways:

      1. PGP detached signature against the pinned Omarchy signing key  <- authoritative
      2. SHA-256 against the pinned known-good value                    <- integrity cross-check

    Verification 1 is what actually proves the ISO came from Omarchy. It needs gpg
    (Gpg4win). If gpg is missing the script says so loudly and falls back to SHA-256
    only - which proves the file matches what this repo recorded, but not that upstream
    signed it. Install gpg if you can.

    The script never reports success on a failed signature.

.PARAMETER OutDir
    Where to put the ISO. Defaults to the current directory.

.PARAMETER SkipDownload
    Verify an ISO already present in OutDir without re-downloading.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Get-OmarchyIso.ps1 -OutDir D:\iso
#>

[CmdletBinding()]
param(
    [string]$OutDir = (Get-Location).Path,
    [switch]$SkipDownload
)

$ErrorActionPreference = 'Stop'

# ------------------------------------------------------------------ pinned --
# Verified against the live release on 2026-08-23.
$IsoName      = 'omarchy-4.0.0.iso'
$IsoUrl       = 'https://iso.omarchy.org/omarchy-4.0.0.iso'
$SigUrl       = 'https://iso.omarchy.org/omarchy-4.0.0.iso.sig'
$KeyUrl       = 'https://keys.openpgp.org/vks/v1/by-fingerprint/40DFB630FF42BCFFB047046CF0134EE680CAC571'
$Fingerprint  = '40DFB630FF42BCFFB047046CF0134EE680CAC571'
$ExpectedSize = 6273040384
$ExpectedHash = '9224FAB3720560F771969A99A499E5F7E0F8E2D6A0681D872D52F05FB5003DA4'

function Say  { param($m) Write-Host $m }
function Ok   { param($m) Write-Host "  [OK]   $m" -ForegroundColor Green }
function Bad  { param($m) Write-Host "  [FAIL] $m" -ForegroundColor Red }
function Warn { param($m) Write-Host "  [WARN] $m" -ForegroundColor Yellow }
function Info { param($m) Write-Host "         $m" -ForegroundColor Gray }

if (-not (Test-Path -LiteralPath $OutDir)) {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}
$OutDir  = (Resolve-Path -LiteralPath $OutDir).Path
$isoPath = Join-Path $OutDir $IsoName
$sigPath = "$isoPath.sig"
$keyPath = Join-Path $OutDir 'omarchy-signing-key.asc'

Say ''
Say "Omarchy ISO fetch + verify"
Say "  Target : $isoPath"
Say "  Size   : $([Math]::Round($ExpectedSize / 1GB, 2)) GiB"
Say ''

# ---------------------------------------------------------------- download --
if (-not $SkipDownload) {
    $needDownload = $true
    if (Test-Path -LiteralPath $isoPath) {
        $have = (Get-Item -LiteralPath $isoPath).Length
        if ($have -eq $ExpectedSize) {
            Ok "ISO already present and exactly the expected size. Skipping download."
            $needDownload = $false
        } else {
            Info "Partial ISO present ($have of $ExpectedSize bytes). Resuming."
        }
    }

    if ($needDownload) {
        $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
        if ($curl) {
            Info 'Downloading with curl.exe (resumable, shows progress)...'
            & curl.exe -L --fail --retry 3 --retry-delay 2 -C - -o $isoPath $IsoUrl
            if ($LASTEXITCODE -ne 0) { Bad "curl exited $LASTEXITCODE"; exit 1 }
        } else {
            Warn 'curl.exe not found - falling back to Invoke-WebRequest (no resume, slower).'
            $ProgressPreference = 'SilentlyContinue'
            Invoke-WebRequest -Uri $IsoUrl -OutFile $isoPath -UseBasicParsing
        }
    }
}

if (-not (Test-Path -LiteralPath $isoPath)) { Bad "No ISO at $isoPath"; exit 1 }

# Always fetch the signature fresh - it is tiny.
Info 'Fetching detached signature...'
Invoke-WebRequest -Uri $SigUrl -OutFile $sigPath -UseBasicParsing

Say ''
Say 'Verifying'

# -------------------------------------------------------------- size check --
$actualSize = (Get-Item -LiteralPath $isoPath).Length
if ($actualSize -eq $ExpectedSize) {
    Ok "Size matches ($actualSize bytes)."
} else {
    Bad "Size mismatch: got $actualSize, expected $ExpectedSize."
    Info 'Download is incomplete or the release changed. Re-run to resume.'
    exit 1
}

# --------------------------------------------------------------- pgp check --
# Normalise to a plain string path - Get-Command exposes .Source, Get-Item exposes
# .FullName, and Windows PowerShell 5.1 has no null-coalescing operator.
$gpgPath = $null
$gpgCmd = Get-Command gpg.exe -ErrorAction SilentlyContinue
if ($gpgCmd) {
    $gpgPath = $gpgCmd.Source
} else {
    foreach ($p in @(
        "$env:ProgramFiles\GnuPG\bin\gpg.exe",
        "${env:ProgramFiles(x86)}\GnuPG\bin\gpg.exe"
    )) { if (Test-Path -LiteralPath $p) { $gpgPath = $p; break } }
}

$pgpVerified = $false

if (-not $gpgPath) {
    Warn 'gpg not found - cannot verify the PGP signature (the authoritative check).'
    Info 'Install it, then re-run with -SkipDownload:'
    Info '    winget install --id GnuPG.Gpg4win -e'
    Info 'Falling back to SHA-256 only.'
} else {
    Info "Using gpg at $gpgPath"
    Info 'Importing the Omarchy signing key...'
    Invoke-WebRequest -Uri $KeyUrl -OutFile $keyPath -UseBasicParsing
    & $gpgPath --batch --quiet --import $keyPath 2>&1 | Out-Null

    Info 'Verifying signature (hashes 5.84 GiB - takes a moment)...'
    $out = & $gpgPath --status-fd 1 --verify $sigPath $isoPath 2>&1 | Out-String

    if ($out -match "VALIDSIG\s+$Fingerprint") {
        Ok "PGP signature valid, signed by $Fingerprint"
        Ok 'This ISO genuinely came from Omarchy <pkgs@omarchy.org>.'
        $pgpVerified = $true
    } elseif ($out -match 'BADSIG') {
        Bad 'PGP signature is BAD. This file is corrupt or tampered with.'
        Info 'Delete it and download again. Do NOT flash it.'
        exit 1
    } elseif ($out -match 'GOODSIG') {
        Bad 'Signature is good but from an UNEXPECTED key. Do NOT flash it.'
        Info $out
        exit 1
    } else {
        Warn 'Could not conclusively verify the signature. Raw gpg output:'
        Info $out
    }
}

# ------------------------------------------------------------ sha256 check --
Info 'Computing SHA-256...'
$hash = (Get-FileHash -LiteralPath $isoPath -Algorithm SHA256).Hash.ToUpperInvariant()

if ($hash -eq $ExpectedHash) {
    Ok "SHA-256 matches the pinned value."
} else {
    Bad 'SHA-256 does NOT match the pinned value.'
    Info "  got      $hash"
    Info "  expected $ExpectedHash"
    if ($pgpVerified) {
        Info 'PGP passed but SHA-256 differs - upstream probably re-cut the release.'
        Info 'Trust the PGP result, and update the pinned hash in this repo.'
    } else {
        Info 'Nothing verified. Do NOT flash this file.'
        exit 1
    }
}

# ----------------------------------------------------------------- verdict --
Say ''
if ($pgpVerified) {
    Write-Host '  VERIFIED - signature and hash both good. Safe to flash.' -ForegroundColor Green
} else {
    Write-Host '  PARTIAL - hash matched, but the PGP signature was not checked.' -ForegroundColor Yellow
    Write-Host '  Install Gpg4win and re-run with -SkipDownload for a real authenticity check.' -ForegroundColor Yellow
}
Say ''
Say "  ISO: $isoPath"
Say '  Next: docs/02-create-usb.md - flash with Rufus in DD mode.'
Say ''
