# Windows 11 USB for Linux Mint

Create a bootable UEFI installer with all nine **ASUS PRIME B840-PLUS WIFI** driver packages in one run. No separate driver command is necessary.

## Create a new USB on Mint

**The selected USB will be erased.** Back it up first. Use a removable 16 GB or larger stick. Keep your [Windows 11 x64 ISO](https://www.microsoft.com/software-download/windows11) in Downloads on the computer. Allow 4 GB of free local space for staging and about 1.7 GB of internet downloads.

Paste this into a Linux Mint terminal. You can run it even if your terminal is currently in the USB folder.

```bash
cd "$HOME/Downloads" && wget -nv -O win11-rebuild.sh 'https://raw.githubusercontent.com/luisg707/win11-usb/main/win11-usb.sh?b840=9' && sudo bash win11-rebuild.sh
```

1. If a tool is missing, the script offers to install its Mint package. If there are multiple ISOs, enter the number beside your Windows ISO.
2. Choose the USB by number. Check its size, model and serial. The script downloads, verifies and extracts the drivers before it asks to erase anything.
3. Type the exact confirmation shown for the USB you selected. A different answer cancels. Wait for **Done** before unplugging.
4. Boot the PC from the UEFI USB entry. The drivers are already on the stick.

The USB uses one active MBR FAT32 data partition. A large `install.wim` is [split into Windows Setup-compatible files](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/install-windows-from-a-usb-flash-drive?view=windows-11) with [wimlib](https://wimlib.net/man1/wimsplit.html). The script compares the copied Windows files against the ISO, checks that all split parts are present and verifies every driver file by SHA-256. Windows Setup still asks where to install Windows.

## What gets copied

The USB contains `Drivers/ASUS-B840-PLUS-WIFI` with extracted packages from [ASUS](https://www.asus.com/motherboards-components/motherboards/prime/prime-b840-plus-wifi/helpdesk_download?model2Name=PRIME-B840-PLUS-WIFI). The USB root also has `$WinPEDriver$` with the network drivers for [Windows Setup to discover](https://learn.microsoft.com/en-us/troubleshoot/windows-client/setup-upgrade-and-drivers/limitations-dollar-sign-winpedriver-dollar-sign).

| Folder | When to use it |
| --- | --- |
| WiFi and LAN | If Windows asks for networking, browse to `WiFi` or `LAN/WIN11/64`. |
| RAID | Only at the disk picker for a configured AMD RAID array. Use `rcbottom`, then `rcraid`, then `rccfg`. Leave BIOS storage mode unchanged. |
| Chipset, Bluetooth and USB-C | Install as needed after Windows starts. USB-C is an ITE connector manager. |
| Audio, Graphics and NPU | Realtek audio, AMD graphics and the AMD neural processor for compatible systems. These extra packages are for after Windows installation. |

A driver prompt **before language selection** can mean Setup lost access to its own files. The old EFI-only layout reproduced this in testing. Rebuild with the command above. If it persists, try a different USB stick or a rear motherboard USB port and a fresh Microsoft ISO. Wi-Fi drivers do not fix missing installation media.

## Other options

After downloading the script, run `sudo bash win11-rebuild.sh` with any of these options.

| Option | Effect |
| --- | --- |
| `--dry-run` | Check the ISO, USB and capacity without downloading packages or writing the drive. |
| `--lite` | Include the six core packages and skip audio, graphics and NPU. About 109 MB of downloads. |
| `--no-drivers` | Make a generic installer without ASUS packages. ARM64 ISOs skip these x64 drivers automatically. |

You can supply a path explicitly, for example `sudo bash win11-rebuild.sh "$HOME/Downloads/Windows 11.iso"`. The optional final argument is a whole USB device. Confirmation is always required to write. The script requires a modern Mint kernel that exposes disk sequence numbers and accepts only writable removable USB disks. It rejects system mounts, active mappings and the disk containing the ISO.

For an existing working installer, [add the six core packages without formatting](Drivers/ASUS-B840-PLUS-WIFI/).
