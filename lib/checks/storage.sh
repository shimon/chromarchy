# shellcheck shell=bash
# SD card reader and main disk (informational). No serial numbers.

check_storage() {
  local d cls drv reader=""
  for d in "$R"/sys/bus/pci/devices/*; do
    [[ -e $d/class ]] || continue
    cls=$(cat "$d/class" 2>/dev/null)
    drv=$(basename "$(readlink "$d/driver" 2>/dev/null)" 2>/dev/null)
    if [[ $cls == 0x0805* || $drv == rtsx_pci* || $drv == sdhci-pci ]]; then
      reader="PCI $(pci_id_of "$d") (driver ${drv:-none})"
      break
    fi
  done
  if [[ -z $reader ]]; then
    for d in "$R"/sys/bus/usb/devices/*:*; do
      [[ $(cat "$d/bInterfaceClass" 2>/dev/null) == 08 ]] || continue
      [[ $(cat "$d/../removable" 2>/dev/null) == fixed ]] || continue
      reader="USB $(cat "$d/../idVendor" 2>/dev/null):$(cat "$d/../idProduct" 2>/dev/null)"
      break
    done
  fi
  if [[ -n $reader ]]; then
    res sd_card reader ok "SD card reader present: $reader" \
      "Insert a card to confirm it mounts."
  else
    res sd_card reader absent "No SD card reader found"
  fi

  local blk size type
  for blk in nvme0n1 mmcblk0 sda; do
    exists "/sys/block/$blk" || continue
    size=$(( $(readf "/sys/block/$blk/size") * 512 / 1000000000 ))
    case $blk in nvme*) type=NVMe ;; mmc*) type=eMMC ;; *) type=SATA/UFS ;; esac
    res system disk info "Main disk: ${type}, ${size} GB"
    break
  done
}
