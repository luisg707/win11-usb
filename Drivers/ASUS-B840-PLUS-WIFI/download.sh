#!/usr/bin/env bash
# Run in the root of a mounted Windows 11 x64 installer on Linux Mint.
# Downloads only. No formatting, partition changes, or Windows programs run here.
set -euo pipefail
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
board=ASUS-B840-PLUS-WIFI
# Windows Setup uses literal dollar signs in this directory name.
# shellcheck disable=SC2016
auto='$WinPEDriver$'
mode=usb
case ${1:-} in
    --pack) mode=pack; shift ;;
    --check) mode=check; shift ;;
    -h|--help) echo 'Usage: bash download.sh [--check | --pack] [directory]'; exit 0 ;;
esac
(( $# <= 1 )) || die 'Supply just the mounted USB directory.'
cd -- "${1:-.}" || die 'Cannot open that directory.'
printf 'Destination: %s\n' "$PWD"
if [[ $mode != pack ]]; then
    [[ -s setup.exe && -s sources/boot.wim && -s efi/boot/bootx64.efi ]] ||
        die 'Run from the USB root, the directory with setup.exe, sources and efi.'
    [[ -s sources/install.wim || -s sources/install.esd || -s sources/install.swm ]] ||
        die 'Windows install image missing. Rebuild the USB first.'
    device=$(findmnt -nro SOURCE -T . 2>/dev/null || true)
    if [[ -b $device ]]; then
        parttype=$(lsblk -dnro PARTTYPE "$device" || true)
        printf 'Installer: %s  Partition type: %s\n' "$device" "${parttype:-unknown}"
        case ${parttype,,} in
            c12a7328-f81f-11d2-ba4b-00a0c93ec93b|0xef)
                echo 'WARNING: This installer is on a hidden EFI system partition.' >&2
                echo 'If Setup asks for a driver BEFORE language selection, rebuild with the current win11-usb.sh.' >&2
                echo 'Adding drivers cannot make a hidden installer volume visible.' >&2
                if [[ $mode == check ]]; then exit 2; fi ;;
            0xc|0x0c|0xb|0x0b) echo 'FAT32 data partition detected.' ;;
            *) echo 'Layout differs from the tested MBR FAT32 installer.' ;;
        esac
    fi
    if [[ $mode == check ]]; then echo 'Setup files found. No changes made.'; exit 0; fi
fi
[[ -w . ]] || die 'This directory is read-only. Open the writable USB, not the mounted ISO.'
for tool in unzip sha256sum; do
    command -v "$tool" >/dev/null || die 'On Mint run: sudo apt install wget unzip coreutils'
done
if ! command -v wget >/dev/null && ! command -v curl >/dev/null; then
    die 'On Mint run: sudo apt install wget unzip'
fi
for parent in Drivers "$auto"; do
    [[ ! -L $parent && ! -L $parent/$board ]] || die "Unexpected link under $parent."
    [[ ! -e $parent/$board ]] || die "$parent/$board already exists. No files overwritten."
done
free=$(df -Pk . | awk 'END {print $4}')
(( free >= 220 * 1024 )) || die 'Leave at least 220 MiB free on the USB.'
tmp=$(mktemp -d /tmp/b840-drivers.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
trap 'exit 130' INT TERM HUP
out=$tmp/Drivers/$board
network=$tmp/$auto/$board
mkdir -p "$out" "$network/WiFi" "$network/LAN"
cat > "$out/packages.txt" <<'PACKAGES'
RAID e192c02366f9c935543eff2f7c210f7422559ffc30621b2fb0b698803a7fb713 https://dlcdnets.asus.com/pub/ASUS/mb/05SATA/DRV_RAID_AMD_RAID_Driver_SZ_TSD_W11_64_V933245_20251128R.zip
WiFi da92dbb9097b6eb273c633de4c63382311a06eb71549920bc22d36a7d946d616 https://dlcdnets.asus.com/pub/ASUS/mb/08WIRELESS/DRV_WiFi_MediaTek_SZ-TSD_W11_64_V3601425_20260804R.zip
LAN e10d2cea0405574299e80cb5e11e9fe6f7170c047688af19637c7d2802cdc480 https://dlcdnets.asus.com/pub/ASUS/mb/04LAN/DRV_LAN_Realtek_8125_SZ-TSD_W11_64_V11253150603_20261218R.zip
Chipset 77a2aeebd3e1a99ea0b065108dcd6b8f5de20922fed31217520bb6500801ace9 https://dlcdnets.asus.com/pub/ASUS/mb/03CHIPSET/DRV_Chipset_AMD_AM5_SZ-TSD_W11_64_V809102141_20261211R.zip
Bluetooth 6541e08dbfe2884723a79a81c154cd1a21a4d12e28551e6322406e8cd4758001 https://dlcdnets.asus.com/pub/ASUS/mb/02BT/DRV_Bluetooth_MTK_SZ-TSD_W11_64_V111470610_20260804R.zip
USB-C dfb13e762a173dd4701212dcdabe6eb93736bee42eabad72f46e14d0fa49df35 https://dlcdnets.asus.com/pub/ASUS/mb/SocketAM5/M6852/ITE_UCM_DRIVER_V1.3.8.17__WIN10_WIN11_64-bit.zip
PACKAGES
while read -r name hash url; do
    echo "Downloading $name from ASUS ..."
    if command -v wget >/dev/null; then
        wget --https-only --timeout=35 --tries=3 -nv -O "$tmp/driver.zip" "$url" || die "ASUS download failed for $name."
    else
        curl -q -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 20 -o "$tmp/driver.zip" "$url" || die "ASUS download failed for $name."
    fi
    printf '%s  %s\n' "$hash" "$tmp/driver.zip" | sha256sum -c - >/dev/null || die "$name checksum failed. No USB files changed."
    unzip -q "$tmp/driver.zip" -d "$out/$name"
done < "$out/packages.txt"
for file in RAID/rcbottom/rcbottom.inf RAID/rcraid/rcraid.inf RAID/rccfg/rccfg.inf \
    WiFi/mtkwl6ex.inf LAN/WIN11/64/rt25cx21x64.inf Bluetooth/BT/mtkbtfilter.inf \
    Chipset/Chipset/AMD_Chipset_Software.exe USB-C/ITEUcmCxClient.inf; do
    [[ -s $out/$file ]] || die "Missing driver file: $file"
done
# Setup can discover network drivers here. Keep RAID opt-in for configured arrays.
cp "$out"/WiFi/*.{inf,sys,cat,dll,bin,dat} "$network/WiFi/"
cp "$out"/LAN/WIN11/64/*.{inf,sys,cat} "$network/LAN/"
cat > "$out/READ-ME.txt" <<'NOTES'
ASUS PRIME B840-PLUS WIFI | Windows 11 x64
Before language selection, a missing media driver prompt can mean Windows
cannot see the installer itself. Rebuild an old GPT/EFI-only USB with the
current script at https://github.com/luisg707/win11-usb and retry.

Network setup: choose Install driver and browse to WiFi (mtkwl6ex.inf)
or LAN\WIN11\64 for Ethernet. Keep all files in each folder together.
Only for an existing AMD RAID array at the disk picker, use Load driver
with RAID\rcbottom, then RAID\rcraid, then RAID\rccfg, in that order.
Leave BIOS storage mode unchanged. Do not force incompatible drivers.
After Windows boots, use Chipset\AsusSetup.exe and install any other
needed devices. USB-C is the ITE connector manager, not a disk driver.
NOTES
echo 'Copying and checking driver files ...'
for parent in Drivers "$auto"; do
    mkdir -p "$parent"
    mkdir "$parent/$board"
    cp -R "$tmp/$parent/$board/." "$parent/$board/"
done
(cd "$tmp" && find Drivers "$auto" -type f -exec sha256sum {} +) | sha256sum -c - >/dev/null
sync
echo "Done. See Drivers/$board and $auto/$board. Safely eject the USB before unplugging it."
