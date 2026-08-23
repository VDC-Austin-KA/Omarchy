# 3. Install Omarchy to the spare drive

## 3.1 BIOS: Secure Boot off

Reboot into firmware setup — usually `Del`, `F2`, `F10`, or `F12` during POST.

Before changing anything, **photograph or note the current Secure Boot settings** so you
can reason about them later.

Set:

| Setting | Value | Why |
| --- | --- | --- |
| Secure Boot | **Disabled** | Omarchy's installer requires it off |
| TPM | Disabled, *if* the installer complains | Omarchy's manual mentions it; usually unnecessary |
| Boot mode / CSM | UEFI only, CSM off | Legacy mode breaks the Secure Boot path later |
| Fast Boot | Disabled | Otherwise USB devices are often skipped |

> Confirm BitLocker is suspended before saving. If you skipped
> [step 1](01-preflight-windows.md), Windows will demand its recovery key at the next
> boot. Go back and do it now.

Save and exit.

## 3.2 Boot the USB

Bring up the one-time boot menu — commonly `F12`, `F11`, `F9`, or `Esc`. Prefer this over
permanently reordering boot devices; it's a temporary change you don't have to undo.

Pick the **UEFI**-prefixed entry for your USB stick. If the same stick appears twice, once
with a `UEFI:` prefix and once without, choose the `UEFI:` one — the other is a legacy
boot that leads to the wrong install layout.

**Use a wired or 2.4 GHz USB keyboard.** Not Bluetooth. Omarchy's manual is explicit
about this: Bluetooth isn't available at the pre-boot passphrase prompt, so with a
Bluetooth keyboard you'll be unable to type your disk encryption password after
installing — on every boot, permanently.

## 3.3 Run the installer

Omarchy 4 offers two paths:

- **Full-disk install** — erases the selected drive entirely. **This is what you want**,
  targeting your spare drive.
- **Free-space install** — installs into unallocated space on an existing drive, for
  single-drive dual-boot.

You have a dedicated spare drive, so take the full-disk option and point it at that
drive. It's the cleaner arrangement: each OS owns its disk, and neither installer
repartitions the other.

### Selecting the drive — the one irreversible moment

The installer lists Linux device names. Match against what you recorded in step 1:

```
/dev/nvme0n1   931.5G   Samsung SSD 980 PRO 1TB     <- Windows.  DO NOT SELECT
/dev/nvme1n1   465.8G   WD Blue SN570 500GB         <- spare.    target
```

Cross-check **model and size** against your notes. Do not go by device number —
`nvme0n1` is not reliably "the first drive" as Windows counts them.

If you're not completely certain, back out and power down. Verify by removing the spare
drive, booting, seeing what's missing, and reinstalling it. Or just physically unplug the
Windows drive for the duration of the install.

### Encryption

Omarchy defaults to **full-disk encryption**, and this is the default you want unless it
conflicts with your "boot immediately" goal — see [step 5](05-boot-order.md), which lays
out the trade-off properly.

- Keep it: you'll type a LUKS passphrase at every boot.
- Skip it: press `Ctrl+C` at the disk formatting confirmation.

Choose a passphrase you can type on the keyboard you'll physically have at boot, and note
the keyboard layout — the pre-boot prompt may use US layout regardless of what you pick
during install.

Installation takes roughly 2–10 minutes.

## 3.4 First boot

Remove the USB when prompted and reboot.

Depending on how your firmware ordered things, you may land in Windows instead of
Omarchy. That's fine and expected — you fix the order in
[step 5](05-boot-order.md). For now, use the one-time boot menu (`F12`) to pick the
Omarchy entry.

Confirm you're in and the basics work: network, display, keyboard.

---

## Checklist

- [ ] Secure Boot disabled, CSM off, Fast Boot off
- [ ] Booted the USB via the `UEFI:` entry
- [ ] Wired / 2.4 GHz keyboard in use
- [ ] Installed to the **spare** drive, verified by model + size
- [ ] Omarchy boots

Next: [4. Turn Secure Boot back on](04-secure-boot.md)
