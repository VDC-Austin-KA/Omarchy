# 1. Pre-flight on Windows

Goal: make it impossible for this install to lock you out of Windows, and know exactly
which drive Omarchy is allowed to erase.

Run the checker first:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\Check-Preflight.ps1
```

Run it from an **elevated** PowerShell (right-click → Run as administrator), or it can't
read BitLocker state or disk serials.

---

## 1.1 BitLocker — do this before touching the BIOS

This is the step people skip and regret.

BitLocker seals its encryption key to the TPM, and the seal covers your **Secure Boot
configuration**. This process changes Secure Boot state twice: off to install, then on
again with your own enrolled keys. Each change breaks the seal, and Windows responds by
demanding a 48-character recovery key at boot. Without that key the data is gone.
Omarchy's own dual-boot guidance says to turn BitLocker off first.

**Save the recovery key somewhere off this machine** — phone photo, another computer,
paper. Not on the drive you're about to change.

```powershell
# See the recovery key for every protected volume
Get-BitLockerVolume | ForEach-Object {
    $mp = $_.MountPoint
    $_.KeyProtector |
      Where-Object KeyProtectorType -eq 'RecoveryPassword' |
      Select-Object @{n='Volume';e={$mp}}, KeyProtectorId, RecoveryPassword
}
```

Also grab it from your Microsoft account at
<https://account.microsoft.com/devices/recoverykey> as a second copy.

Then suspend protection. `-RebootCount 0` keeps it suspended until you explicitly resume,
which is what you want across several reboots and BIOS changes:

```powershell
Get-BitLockerVolume | Where-Object ProtectionStatus -eq 'On' | ForEach-Object {
    Suspend-BitLocker -MountPoint $_.MountPoint -RebootCount 0
}
```

Verify it took:

```powershell
Get-BitLockerVolume | Select-Object MountPoint, ProtectionStatus, EncryptionPercentage
```

`ProtectionStatus` must read `Off` for every volume before you continue.

> **Windows Home:** you won't have the BitLocker cmdlets. Check
> **Settings → Privacy & security → Device encryption**. If it's On, turn it off and let
> it finish decrypting before continuing. Decryption can take a while.

You'll turn BitLocker back on in [step 5](05-boot-order.md), once the Secure Boot state
is final.

## 1.2 Identify the spare drive

The Omarchy installer shows Linux device names — `/dev/nvme0n1`, `/dev/sda` — which tell
you nothing about which physical drive is which. Windows disk numbers do **not** reliably
map to Linux names. Match on **model + size**, and write them down now:

```powershell
Get-Disk | Select-Object Number, FriendlyName,
    @{n='SizeGB';e={[Math]::Round($_.Size/1GB,1)}},
    SerialNumber, PartitionStyle, BusType, IsBoot
```

Record, for the drive you intend to erase:

- Model / FriendlyName: ____________________
- Size in GB: ____________________
- Serial: ____________________

And note your **Windows** drive's model and size too, so you can recognise the one you
must *not* touch.

If both drives are the same model and capacity, that's genuinely risky. Physically
unplug the Windows drive during installation. It's five minutes of work against an
unrecoverable mistake.

## 1.3 The USB stick

The ISO is 5.84 GiB, so you need **8 GB or more**. Flashing erases the stick completely —
copy anything you want off it now.

## 1.4 Confirm UEFI, not legacy BIOS

```powershell
$env:firmware_type    # must say UEFI
```

If it says `Legacy`, stop. Secure Boot requires UEFI, and a legacy-mode Windows install
means converting it (`mbr2gpt`) or reinstalling — outside the scope of this guide.

---

## Checklist

- [ ] BitLocker recovery key saved **off this machine**
- [ ] BitLocker suspended (`ProtectionStatus: Off`) on every volume
- [ ] Spare drive model + size + serial written down
- [ ] Windows drive model + size written down
- [ ] USB ≥ 8 GB, contents backed up
- [ ] Firmware mode is UEFI

Next: [2. Create the USB](02-create-usb.md)
