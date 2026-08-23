#!/usr/bin/env bash
#
# Enable Secure Boot on Omarchy (Limine + UKI) while keeping Windows bootable.
#
# Run this ON Omarchy, as root, AFTER installing, with:
#   - Secure Boot currently OFF
#   - firmware in SETUP MODE (Secure Boot keys cleared in BIOS)
#
# What it does:
#   1. installs sbctl
#   2. creates your own Secure Boot keys
#   3. enrolls them, KEEPING Microsoft's keys so Windows still boots
#   4. signs ONLY the Limine EFI binaries
#   5. verifies, and tells you what to do next
#
# What it deliberately does NOT do: sign the UKI, kernel, or initramfs.
# Limine verifies those itself using BLAKE2B hashes recorded in limine.conf.
# Signing them externally corrupts that check and you get a silent blank screen.
# See docs/04-secure-boot.md.
#
# Safe to re-run.

set -euo pipefail

RED=$'\e[31m'; GRN=$'\e[32m'; YLW=$'\e[33m'; CYN=$'\e[36m'; DIM=$'\e[2m'; RST=$'\e[0m'

ok()   { printf '  %s[OK]%s   %s\n'   "$GRN" "$RST" "$1"; }
bad()  { printf '  %s[FAIL]%s %s\n'   "$RED" "$RST" "$1"; }
warn() { printf '  %s[WARN]%s %s\n'   "$YLW" "$RST" "$1"; }
info() { printf '         %s%s%s\n'   "$DIM" "$1" "$RST"; }
head_() { printf '\n%s=== %s%s\n' "$CYN" "$1" "$RST"; }

ENROLL_FIRMWARE_BUILTIN=0
ASSUME_YES=0

usage() {
    cat <<'EOF'
Usage: enable-secure-boot.sh [options]

  --firmware-builtin   Also retain the OEM firmware's built-in keys.
                       Use this if your machine has a discrete GPU or other
                       option ROMs that are signed by the vendor - without it
                       they may fail to initialise under Secure Boot.
  --yes                Do not prompt for confirmation.
  -h, --help           Show this help.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --firmware-builtin) ENROLL_FIRMWARE_BUILTIN=1; shift ;;
        --yes|-y)           ASSUME_YES=1; shift ;;
        -h|--help)          usage; exit 0 ;;
        *) bad "Unknown option: $1"; usage; exit 2 ;;
    esac
done

# ------------------------------------------------------------- sanity gate --
head_ "Checks"

if [[ $EUID -ne 0 ]]; then
    bad "Run as root:  sudo $0"
    exit 1
fi
ok "Running as root."

if [[ ! -d /sys/firmware/efi ]]; then
    bad "Not booted in UEFI mode. Secure Boot is not possible here."
    exit 1
fi
ok "Booted in UEFI mode."

if ! command -v sbctl >/dev/null 2>&1; then
    info "Installing sbctl..."
    pacman -S --needed --noconfirm sbctl
fi
ok "sbctl present: $(sbctl --version 2>/dev/null | head -1)"

# ------------------------------------------------------------ setup mode? --
head_ "Firmware state"

sb_status="$(sbctl status 2>&1 || true)"
printf '%s\n' "$sb_status" | sed 's/^/         /'

if printf '%s' "$sb_status" | grep -qi 'Setup Mode:.*\(Enabled\|✓\)'; then
    ok "Firmware is in Setup Mode - keys can be enrolled."
elif printf '%s' "$sb_status" | grep -qi 'Setup Mode:.*\(Disabled\|✗\)'; then
    bad "Firmware is NOT in Setup Mode. Cannot enroll keys."
    info "Reboot into BIOS and either:"
    info "  - choose 'Delete all Secure Boot keys' / 'Clear Secure Boot keys', or"
    info "  - restore factory keys, then clear them"
    info "Different vendors word it differently. It usually lives under Security > Secure Boot."
    info "Then boot back into Omarchy and re-run this script."
    exit 1
else
    warn "Could not determine Setup Mode from sbctl status. Read the output above."
    if [[ $ASSUME_YES -eq 0 ]]; then
        read -rp "  Continue anyway? [y/N] " reply
        [[ "$reply" =~ ^[Yy]$ ]] || exit 1
    fi
fi

# --------------------------------------------------------------- find efis --
head_ "Locating Limine EFI binaries"

mapfile -t LIMINE_EFIS < <(
    find /boot /efi -maxdepth 6 \
         \( -iname 'limine_x64.efi' -o -iname 'limine.efi' -o -ipath '*/EFI/BOOT/BOOTX64.EFI' \) \
         -type f 2>/dev/null | sort -u
)

if [[ ${#LIMINE_EFIS[@]} -eq 0 ]]; then
    bad "Found no Limine EFI binaries under /boot or /efi."
    info "Check that your ESP is mounted, then look for limine_x64.efi yourself."
    exit 1
fi

for f in "${LIMINE_EFIS[@]}"; do ok "will sign: $f"; done

# Loudly refuse to touch UKIs.
mapfile -t UKIS < <(find /boot /efi -maxdepth 6 -ipath '*/EFI/Linux/*.efi' -type f 2>/dev/null | sort -u)
if [[ ${#UKIS[@]} -gt 0 ]]; then
    printf '\n'
    for f in "${UKIS[@]}"; do
        warn "will NOT sign (correct): $f"
    done
    info "Limine verifies the UKI by BLAKE2B hash from limine.conf. Signing it breaks boot."
fi

# ------------------------------------------------------------- confirm --
if [[ $ASSUME_YES -eq 0 ]]; then
    head_ "Confirm"
    info "About to create Secure Boot keys and enroll them into your firmware."
    info "Microsoft's keys will be retained so Windows keeps booting."
    [[ $ENROLL_FIRMWARE_BUILTIN -eq 1 ]] && info "OEM firmware built-in keys will also be retained."
    printf '\n'
    read -rp "  Proceed? [y/N] " reply
    [[ "$reply" =~ ^[Yy]$ ]] || { info "Aborted, nothing changed."; exit 0; }
fi

# ----------------------------------------------------------- create + enroll --
head_ "Creating keys"

if sbctl status 2>/dev/null | grep -qi 'Installed:.*sbctl is installed'; then
    ok "sbctl keys already exist - keeping them."
else
    sbctl create-keys
    ok "Keys created in /var/lib/sbctl."
fi

head_ "Enrolling keys"

enroll_args=(--microsoft)
[[ $ENROLL_FIRMWARE_BUILTIN -eq 1 ]] && enroll_args+=(--firmware-builtin)

info "Running: sbctl enroll-keys ${enroll_args[*]}"
if sbctl enroll-keys "${enroll_args[@]}"; then
    ok "Keys enrolled, Microsoft's keys retained."
else
    bad "enroll-keys failed. Firmware is probably not in Setup Mode."
    exit 1
fi

# ------------------------------------------------------------------- sign --
head_ "Signing Limine"

for f in "${LIMINE_EFIS[@]}"; do
    # -s records the file in sbctl's database so it is re-signed automatically
    # whenever Limine is updated by pacman.
    if sbctl sign -s "$f"; then
        ok "signed + tracked: $f"
    else
        warn "could not sign: $f"
    fi
done

# ----------------------------------------------------------------- verify --
head_ "Verification"

sbctl verify 2>&1 | sed 's/^/         /' || true

printf '\n'
sbctl status 2>&1 | sed 's/^/         /' || true

# ------------------------------------------------------------------- next --
head_ "Next steps"

cat <<EOF
         1. Reboot into your BIOS.
         2. Turn Secure Boot back ON. Save and exit.
         3. Boot into Omarchy and confirm:
                sbctl status          # Secure Boot: Enabled
         4. Confirm Windows still boots, then re-enable BitLocker there.
         5. Set the boot order so Omarchy comes first:
                sudo ./set-boot-order.sh

         If you get a blank screen after enabling Secure Boot, do not panic -
         turn Secure Boot off again in BIOS and see docs/06-recovery.md.
EOF
printf '\n'
