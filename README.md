# Omarchy USB Installer — Windows host, second drive, Secure Boot on

Build an Omarchy install USB from a Windows machine, install Omarchy to a **spare
internal drive** on that same machine, then boot straight into it with **Secure Boot
enabled** and Windows still intact on its own drive.

Everything here was verified against the live Omarchy release on 2026-08-23.

| Fact | Value |
| --- | --- |
| Release | Omarchy 4.0.0 |
| ISO | `https://iso.omarchy.org/omarchy-4.0.0.iso` |
| Size | 6,273,040,384 bytes (5.84 GiB) |
| Signature | `https://iso.omarchy.org/omarchy-4.0.0.iso.sig` (PGP, detached) |
| Signing key | `40DFB630FF42BCFFB047046CF0134EE680CAC571` — `Omarchy <pkgs@omarchy.org>` |
| SHA-256 | `9224fab3720560f771969a99a499e5f7e0f8e2d6a0681d872d52f05fb5003da4` |
| Bootloader | Limine, booting a Unified Kernel Image (UKI) |
| USB required | **8 GB minimum**, and it gets completely erased |

The SHA-256 above is a convenience check. The **authoritative** check is the PGP
signature, which `scripts/Get-OmarchyIso.ps1` performs for you. Upstream publishes no
`.sha256` file; this value was computed from a signature-verified download.

---

## Read this before you start

Three things about your specific setup will bite you if you don't plan for them.

**1. Secure Boot cannot be on during installation.** Omarchy's manual requires you turn
Secure Boot off to install. You turn it back on *afterward* by enrolling your own keys
and signing the bootloader. That is a real, supported path — it is just not the default,
and it is the last step, not the first.

**2. Disabling Secure Boot will lock you out of Windows if BitLocker is on.** BitLocker
seals its key to the TPM, and that seal includes the Secure Boot state. Change Secure
Boot and Windows demands a 48-digit recovery key at next boot. You will change Secure
Boot state *twice* in this process. Suspend BitLocker and save the recovery key first —
step 1 does this. Omarchy's own dual-boot docs say the same thing.

**3. "Immediately boot" and full-disk encryption pull against each other.** Omarchy
defaults to full-disk encryption, so boot goes: firmware → Limine → LUKS passphrase
prompt → desktop. Firmware will go *straight* to Omarchy with no boot menu, but you will
type a passphrase unless you opt out of encryption or set up TPM-backed unlock.
`docs/05-boot-order.md` covers all three choices.

---

## The order matters

Do these in sequence. The ordering is deliberate — re-enabling BitLocker before your
Secure Boot state is final just makes Windows demand the recovery key again.

| # | Step | Where | Doc |
| --- | --- | --- | --- |
| 1 | Suspend BitLocker, save recovery key, identify the spare drive | Windows | [01](docs/01-preflight-windows.md) |
| 2 | Download + PGP-verify the ISO | Windows | [02](docs/02-create-usb.md) |
| 3 | Flash the USB with Rufus in **DD mode** | Windows | [02](docs/02-create-usb.md) |
| 4 | Secure Boot **off**, boot the USB | Firmware | [03](docs/03-install-omarchy.md) |
| 5 | Install to the spare drive — pick it by serial | Omarchy installer | [03](docs/03-install-omarchy.md) |
| 6 | Enroll keys, sign Limine, Secure Boot **on** | Omarchy | [04](docs/04-secure-boot.md) |
| 7 | Set boot order, re-protect Windows | Firmware + both OSes | [05](docs/05-boot-order.md) |

## Scripts

| Script | Runs on | Does |
| --- | --- | --- |
| `scripts/Check-Preflight.ps1` | Windows PowerShell (admin) | Reports BitLocker state per volume, UEFI vs legacy, GPT vs MBR, lists internal drives with serials, and flags which USB stick is a valid target |
| `scripts/Get-OmarchyIso.ps1` | Windows PowerShell | Resumable ISO download, PGP signature verification against the pinned fingerprint, SHA-256 cross-check. Refuses to report success on a bad signature |
| `scripts/enable-secure-boot.sh` | Omarchy, after install | Enrolls sbctl keys with Microsoft's keys retained, signs **only** the Limine binaries, verifies before you reboot |
| `scripts/set-boot-order.sh` | Omarchy, after Secure Boot is on | Shows and sets UEFI boot order so Omarchy is default |

Every script is safe to run twice and makes no change without telling you what it is
about to do.

## If something goes wrong

`docs/06-recovery.md` covers the realistic failures: Windows asking for a recovery key,
a blank screen after enabling Secure Boot, the firmware not offering Setup Mode, and
how to get back to a booting system from each.

## Sources

- [omarchy.org](https://omarchy.org/) — release and ISO
- [Omarchy Manual — Getting Started](https://omarchy.org/manual/getting-started/) — Secure Boot off to install, BitLocker warning, encryption default
- [Omarchy Manual — Security](https://omarchy.org/manual/security/) — signing key fingerprint
- [keys.openpgp.org](https://keys.openpgp.org/vks/v1/by-fingerprint/40DFB630FF42BCFFB047046CF0134EE680CAC571) — public key
- [basecamp/omarchy discussion #5306](https://github.com/basecamp/omarchy/discussions/5306) — Secure Boot + Windows dual boot
- [Enable Secure Boot on Omarchy](https://acrogenesis.com/enable-secure-boot-on-omarchy/) — sbctl walkthrough
