# ASUS PRIME B840-PLUS WIFI drivers for Windows 11 x64

## Rebuild the USB with all nine drivers

Put your Windows 11 x64 ISO in the Downloads folder on Linux Mint and plug in a 16 GB or larger USB stick. **The rebuild erases the selected USB after confirmation.** Back it up first.

```bash
cd "$HOME/Downloads" && wget -nv -O win11-rebuild.sh 'https://raw.githubusercontent.com/luisg707/win11-usb/main/win11-usb.sh?b840=9' && sudo bash win11-rebuild.sh
```

Choose the ISO if prompted, check the USB model and capacity, then type the exact confirmation shown. Wait for **Done**. The [full instructions](../../README.md#create-a-new-usb-on-mint) explain each step. You can skip the command below after a rebuild.

## Add six core drivers to an existing USB without formatting

On Linux Mint, open the mounted Windows USB in your file manager. In the folder containing `setup.exe` and `sources`, choose **Open in Terminal**. Run the following command without sudo.

```bash
wget -nv -O b840-drivers.sh https://raw.githubusercontent.com/luisg707/win11-usb/main/Drivers/ASUS-B840-PLUS-WIFI/download.sh && bash b840-drivers.sh
```

If needed, first run `sudo apt install wget unzip`. Allow 220 MiB on the USB and 300 MiB in /tmp. The script downloads the six packages directly from [ASUS support](https://www.asus.com/motherboards-components/motherboards/prime/prime-b840-plus-wifi/helpdesk_download?model2Name=PRIME-B840-PLUS-WIFI), verifies each SHA-256 before extraction and checks the copied files. It creates no partitions, runs no vendor installers and refuses to overwrite an existing driver folder. Eject the USB when the script finishes.

- `bash b840-drivers.sh --check` checks the installer layout and file presence without writing.
- `bash b840-drivers.sh --pack /path/to/empty-folder` prepares both folders for offline copying to the USB root.

## Which driver should I use?

- **Before language selection** — An early missing media driver prompt can mean Setup lost access to its own files. If the script flags a GPT EFI system partition, back up your USB and [rebuild using the corrected MBR FAT32 script](../../README.md#create-a-new-usb-on-mint). Boot from a rear motherboard USB port. Adding drivers cannot expose a hidden installer. Leave the BIOS storage mode unchanged.
- **At the disk picker** — Only for an existing AMD RAID array, use **Load driver** and browse under `Drivers/ASUS-B840-PLUS-WIFI/RAID`. Load `rcbottom`, then `rcraid`, then `rccfg` as described in the [AMD installation guide](https://docs.amd.com/api/khub/documents/Zy_ez138iRvYDQQqWYA0ug/content#page=16). Do not force these drivers on a normal NVMe drive.
- **At the network screen** — Select **Install driver** and browse to `Drivers/ASUS-B840-PLUS-WIFI/WiFi` or `LAN/WIN11/64`. The root `$WinPEDriver$` folder contains a second copy of the network driver files for [Windows Setup discovery](https://learn.microsoft.com/en-us/troubleshoot/windows-client/setup-upgrade-and-drivers/limitations-dollar-sign-winpedriver-dollar-sign). Automatic detection depends on the hardware.
- **After installation** — Use `Chipset/AsusSetup.exe` and install other packages if needed. The USB-C package is a connector manager.

## Direct ASUS downloads

- [AMD AM5 RAID 9.3.3.245](https://dlcdnets.asus.com/pub/ASUS/mb/05SATA/DRV_RAID_AMD_RAID_Driver_SZ_TSD_W11_64_V933245_20251128R.zip)
- [MediaTek MT7922 Wi-Fi 3.6.0.1425](https://dlcdnets.asus.com/pub/ASUS/mb/08WIRELESS/DRV_WiFi_MediaTek_SZ-TSD_W11_64_V3601425_20260804R.zip)
- [Realtek RTL8125 Ethernet 1125.31.50.603](https://dlcdnets.asus.com/pub/ASUS/mb/04LAN/DRV_LAN_Realtek_8125_SZ-TSD_W11_64_V11253150603_20261218R.zip)
- [AMD AM5 chipset 8.09.10.2141](https://dlcdnets.asus.com/pub/ASUS/mb/03CHIPSET/DRV_Chipset_AMD_AM5_SZ-TSD_W11_64_V809102141_20261211R.zip)
- [MediaTek MT7922 Bluetooth 1.1147.0.610](https://dlcdnets.asus.com/pub/ASUS/mb/02BT/DRV_Bluetooth_MTK_SZ-TSD_W11_64_V111470610_20260804R.zip)
- [ITE USB-C connector manager 1.3.8.17](https://dlcdnets.asus.com/pub/ASUS/mb/SocketAM5/M6852/ITE_UCM_DRIVER_V1.3.8.17__WIN10_WIN11_64-bit.zip)

The script pins the SHA-256 values published by ASUS for the first five packages. ASUS did not list a hash for the USB-C package, so its pin is the SHA-256 of the downloaded ASUS archive. Driver binaries stay on ASUS servers until you run the script.

## Additional packages in the full rebuild

- [Realtek audio 6.0.9888.1](https://dlcdnets.asus.com/pub/ASUS/MB/01AUDIO/DRV_Audio_RTK_SZ_RTK_W11_64_V6098881_20251024R.zip)
- [AMD NPU 32.0.203.242](https://dlcdnets.asus.com/pub/ASUS/mb/15NPU/DRV_Chipset_AMD_NPU_SZ-TSD_W11_64_V320203242_20250225R.zip)
- [AMD graphics 2026.11.23](https://dlcdnets.asus.com/pub/ASUS/mb/07VGA/DRV_VGA_AMD_AM5_SZ-TSD_W11_64_V20261123_20261211R.zip)

These packages also use the SHA-256 values published by ASUS. They are copied for use after Windows installation on compatible hardware.
