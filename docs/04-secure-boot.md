# 4. Turn Secure Boot back on

This is the step that gets you what you asked for: Secure Boot **enabled**, booting
Omarchy, with Windows still bootable.

## Why it takes work

Secure Boot means the firmware refuses to run any bootloader not signed by a key it
trusts. Out of the box that trust list holds Microsoft's keys and your OEM's. Nobody has
signed Omarchy's Limine bootloader with a key your firmware already trusts, which is why
Omarchy ships with Secure Boot off.

The fix isn't to weaken anything — it's to become your own signing authority:

1. Generate your own Secure Boot keys.
2. Enroll them into your firmware, **keeping Microsoft's** so Windows still boots.
3. Sign Limine with your key.
4. Turn Secure Boot on.

The result is a genuinely enforcing Secure Boot setup — arguably stronger than the
default, since the platform key is yours rather than a vendor's.

## The mistake that produces a blank screen

**Sign only the Limine EFI binaries. Never the UKI, kernel, or initramfs.**

Omarchy boots a Unified Kernel Image, and Limine verifies that UKI itself using a BLAKE2B
hash recorded in `limine.conf`. Sign the UKI externally and its bytes change, the recorded
hash no longer matches, and Limine refuses to boot it — with no error message. You get a
black screen and no clue why.

Plenty of generic Arch Secure Boot guides tell you to run `sbctl sign-all` or to sign
everything `sbctl verify` lists. **That advice is wrong for Omarchy** and will break your
boot. Both community guides for Omarchy specifically call this out.

`scripts/enable-secure-boot.sh` signs only the Limine binaries and explicitly reports any
UKI it is deliberately leaving alone.

## 4.1 Put the firmware in Setup Mode

Keys can only be enrolled while the firmware is in **Setup Mode** — its Secure Boot key
store cleared.

Reboot into BIOS, find Secure Boot, and look for one of:

- "Delete all Secure Boot variables"
- "Clear Secure Boot keys"
- "Erase all Secure Boot settings"
- Secure Boot Mode → `Custom` → then delete/clear keys

Some vendors require you to *first* "Restore Factory Keys" and *then* clear them. Leave
Secure Boot itself **disabled** for now.

Save, exit, boot back into Omarchy.

## 4.2 Enroll keys and sign

```bash
cd /path/to/this/repo
sudo ./scripts/enable-secure-boot.sh
```

If your machine has a discrete GPU or other vendor-signed option ROMs, retain the OEM
keys too, or those devices may fail to initialise:

```bash
sudo ./scripts/enable-secure-boot.sh --firmware-builtin
```

The script refuses to proceed unless the firmware is actually in Setup Mode, so if you
missed 4.1 it will tell you rather than fail confusingly.

### By hand

```bash
sudo pacman -S --needed sbctl
sudo sbctl status                 # Setup Mode must be Enabled
sudo sbctl create-keys
sudo sbctl enroll-keys --microsoft          # --microsoft is NOT optional here
sudo sbctl sign -s /boot/EFI/limine/limine_x64.efi
sudo sbctl sign -s /boot/EFI/BOOT/BOOTX64.EFI
sudo sbctl verify
```

Two flags worth understanding:

- **`--microsoft`** keeps Microsoft's keys in the trust store. Omit it and your firmware
  stops trusting the Windows Boot Manager — Windows becomes unbootable.
- **`-s`** on `sbctl sign` records the file in sbctl's database, so pacman re-signs it
  automatically whenever Limine updates. Without it, the next Limine update ships an
  unsigned bootloader and your machine stops booting.

`sbctl verify` will list the UKI as unsigned. **That is correct.** Leave it.

## 4.3 Enable Secure Boot

Reboot into BIOS → Secure Boot → **Enabled**. Save and exit.

Then confirm from Omarchy:

```bash
sudo sbctl status
```

You want `Secure Boot: ✓ Enabled` and `Setup Mode: ✗ Disabled`.

And from Windows — run `msinfo32`, check **Secure Boot State: On**.

## 4.4 If it doesn't boot

Don't start changing things. Go into BIOS, set Secure Boot back to **Disabled**, and boot
normally — you'll be fine. Then see [6. Recovery](06-recovery.md).

The usual cause is signing something that shouldn't have been signed.

---

## Checklist

- [ ] Firmware was in Setup Mode before enrolling
- [ ] Keys enrolled **with** `--microsoft`
- [ ] Only Limine binaries signed; UKI left unsigned
- [ ] `sbctl status` → Secure Boot Enabled
- [ ] Omarchy boots
- [ ] Windows still boots

Next: [5. Boot order and re-protecting Windows](05-boot-order.md)
