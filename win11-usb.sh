#!/bin/bash
# Linux Mint: build a Windows 11 UEFI installer and include ASUS drivers on x64.
set -euo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
unset UNZIP UNZIPOPT ZIPINFO ZIPINFOOPT
die() { echo "Error: $*" >&2; exit 1; }
usage() {
    echo "Usage: sudo bash $0 [--dry-run] [--lite | --no-drivers] [Windows.iso [whole-USB-disk]]"
    echo "No arguments: look for an ISO in Downloads, then choose a removable USB drive."
    echo "Default: include nine ASUS PRIME B840-PLUS WIFI packages on Windows 11 x64."
    echo "--lite: six core packages. --no-drivers: plain Windows installer."
    echo "--dry-run: inspect only, without downloads or USB changes."
    echo "Writing erases the entire selected USB drive after typed confirmation."
}
dry=0
drivers=full
while (( $# )); do
    case $1 in
        --help|-h) usage; exit 0 ;;
        --dry-run) dry=1 ;;
        --lite) drivers=lite ;;
        --no-drivers) drivers=none ;;
        --) shift; break ;;
        -*) usage; exit 2 ;;
        *) break ;;
    esac
    shift
done
(( $# <= 2 )) || { usage; exit 2; }
[[ $OSTYPE == linux* && $EUID == 0 ]] || die "Run with sudo on Linux Mint."
required=(sfdisk mkfs.fat wimlib-imagex rsync lsblk findmnt udevadm)
if [[ $drivers != none ]]; then required+=(unzip sha256sum); fi
missing=()
for cmd in "${required[@]}"; do
    command -v "$cmd" >/dev/null || missing+=("$cmd")
done
if [[ $drivers != none ]] && ! command -v curl >/dev/null && ! command -v wget >/dev/null; then
    missing+=(curl)
fi
if (( ${#missing[@]} )); then
    packages=(fdisk dosfstools wimtools rsync util-linux udev unzip curl ca-certificates)
    echo "Missing tools: ${missing[*]}"
    echo "Mint packages: ${packages[*]}"
    (( ! dry )) || die "First run: sudo apt install ${packages[*]}"
    read -r -p 'Install the listed packages with apt? [y/N] ' answer </dev/tty
    [[ $answer == [yY] || $answer == yes ]] || die "Cancelled. Nothing erased."
    apt-get install -y "${packages[@]}"
fi

# Enter a menu number or an exact path. Never treat a menu response as shell code.
pick_path() {
    local label=$1 entry n=0 path
    shift
    for path in "$@"; do
        (( ++n ))
        printf '  %s) %s\n' "$n" "$path" >&2
    done
    read -r -p "$label " entry </dev/tty
    n=0
    for path in "$@"; do
        (( ++n ))
        if [[ $entry == "$n" ]]; then printf '%s\n' "$path"; return; fi
    done
    printf '%s\n' "$entry"
}
iso=${1:-}
if [[ -z $iso ]]; then
    home=$(getent passwd "${SUDO_UID:-$EUID}" | cut -d: -f6)
    shopt -s nullglob nocaseglob
    choices=("$home"/Downloads/*.iso)
    if (( ${#choices[@]} == 0 )); then choices=("$PWD"/*.iso); fi
    shopt -u nullglob nocaseglob
    if (( ${#choices[@]} == 1 )); then
        iso=${choices[0]}
    else
        iso=$(pick_path 'Choose the Windows ISO number or enter its full path:' "${choices[@]}")
    fi
fi
iso=$(realpath -e -- "$iso") || die "ISO not found."
[[ -f $iso && -s $iso ]] || die "Select a Windows ISO file."
echo "Selected ISO: $iso"
disk=${2:-}
if [[ -z $disk ]]; then
    echo "Removable USB drives (device, transport, removable, size, model, serial):"
    lsblk -dpno NAME,TRAN,RM,SIZE,MODEL,SERIAL | awk '$2=="usb" && $3==1'
    mapfile -t disks < <(lsblk -dpnro NAME,TRAN,RM,RO | awk '$2=="usb" && $3==1 && $4==0 {print $1}')
    (( ${#disks[@]} )) || die 'No writable removable USB disk detected. Plug in a USB stick and retry.'
    disk=$(pick_path 'Choose the USB number or enter the whole device path:' "${disks[@]}")
fi
[[ $disk =~ ^/dev/sd[a-z]+$ && -b $disk ]] || die "Use a whole USB drive, e.g. /dev/sdb, never a partition."
seqfile=/sys/class/block/${disk##*/}/diskseq
[[ -r $seqfile ]] || die "Cannot track drive identity. Use a Linux 5.15+ kernel."
seq=$(<"$seqfile")
check_disk() {
    [[ -n $seq && $(<"$seqfile") == "$seq" ]] || die "Drive changed. Start again."
    [[ $(lsblk -dnro TYPE,TRAN,RM,RO "$disk") == 'disk usb 1 0' ]] ||
        die "Refusing anything except a writable removable USB disk."
}
check_disk
iso_dev=$(findmnt -nro MAJ:MIN -T "$iso")
check_mounts() {
    local rows dev type id target
    rows=$(lsblk -nrpo NAME,TYPE,MAJ:MIN,MOUNTPOINTS "$disk") || die "Cannot inspect disk."
    while read -r dev type id target; do
        [[ $type == disk || $type == part ]] || die "Disk has an active mapped volume."
        [[ $id != "$iso_dev" ]] || die "Move the ISO off the target drive first."
        case $target in
            '') ;;
            /media/*|/run/media/*) if [[ $1 == unmount ]]; then umount -- "$dev"; fi ;;
            *) die "$dev is in use at $target. Refusing to erase it." ;;
        esac
    done <<< "$rows"
}
check_mounts inspect

tmp=$(mktemp -d /var/tmp/win11-usb.XXXXXXXX)
src=$tmp/iso
dst=$tmp/usb
cleanup() {
    for dir in "$dst" "$src"; do
        if mountpoint -q "$dir"; then umount "$dir" || echo "Could not unmount $dir" >&2; fi
    done
    # The staging directory is separate from both mount points.
    rm -rf -- "$tmp/stage"
    rmdir "$dst" "$src" "$tmp" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
mkdir "$src" "$dst" "$tmp/stage"
mount -t udf,iso9660 -o loop,ro,nosuid,nodev,noexec "$iso" "$src"
[[ -s $src/efi/boot/bootx64.efi || -s $src/efi/boot/bootaa64.efi ]] || die "No Windows UEFI bootloader."
[[ -s $src/sources/boot.wim && -s $src/setup.exe ]] || die "Missing Windows Setup files."
if [[ ! -s $src/efi/boot/bootx64.efi ]]; then
    drivers=none
    echo "ARM64 installer detected. Skipping the x64 motherboard packages."
fi
wimlib-imagex info "$src/sources/boot.wim" >/dev/null || die "Invalid Windows boot image."
image=sources/install.wim
[[ -s $src/$image ]] || image=sources/install.esd
[[ -s $src/$image ]] || die "No install.wim or install.esd."
wimlib-imagex info "$src/$image" >/dev/null || die "Invalid Windows install image."
large=$(find "$src" -type f -size +4294967295c ! -path "$src/sources/install.wim" -print -quit)
[[ -z $large ]] || die "Too large for FAT32: ${large#"$src"/}. Use a Microsoft ISO with install.wim."
split=0
if (( $(stat -c %s "$src/$image") > 4294967295 )); then split=1; fi
# Keep vendor executables and RAID manual. Let Setup discover Wi-Fi and Ethernet.
board=ASUS-B840-PLUS-WIFI
# shellcheck disable=SC2016
auto='$WinPEDriver$'
stage=$tmp/stage
bundle=$stage/bundle
out=$bundle/Drivers/$board
network=$bundle/$auto/$board
prepare_drivers() {
    local name hash url file
    mkdir -p "$out" "$network/WiFi" "$network/LAN"
    cat > "$out/packages.txt" <<'CORE'
RAID e192c02366f9c935543eff2f7c210f7422559ffc30621b2fb0b698803a7fb713 https://dlcdnets.asus.com/pub/ASUS/mb/05SATA/DRV_RAID_AMD_RAID_Driver_SZ_TSD_W11_64_V933245_20251128R.zip
WiFi da92dbb9097b6eb273c633de4c63382311a06eb71549920bc22d36a7d946d616 https://dlcdnets.asus.com/pub/ASUS/mb/08WIRELESS/DRV_WiFi_MediaTek_SZ-TSD_W11_64_V3601425_20260804R.zip
LAN e10d2cea0405574299e80cb5e11e9fe6f7170c047688af19637c7d2802cdc480 https://dlcdnets.asus.com/pub/ASUS/mb/04LAN/DRV_LAN_Realtek_8125_SZ-TSD_W11_64_V11253150603_20261218R.zip
Chipset 77a2aeebd3e1a99ea0b065108dcd6b8f5de20922fed31217520bb6500801ace9 https://dlcdnets.asus.com/pub/ASUS/mb/03CHIPSET/DRV_Chipset_AMD_AM5_SZ-TSD_W11_64_V809102141_20261211R.zip
Bluetooth 6541e08dbfe2884723a79a81c154cd1a21a4d12e28551e6322406e8cd4758001 https://dlcdnets.asus.com/pub/ASUS/mb/02BT/DRV_Bluetooth_MTK_SZ-TSD_W11_64_V111470610_20260804R.zip
USB-C dfb13e762a173dd4701212dcdabe6eb93736bee42eabad72f46e14d0fa49df35 https://dlcdnets.asus.com/pub/ASUS/mb/SocketAM5/M6852/ITE_UCM_DRIVER_V1.3.8.17__WIN10_WIN11_64-bit.zip
CORE
    if [[ $drivers == full ]]; then
        cat >> "$out/packages.txt" <<'EXTRA'
Audio b1eb9f6b41bab718ee3020b35e2b4b6e6e918706c040ad89d9037354d36de24b https://dlcdnets.asus.com/pub/ASUS/MB/01AUDIO/DRV_Audio_RTK_SZ_RTK_W11_64_V6098881_20251024R.zip
NPU dd212af56df025cf70cb58c944e8e7b95dcefdfc1c28f5b64078b0609ca5603f https://dlcdnets.asus.com/pub/ASUS/mb/15NPU/DRV_Chipset_AMD_NPU_SZ-TSD_W11_64_V320203242_20250225R.zip
Graphics e3d00606662af5939f83fc89c41a0061d1766b4f97b298ff8ca6ed6e98ba04e4 https://dlcdnets.asus.com/pub/ASUS/mb/07VGA/DRV_VGA_AMD_AM5_SZ-TSD_W11_64_V20261123_20261211R.zip
EXTRA
    fi
    while read -r name hash url; do
        echo "Downloading and checking $name from ASUS ..."
        if command -v curl >/dev/null; then
            curl -q -fL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 25 \
                --speed-limit 1024 --speed-time 90 --progress-bar -o "$stage/driver.zip" "$url" ||
                die "Download failed for $name. Nothing erased."
        else
            wget --https-only --timeout=90 --tries=3 -nv -O "$stage/driver.zip" "$url" ||
                die "Download failed for $name. Nothing erased."
        fi
        printf '%s  %s\n' "$hash" "$stage/driver.zip" | sha256sum -c - >/dev/null ||
            die "$name checksum failed. Nothing erased."
        unzip -oq "$stage/driver.zip" -d "$out/$name" || die "Cannot unpack $name. Nothing erased."
        rm -f -- "$stage/driver.zip"
    done < "$out/packages.txt"
    files=(RAID/rcbottom/rcbottom.inf RAID/rcraid/rcraid.inf RAID/rccfg/rccfg.inf
           WiFi/mtkwl6ex.inf LAN/WIN11/64/rt25cx21x64.inf Bluetooth/BT/mtkbtfilter.inf
           Chipset/Chipset/AMD_Chipset_Software.exe USB-C/ITEUcmCxClient.inf)
    if [[ $drivers == full ]]; then
        files+=(Audio/Win64/HDXASUS.inf Graphics/AMD-Adrenalin-Software.exe NPU/Drivers/kipudrv.inf)
    fi
    for file in "${files[@]}"; do
        [[ -s $out/$file ]] || die "Missing $file. Nothing erased."
    done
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
Audio, Graphics and NPU are for use after installation on compatible hardware
when supplied in the full package. Install only what matches your PC.
NOTES
    (cd "$bundle" && find . -type f -exec sha256sum {} +) > "$stage/driver-files.sha256"
}
bytes=$(du -sb "$src" | cut -f1)
capacity=$(blockdev --getsize64 "$disk")
reserve=$((160*1024*1024))
case $drivers in
    full) count=9; usb_mib=2050; work_mib=3600 ;;
    lite) count=6; usb_mib=180; work_mib=320 ;;
    none) count=0; usb_mib=0; work_mib=0 ;;
esac
(( capacity >= bytes + reserve + usb_mib*1024*1024 )) ||
    die "USB too small. Use a 16 GB or larger stick, or try --lite."
printf '\nISO: %s\n' "$iso"
lsblk -po NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS "$disk"
echo "Plan: erase $disk, create an active FAT32 partition and copy Windows Setup."
if (( split )); then echo "Split install.wim into FAT32-compatible .swm files."; fi
if (( count )); then
    echo "Include $count ASUS PRIME B840-PLUS WIFI driver packages ($drivers)."
    free=$(df -Pm "$stage" | awk 'END {print $4}')
    (( free >= work_mib )) || die "Need $work_mib MiB free in /var/tmp. Free some space or use --lite."
fi
if (( dry )); then echo "Dry run complete. No downloads or USB changes."; exit 0; fi
if (( count )); then
    echo "Checking drivers before formatting. The USB has not been changed."
    prepare_drivers
    extra=$(du -sb "$bundle" | cut -f1)
    (( capacity >= bytes + extra + reserve )) || die 'Insufficient USB space. Nothing erased.'
    echo "All $count driver packages are ready."
fi
check_disk
check_mounts inspect
lsblk -dpo NAME,SIZE,MODEL,SERIAL "$disk"
read -r -p "ALL DATA ON $disk WILL BE LOST. Type ERASE $disk to continue: " answer </dev/tty
[[ $answer == "ERASE $disk" ]] || die "Cancelled. Nothing erased."
check_disk
check_mounts unmount
mounts=$(lsblk -nro MOUNTPOINTS "$disk")
[[ -z $mounts ]] || die "Drive still in use."
check_disk
# Use an ordinary FAT32 LBA partition so Windows Setup can mount its own media.
printf 'label: dos\ntype=c, bootable\n' | sfdisk --lock=yes --wipe always --wipe-partitions always "$disk"
udevadm settle
part=${disk}1
check_disk
[[ -b $part && $(lsblk -dnro PKNAME "$part") == "${disk##*/}" ]] || die "Partition was not created."
[[ $(lsblk -dnro PARTTYPE "$part") == 0x[cC] || $(lsblk -dnro PARTTYPE "$part") == 0x0[cC] ]] ||
    die "Expected a FAT32 LBA data partition. Check the USB before retrying."
mkfs.fat -F 32 -n WIN11 "$part"
udevadm settle
check_disk
mount -t vfat -o nodev,nosuid,noexec "$part" "$dst"
opts=(-r --info=progress2)
if (( split )); then opts+=(--exclude="/$image"); fi
rsync "${opts[@]}" "$src/" "$dst/"
if (( split )); then
    wimlib-imagex split "$src/$image" "$dst/sources/install.swm" 3800
    [[ -s $dst/sources/install.swm && -s $dst/sources/install2.swm ]] || die "Incomplete split image."
fi
if (( count )); then
    echo "Adding the ASUS driver folders to the USB ..."
    rsync -r --info=progress2 "$bundle/" "$dst/"
fi
sync -f "$dst"
echo "Verifying Windows Setup and driver files on the USB ..."
check_disk
if (( count )); then
    (cd "$dst" && sha256sum -c --quiet "$stage/driver-files.sha256") || die "Driver copy verification failed."
fi
verify=(-rnic)
if (( split )); then
    verify+=(--exclude="/$image")
    wimlib-imagex info "$dst/sources/install.swm" > "$stage/split-info"
    parts=$(awk '/^Part Number:/ {split($NF, p, "/"); print p[2]; exit}' "$stage/split-info")
    if [[ ! $parts =~ ^[0-9]+$ ]] || (( parts < 2 )); then die "Cannot confirm split image count."; fi
    for (( n=2; n<=parts; n++ )); do
        [[ -s $dst/sources/install$n.swm ]] || die "Missing install$n.swm."
    done
fi
rsync "${verify[@]}" "$src/" "$dst/" > "$stage/differences"
[[ ! -s $stage/differences ]] || die "Windows files differ from the ISO. Do not use this stick."
umount "$dst"
if (( count )); then echo "Verified $count packages in Drivers/$board and network files in $auto."; fi
echo "Done. Remove the USB and select it in the target PC's UEFI boot menu to start Windows Setup."
