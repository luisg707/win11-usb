# Windows 11 USB for Linux Mint

Create a bootable **UEFI Windows Setup** USB from a [Microsoft Windows 11 ISO](https://www.microsoft.com/software-download/windows11). Boot the target PC from the stick to install Windows. This script does not install Windows onto your Mint computer or create a portable Windows desktop.

**Back up your USB first. The entire selected drive will be erased.** A 16 GB or larger removable USB stick is recommended. Keep the ISO on a different drive.

## Run on Mint

Download the [Bash script](https://raw.githubusercontent.com/luisg707/win11-usb/refs/heads/main/win11-usb.sh) or run these commands. Change the ISO filename to match yours.

```bash
sudo apt update
sudo apt install curl fdisk dosfstools wimtools rsync util-linux udev
curl -fL https://raw.githubusercontent.com/luisg707/win11-usb/refs/heads/main/win11-usb.sh -o win11-usb.sh
sudo bash win11-usb.sh "$HOME/Downloads/Win11.iso"
```

1. Enter the whole USB device shown in the list, such as `/dev/sdb`. Check the size, model and serial. Never guess the device name.
2. Type the exact confirmation shown, such as `ERASE /dev/sdb`. Anything else cancels. Close open USB files first.
3. Wait for **Done** before unplugging. On the target PC, open its boot menu (often F12, F9 or Esc), select the UEFI USB entry, and follow Windows Setup.

To check the ISO and drive without changing the USB, use `sudo bash win11-usb.sh --dry-run "$HOME/Downloads/Win11.iso"`. You can also pass the whole device as the last argument. This never skips confirmation for a write.

## Compatibility

- Use a standard Windows 11 x64 or ARM64 ISO matching the target PC and a modern Mint kernel (5.15 or later). The script accepts writable USB disks marked removable by Linux. It rejects partitions, fixed disks and active mapped volumes. It only auto-unmounts ordinary desktop mounts under `/media` or `/run/media` after confirmation.
- It creates one active MBR partition (FAT32 LBA), formats it as FAT32 and copies the installer. Large `sources/install.wim` files are [split into Windows Setup-compatible .swm parts](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/install-windows-from-a-usb-flash-drive?view=windows-11) with [wimlib](https://wimlib.net/man1/wimsplit.html). An `install.esd` that fits FAT32 is copied as is. Other oversized files cause the script to stop before erasing.
- If no drive appears, check `lsblk -o PATH,TRAN,RM,SIZE,MODEL,MOUNTPOINTS`. Use a USB flash drive with `TRAN=usb` and `RM=1`. Do not disconnect or swap drives while the script is running.
