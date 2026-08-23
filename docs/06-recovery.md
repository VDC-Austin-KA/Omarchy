# 6. Recovery

Nothing here is unrecoverable except a lost BitLocker recovery key. Work through the
symptom that matches.

---

## Windows demands a BitLocker recovery key

**Cause.** You changed Secure Boot state while BitLocker protection was active. Expected
behaviour, not a fault.

**Fix.** Enter the 48-digit key you saved in [step 1](01-preflight-windows.md). Also
available at <https://account.microsoft.com/devices/recoverykey> if the drive was ever
linked to your Microsoft account.

Once in, suspend protection properly so it stops recurring:

```powershell
Suspend-BitLocker -MountPoint "C:" -RebootCount 0
```

**If you don't have the key and it was never escrowed to your Microsoft account, the data
is gone.** No workaround exists — that's the point of the feature. Restore the Windows
drive from backup.

---

## Blank screen after enabling Secure Boot

**Cause.** Almost always: the UKI, kernel, or initramfs got signed. Limine verifies the
UKI by BLAKE2B hash from `limine.conf`; signing changes the bytes, the hash mismatches,
and Limine gives up silently.

**Immediate fix.** BIOS → Secure Boot **Disabled** → boot normally.

**Real fix.** From Omarchy:

```bash
sudo sbctl list-files          # what sbctl is tracking
```

Remove any UKI / kernel entry from sbctl's database so it stops re-signing it:

```bash
sudo sbctl remove-file /boot/EFI/Linux/omarchy.efi     # adjust to the real path
```

Then rebuild so a clean unsigned UKI is generated and its hash re-recorded:

```bash
sudo mkinitcpio -P
sudo limine-update
```

Confirm only Limine binaries are tracked:

```bash
sudo sbctl list-files
```

Re-enable Secure Boot in BIOS.

---

## `sbctl enroll-keys` fails

**Cause.** Firmware isn't in Setup Mode.

```bash
sudo sbctl status     # "Setup Mode" must be Enabled
```

**Fix.** BIOS → clear/delete all Secure Boot keys. Some vendors need "Restore Factory
Keys" first, then clear. See [4.1](04-secure-boot.md).

Locked-down OEM firmware occasionally won't allow custom keys at all. If there is
genuinely no clear-keys option, custom-key Secure Boot isn't available on that machine —
run with Secure Boot off, which is Omarchy's default posture.

---

## Windows stopped booting after enrolling keys

**Cause.** Keys enrolled without `--microsoft`, so the firmware no longer trusts the
Windows Boot Manager.

**Fix.** Re-enroll, keeping Microsoft's keys:

```bash
sudo sbctl reset                       # back to Setup Mode
sudo sbctl enroll-keys --microsoft
sudo sbctl sign -s /boot/EFI/limine/limine_x64.efi
sudo sbctl sign -s /boot/EFI/BOOT/BOOTX64.EFI
```

If `sbctl reset` isn't available, clear the keys from BIOS and re-run
`scripts/enable-secure-boot.sh`.

---

## Machine boots Windows instead of Omarchy

Boot order. Run:

```bash
sudo ./scripts/set-boot-order.sh --apply
```

If it keeps reverting, set the order in the BIOS boot menu directly — some firmware
overrides `efibootmgr`. A few Windows feature updates also reassert Windows Boot Manager
as default; just re-run the script.

---

## USB won't boot

In rough order of likelihood:

1. **Flashed in ISO mode instead of DD mode.** Most common cause. Re-flash with Rufus,
   choosing **DD Image mode**. See [step 2](02-create-usb.md).
2. **Fast Boot enabled** — disable it in BIOS; it skips USB enumeration.
3. **Booted the legacy entry** — pick the `UEFI:`-prefixed one.
4. **CSM enabled** — set UEFI-only.
5. **Bad stick or port** — try a different USB port, ideally USB 2.0, and directly on the
   machine rather than through a hub.

---

## Emergency shell right after installing

Usually an incomplete or ISO-mode USB write. Re-verify the ISO
(`scripts/Get-OmarchyIso.ps1 -SkipDownload`), re-flash in DD mode, reinstall.

---

## Both drives look identical in the installer

Stop before selecting anything. Power off, physically disconnect the Windows drive, boot
the installer, and confirm only one drive is listed. Install to it, power off, reconnect
Windows.

Slower, and it removes the only genuinely unrecoverable mistake in this process.

---

## Starting over

The install is confined to the spare drive. To redo it, boot the USB again and reinstall
to that same drive — Windows is untouched.

To remove Omarchy entirely:

1. Boot Windows.
2. `diskmgmt.msc` → delete the partitions on the spare drive.
3. Remove the stale UEFI entry: `bcdedit /enum firmware` then
   `bcdedit /delete {guid}`, or clear it from the BIOS boot menu.
4. If you enrolled custom Secure Boot keys and want the stock setup back:
   BIOS → **Restore Factory Keys**.
