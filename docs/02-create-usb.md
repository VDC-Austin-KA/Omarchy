# 2. Download, verify, and flash the USB

## 2.1 Download and verify

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Get-OmarchyIso.ps1 -OutDir D:\iso
```

The script downloads `omarchy-4.0.0.iso` (5.84 GiB, resumable) and verifies it two ways:

| Check | Proves | Authoritative? |
| --- | --- | --- |
| PGP detached signature | Omarchy actually signed this file | **Yes** |
| SHA-256 vs pinned value | Bit-for-bit match with what this repo recorded | No — integrity only |

Upstream publishes **no** `.sha256` file. It publishes a PGP signature at
`<iso-url>.sig`. The SHA-256 in this repo was computed from a download whose signature
was verified — useful as a cross-check, but it isn't independent proof of authenticity.
The signature is.

### Install gpg for the real check

Signature verification needs gpg. If it's missing:

```powershell
winget install --id GnuPG.Gpg4win -e
```

Then re-verify without re-downloading:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Get-OmarchyIso.ps1 -OutDir D:\iso -SkipDownload
```

A good result looks like:

```
  [OK]   PGP signature valid, signed by 40DFB630FF42BCFFB047046CF0134EE680CAC571
  [OK]   This ISO genuinely came from Omarchy <pkgs@omarchy.org>.
  [OK]   SHA-256 matches the pinned value.

  VERIFIED - signature and hash both good. Safe to flash.
```

If the signature check **fails**, delete the file and download again. Do not flash it.

### Verifying by hand

```powershell
# Fetch key and signature
curl.exe -o omarchy-key.asc "https://keys.openpgp.org/vks/v1/by-fingerprint/40DFB630FF42BCFFB047046CF0134EE680CAC571"
curl.exe -o omarchy-4.0.0.iso.sig "https://iso.omarchy.org/omarchy-4.0.0.iso.sig"

gpg --import omarchy-key.asc
gpg --verify omarchy-4.0.0.iso.sig omarchy-4.0.0.iso

# Integrity cross-check
(Get-FileHash omarchy-4.0.0.iso -Algorithm SHA256).Hash
# expect 9224FAB3720560F771969A99A499E5F7E0F8E2D6A0681D872D52F05FB5003DA4
```

`gpg --verify` must print `Good signature from "Omarchy <pkgs@omarchy.org>"`.

> You'll also see `WARNING: This key is not certified with a trusted signature`. That is
> **normal and expected**. It means you haven't personally signed the key — not that the
> signature is bad. What matters is `Good signature` plus the fingerprint matching
> `40DFB630FF42BCFFB047046CF0134EE680CAC571`.

## 2.2 Flash with Rufus

Use [Rufus](https://rufus.ie/) — download the portable build, no install needed.
balenaEtcher also works; Rufus gives clearer control over the write mode.

1. **Plug in the USB stick.** Close any Explorer windows showing it.
2. Launch Rufus **as administrator**.
3. **Device** — select your USB stick. Check the size against what you recorded in step 1.
   Rufus hides internal drives by default; if you see anything that looks like a system
   disk, stop and re-check.
4. **Boot selection** — `SELECT`, choose `omarchy-4.0.0.iso`.
5. **Partition scheme** — `GPT`. **Target system** — `UEFI (non CSM)`.
6. Click **START**.
7. Rufus asks: *ISOHybrid image detected — write in ISO Image mode or DD Image mode?*
   → **Choose `Write in DD Image mode`.**

   This matters. The Omarchy ISO is an Arch-style isohybrid. ISO Image mode repacks the
   files and frequently produces a stick that won't boot, or that drops into an emergency
   shell because the loader can't find its squashfs. DD mode writes the image byte for
   byte.
8. Confirm the destruction warning. Wait — roughly 5–15 minutes depending on the stick.
9. Wait for **READY**, then eject safely.

### After flashing

Windows will likely pop up **"You need to format the disk in drive X: before you can use
it."** — **click Cancel.** Nothing is wrong. The stick now carries Linux filesystems that
Windows can't read. That message is expected and is not a sign of a failed write.

Windows may also show the stick as much smaller than its real capacity, for the same
reason.

---

## Checklist

- [ ] `gpg --verify` printed `Good signature`, fingerprint matched
- [ ] SHA-256 matched
- [ ] Flashed with Rufus in **DD Image mode**, GPT / UEFI (non CSM)
- [ ] Clicked **Cancel** on the "format the disk" prompt

Next: [3. Install Omarchy](03-install-omarchy.md)
