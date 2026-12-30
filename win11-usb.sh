#!/bin/bash
# Build a Windows 11 UEFI installer on a removable USB drive from Linux Mint.
set -euo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
die() { echo "Error: $*" >&2; exit 1; }
usage() {
    echo "Usage: sudo bash $0 [--dry-run] /path/to/Windows11.iso [/dev/sdX]"
    echo "Omit the disk to pick a removable USB drive. Writing erases the entire drive."
}
dry=0
case ${1:-} in
    --help|-h) usage; exit 0 ;;
    --dry-run) dry=1; shift ;;
esac
if (( $# < 1 || $# > 2 )); then usage; exit 2; fi
[[ $OSTYPE == linux* && $EUID == 0 ]] || die "Run with sudo on Linux Mint."
for cmd in sfdisk mkfs.fat wimlib-imagex rsync lsblk findmnt udevadm; do
    command -v "$cmd" >/dev/null || die "Missing $cmd. Run: sudo apt install fdisk dosfstools wimtools rsync util-linux udev"
done
iso=$(realpath -e -- "$1") || die "ISO not found."
[[ -f $iso && -s $iso ]] || die "Select a Windows ISO file."
disk=${2:-}
if [[ -z $disk ]]; then
    echo "Removable USB disks (device, transport, removable, size, model, serial):"
    lsblk -dpno NAME,TRAN,RM,SIZE,MODEL,SERIAL | awk '$2=="usb" && $3==1'
    read -r -p "Enter the whole USB device (e.g. /dev/sdb): " disk </dev/tty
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

tmp=$(mktemp -d /tmp/win11-usb.XXXXXXXX)
src=$tmp/iso
dst=$tmp/usb
cleanup() {
    for dir in "$dst" "$src"; do
        if mountpoint -q "$dir"; then umount "$dir" || echo "Could not unmount $dir" >&2; fi
    done
    rmdir "$dst" "$src" "$tmp" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
mkdir "$src" "$dst"
mount -t udf,iso9660 -o loop,ro,nosuid,nodev,noexec "$iso" "$src"
[[ -s $src/efi/boot/bootx64.efi || -s $src/efi/boot/bootaa64.efi ]] || die "No Windows UEFI bootloader."
[[ -s $src/sources/boot.wim && -s $src/setup.exe ]] || die "Missing Windows Setup files."
image=sources/install.wim
[[ -s $src/$image ]] || image=sources/install.esd
[[ -s $src/$image ]] || die "No install.wim or install.esd."
wimlib-imagex info "$src/$image" >/dev/null || die "Invalid Windows install image."
large=$(find "$src" -type f -size +4294967295c ! -path "$src/sources/install.wim" -print -quit)
[[ -z $large ]] || die "Too large for FAT32: ${large#"$src"/}. Use a Microsoft ISO with install.wim."
split=0
if (( $(stat -c %s "$src/$image") > 4294967295 )); then split=1; fi
bytes=$(du -sb "$src" | cut -f1)
capacity=$(blockdev --getsize64 "$disk")
(( capacity >= bytes + 128*1024*1024 )) || die "USB too small. Try a 16 GB or larger drive."
printf '\nISO: %s\n' "$iso"
lsblk -po NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS "$disk"
echo "Plan: erase $disk, create FAT32, copy Windows Setup."
if (( split )); then echo "Split install.wim into FAT32-compatible .swm files."; fi
if (( dry )); then echo "Dry run complete. No USB changes."; exit 0; fi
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
sync -f "$dst"
umount "$dst"
echo "Done. Remove the USB and select it in the target PC's UEFI boot menu to start Windows Setup."
