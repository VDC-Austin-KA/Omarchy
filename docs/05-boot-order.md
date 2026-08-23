# 5. Boot straight into Omarchy, and re-protect Windows

## 5.1 What "immediately boot" actually means

You asked to boot straight into Omarchy at startup. Two separate things control that, and
it's worth being precise, because only one of them is a boot *menu*:

| Stage | Do you get a prompt? | Controlled by |
| --- | --- | --- |
| Firmware picks a bootloader | No, once boot order is set | UEFI BootOrder — §5.2 |
| Limine picks an entry | No — Omarchy boots its UKI directly | Limine |
| **LUKS passphrase** | **Yes, if you kept encryption** | Your choice at install — §5.3 |

So after §5.2 there is no boot menu and no OS picker. If you took the encryption default,
you will still type a passphrase. That is disk encryption doing its job, not a
misconfiguration.

## 5.2 Set the boot order

From Omarchy:

```bash
sudo ./scripts/set-boot-order.sh            # dry run - shows what would change
sudo ./scripts/set-boot-order.sh --apply    # apply it
```

This puts the Omarchy/Limine UEFI entry first and leaves every other entry, Windows
included, in place behind it.

By hand:

```bash
sudo efibootmgr                      # find the Omarchy/Limine entry number
sudo efibootmgr --bootorder 0001,0000    # Omarchy first, then the rest
```

### Booting Windows when you want it

The boot order sets the *default*, not the only option:

```bash
# Boot Windows exactly once, then revert to Omarchy
sudo efibootmgr --bootnext 0000 && sudo reboot
```

Or use your firmware's one-time boot menu (`F12`) — nothing permanent changes.

> Some firmware rewrites `BootOrder` on its own, particularly after a BIOS update, a CMOS
> reset, or a Windows feature update. If Windows silently reclaims the default, re-run
> `set-boot-order.sh --apply`.

## 5.3 The passphrase prompt — your three options

**Option A — keep it (recommended).** Type a passphrase at each boot. Full protection: the
drive is unreadable if the machine is stolen. Costs a few seconds.

**Option B — no encryption.** Truly unattended boot straight to the desktop. Only
reasonable for a desktop that never leaves home and holds nothing sensitive. This is
decided at install time (`Ctrl+C` at the format prompt) — changing it later means
reinstalling.

**Option C — TPM auto-unlock.** The TPM releases the key automatically, but only when the
boot state is unchanged — so no typing, and the drive stays encrypted at rest.

Option C is only sensible *because* you completed step 4. The TPM policy binds to Secure
Boot state, so with your own enrolled keys and a signed bootloader, an attacker can't
swap in a different bootloader to unseal the key. Without Secure Boot it's much weaker.

```bash
# Identify the LUKS partition
lsblk -f | grep crypto_LUKS

# Enroll the TPM against Secure Boot state (PCR 7)
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/nvme1n1p2

sudo mkinitcpio -P
sudo reboot
```

Substitute your actual LUKS partition for `/dev/nvme1n1p2`.

**Keep your passphrase.** It remains valid, and you'll need it whenever PCR 7 changes —
after a BIOS update, a Secure Boot settings change, or re-enrolling keys. Don't remove the
passphrase protector; if you do and the TPM state shifts, the data is unrecoverable.

## 5.4 Re-enable BitLocker on Windows

Do this **last**, now that the Secure Boot state is final. Re-enabling earlier just means
another recovery-key prompt when the state changes again.

Boot Windows and confirm `msinfo32` shows **Secure Boot State: On**, then:

```powershell
Get-BitLockerVolume | Where-Object EncryptionPercentage -gt 0 | ForEach-Object {
    Resume-BitLocker -MountPoint $_.MountPoint
}

Get-BitLockerVolume | Select-Object MountPoint, ProtectionStatus
```

`ProtectionStatus` should read `On` again. BitLocker re-seals to the current TPM state,
which now includes your enrolled Secure Boot keys — so normal boots stop prompting.

Then **save the recovery key again**. Re-sealing can rotate it, and the copy you saved in
step 1 may no longer be the current one.

---

## Checklist

- [ ] `set-boot-order.sh --apply` run; Omarchy is first
- [ ] Machine boots into Omarchy with no menu
- [ ] Windows still reachable via `--bootnext` or `F12`
- [ ] Encryption choice made deliberately (A, B, or C)
- [ ] BitLocker resumed, `ProtectionStatus: On`
- [ ] Current BitLocker recovery key saved off-machine

Trouble? [6. Recovery](06-recovery.md)
