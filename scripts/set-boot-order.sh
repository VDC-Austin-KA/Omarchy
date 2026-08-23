#!/usr/bin/env bash
#
# Make the machine boot straight into Omarchy, with Windows still reachable.
#
# Run ON Omarchy as root. Shows the current UEFI boot order, then optionally puts
# the Limine/Omarchy entry first. Windows stays in the list - it just stops being
# the default.
#
# Read-only unless you pass --apply.

set -euo pipefail

RED=$'\e[31m'; GRN=$'\e[32m'; YLW=$'\e[33m'; CYN=$'\e[36m'; DIM=$'\e[2m'; RST=$'\e[0m'

ok()   { printf '  %s[OK]%s   %s\n' "$GRN" "$RST" "$1"; }
bad()  { printf '  %s[FAIL]%s %s\n' "$RED" "$RST" "$1"; }
warn() { printf '  %s[WARN]%s %s\n' "$YLW" "$RST" "$1"; }
info() { printf '         %s%s%s\n' "$DIM" "$1" "$RST"; }
head_() { printf '\n%s=== %s%s\n' "$CYN" "$1" "$RST"; }

APPLY=0
[[ "${1:-}" == "--apply" ]] && APPLY=1

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    cat <<'EOF'
Usage: set-boot-order.sh [--apply]

  (no args)   Show the current UEFI boot order and what would change. Changes nothing.
  --apply     Actually set Omarchy first in the boot order.
EOF
    exit 0
fi

if [[ $EUID -ne 0 ]]; then
    bad "Run as root:  sudo $0 ${1:-}"
    exit 1
fi

if [[ ! -d /sys/firmware/efi ]]; then
    bad "Not booted in UEFI mode - there is no UEFI boot order to manage."
    exit 1
fi

if ! command -v efibootmgr >/dev/null 2>&1; then
    info "Installing efibootmgr..."
    pacman -S --needed --noconfirm efibootmgr
fi

# ------------------------------------------------------------------ current --
head_ "Current UEFI boot entries"

efibootmgr -v | sed 's/^/         /'

current_order="$(efibootmgr | awk -F': ' '/^BootOrder:/ {print $2}')"
[[ -z "$current_order" ]] && { bad "Could not read BootOrder."; exit 1; }

# Find the Omarchy / Limine entry.
omarchy_num="$(efibootmgr | grep -iE '^Boot[0-9A-F]{4}\*?\s+.*(omarchy|limine)' \
               | head -1 | sed -E 's/^Boot([0-9A-F]{4}).*/\1/')"

windows_num="$(efibootmgr | grep -iE '^Boot[0-9A-F]{4}\*?\s+.*windows' \
               | head -1 | sed -E 's/^Boot([0-9A-F]{4}).*/\1/')"

head_ "Analysis"
info "Current order: $current_order"

if [[ -z "$omarchy_num" ]]; then
    bad "No Omarchy/Limine boot entry found."
    info "If you just installed, the entry may be named after the disk instead."
    info "Look at the list above and set the order manually in your BIOS."
    exit 1
fi
ok "Omarchy/Limine entry: Boot$omarchy_num"

if [[ -n "$windows_num" ]]; then
    ok "Windows entry: Boot$windows_num (will be kept, just not first)"
else
    warn "No Windows entry found in UEFI. It may be on a drive the firmware lists separately."
fi

first="${current_order%%,*}"
if [[ "$first" == "$omarchy_num" ]]; then
    ok "Omarchy is ALREADY first. Nothing to do."
    printf '\n'
    info "Your machine will boot straight into Omarchy."
    [[ -n "$windows_num" ]] && info "To boot Windows once: sudo efibootmgr --bootnext $windows_num && sudo reboot"
    printf '\n'
    exit 0
fi

# Build the new order: Omarchy first, everything else in its existing relative order.
new_order="$omarchy_num"
IFS=',' read -ra entries <<< "$current_order"
for e in "${entries[@]}"; do
    [[ "$e" == "$omarchy_num" ]] && continue
    new_order="$new_order,$e"
done

info "Proposed order: $new_order"

# -------------------------------------------------------------------- apply --
if [[ $APPLY -eq 0 ]]; then
    head_ "Dry run"
    info "Nothing changed. To apply:"
    info "    sudo $0 --apply"
    printf '\n'
    exit 0
fi

head_ "Applying"

if efibootmgr --bootorder "$new_order" >/dev/null; then
    ok "Boot order set: $new_order"
else
    bad "Failed to set boot order."
    exit 1
fi

printf '\n'
efibootmgr | sed 's/^/         /'

head_ "Done"
cat <<EOF
         This machine will now boot straight into Omarchy.
EOF
if [[ -n "$windows_num" ]]; then
cat <<EOF

         To boot Windows just once, without changing the default:
             sudo efibootmgr --bootnext $windows_num && sudo reboot
EOF
fi
cat <<'EOF'

         Note: some firmware rewrites BootOrder on its own, especially after a
         BIOS update or a CMOS reset. If Windows takes over the default again,
         re-run this script, or set the order in the BIOS boot menu directly.
EOF
printf '\n'
