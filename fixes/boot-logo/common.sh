# shellcheck shell=bash disable=SC2034
# Shared by check, apply and revert of boot-logo.
#
# MrChromebox firmware (2609.0 and later) can show a BMP from the EFI partition
# at power-on. Its setup screen stores the choice in three EFI variables:
#   BootSplashEnable  1 byte: show a logo at all
#   BootSplashType    1 byte: 0 built-in, 1 custom
#   BootSplashPath    device path of the BMP
# Source: UefiPayloadPkg/Library/BootSplashLib and .../PlatformBootManagerLib/BootSplash.c
# in github.com/MrChromebox/edk2. If the BMP cannot be read, the firmware falls
# back to its built-in logo.

EFIVARS=$R/sys/firmware/efi/efivars
SPLASH_GUID=8a7c3e21-4f5b-4d91-9c2e-1a3b5d7f8e90
ESP_TYPE=c12a7328-f81f-11d2-ba4b-00a0c93ec93b
AUTO_OPTION=4eac0881119f594d850ee21a522c59b2  # marks boot entries the firmware made itself
STATE=$STATE_DIR/boot-logo                    # what was set before, and what we installed
LOGO_REL=EFI/BootSplash/logo.bmp

hex_of() { od -An -v -tx1 "$1" 2>/dev/null | tr -d ' \n'; }

# splash_var <name> -> the variable's value in hex, without the 4 attribute bytes
splash_var() { local h; h=$(hex_of "$EFIVARS/BootSplash$1-$SPLASH_GUID") || true; printf '%s' "${h:8}"; }

splash_supported() { [[ -e $EFIVARS/BootSplashType-$SPLASH_GUID ]]; }

# le <number> <bytes> -> little-endian hex
le() { local i; for (( i = 0; i < $2; i++ )); do printf '%02x' $(( ($1 >> (8 * i)) & 255 )); done; }

# Width of the screen as the firmware drives it. It centres its logo and tells
# the OS where it put it (the ACPI BGRT table). Prints 0 when unknown.
screen_width() {
  local x w
  x=$(readf /sys/firmware/acpi/bgrt/xoffset) || x=""
  w=$(od -An -tu4 -j18 -N4 "$R/sys/firmware/acpi/bgrt/image" 2>/dev/null | tr -d ' ') || w=""
  if [[ $x =~ ^[0-9]+$ && $w =~ ^[0-9]+$ ]]; then echo $(( 2 * x + w )); else echo 0; fi
}

# The logo file for this screen. The smallest one fits every Chromebook panel.
pick_logo() {
  local w
  w=$(screen_width)
  if (( w >= 2400 )); then echo logo-1030x500.bmp.gz
  elif (( w >= 1600 )); then echo logo-721x350.bmp.gz
  else echo logo-515x250.bmp.gz; fi
}

# find_esp -> "partition<TAB>partuuid<TAB>mountpoint" of the mounted EFI partition
find_esp() {
  # Reading these also mounts them where systemd automounts are used.
  ls "$R/efi/" "$R/boot/efi/" "$R/boot/" >/dev/null 2>&1 || true
  lsblk -Jo NAME,PARTTYPE,PARTUUID,MOUNTPOINTS 2>/dev/null | jq -er --arg t "$ESP_TYPE" '
    [.. | objects | select((.parttype // "" | ascii_downcase) == $t) as $p
      | ("/efi", "/boot/efi", "/boot") as $m
      | select((.mountpoints // []) | index($m))
      | {m: $m, line: [.name, .partuuid, $m] | join("\t")}]
    | (map(select(.m == "/efi")) + map(select(.m == "/boot/efi")) + map(select(.m == "/boot")))[0].line // empty'
}

# disk_path <partition> -> the firmware's device path for the disk holding it
# (hex, no end node). Taken from the boot entry the firmware creates for each
# disk, because the path has to match the firmware's own byte for byte. Fails
# unless exactly one entry fits the disk's place on the PCI bus.
disk_path() {
  local sys part want f h dp opt len i node rest
  local -a found=()
  sys=$(readlink -f "$R/sys/class/block/$1") || return 1
  [[ $sys == */pci0000:00/* ]] || return 1
  want=02010c00d041030a00000000  # ACPI PNP0A03, UID 0: PciRoot(0x0)
  rest=${sys#*/pci0000:00/}
  while part=${rest%%/*}; [[ $part =~ ^0000:[0-9a-f]{2}:([0-9a-f]{2})\.([0-7])$ ]]; do
    want+=010106000${BASH_REMATCH[2]}${BASH_REMATCH[1]}
    rest=${rest#*/}
  done
  [[ $want != 02010c00d041030a00000000 ]] || return 1

  for f in "$EFIVARS"/Boot[0-9A-F][0-9A-F][0-9A-F][0-9A-F]-8be4df61-93ca-11d2-aa0d-00e098032b8c; do
    h=$(hex_of "$f") || continue
    # attributes(4) load-attributes(4) path-length(2) description(UTF-16, NUL-ended) path optional-data
    len=$(( 16#${h:18:2}${h:16:2} )) 2>/dev/null || continue
    for (( i = 20; i < ${#h}; i += 4 )); do [[ ${h:i:4} == 0000 ]] && break; done
    dp=${h:i+4:len*2}
    opt=${h:i+4+len*2}
    [[ $opt == "$AUTO_OPTION" && $dp == "$want"* && $dp == *7fff0400 ]] || continue
    # After the PCI nodes: one or more nodes naming the drive (type 03), then
    # perhaps a controller node, where eMMC boot areas are 1 and 2 and the disk 0.
    rest=${dp:${#want}}
    [[ $rest == 03* ]] || continue
    while [[ -n $rest && $rest != 7fff0400 ]]; do
      len=$(( 16#${rest:6:2}${rest:4:2} * 2 ))
      (( len >= 8 && len < ${#rest} )) || continue 2
      node=${rest:0:len}
      [[ $node == 03* || $node == 0105080000000000 ]] || continue 2
      rest=${rest:len}
    done
    found+=("${dp%7fff0400}")
  done
  (( ${#found[@]} == 1 )) || return 1
  printf '%s' "${found[0]}"
}

# partition_node <partition> <partuuid> -> the HD() node, hex
partition_node() {
  local s=$R/sys/class/block/$1 u=${2,,} n start size lbs
  [[ $u =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]] || return 1  # GPT only
  n=$(cat "$s/partition") && start=$(cat "$s/start") && size=$(cat "$s/size") || return 1
  lbs=$(cat "$(readlink -f "$s")/../queue/logical_block_size") || return 1
  # sysfs counts 512-byte sectors, the firmware the drive's own blocks.
  start=$(( start * 512 / lbs )) size=$(( size * 512 / lbs ))
  u=${u//-/}
  printf '04012a00%s%s%s' "$(le "$n" 4)" "$(le "$start" 8)" "$(le "$size" 8)"
  printf '%s' "${u:6:2}${u:4:2}${u:2:2}${u:0:2}${u:10:2}${u:8:2}${u:14:2}${u:12:2}${u:16:16}0202"
}

# logo_device_path <partition> <partuuid> -> full device path of the logo, hex
logo_device_path() {
  local disk hd file='\EFI\BootSplash\logo.bmp' name="" i
  disk=$(disk_path "$1") || return 1
  hd=$(partition_node "$1" "$2") || return 1
  for (( i = 0; i < ${#file}; i++ )); do name+=$(printf '%02x00' "'${file:i:1}"); done
  name+='0000'
  printf '%s%s0404%s%s7fff0400' "$disk" "$hd" "$(le $(( ${#name} / 2 + 4 )) 2)" "$name"
}

# set_splash_var <name> <hex>: write one variable, or delete it when hex is empty
set_splash_var() {
  local f=$EFIVARS/BootSplash$1-$SPLASH_GUID h=07000000$2 tmp i
  [[ $2 =~ ^([0-9a-f]{2})*$ ]] || { err "bad value for BootSplash$1"; return 1; }
  # Linux marks these files immutable so a stray rm cannot delete them.
  if [[ -e $f ]]; then as_root chattr -i "$f" || return 1; fi
  if [[ -z $2 ]]; then
    [[ ! -e $f ]] || as_root rm -f "$f"
    return
  fi
  tmp=$(mktemp)
  for (( i = 0; i < ${#h}; i += 2 )); do printf '%b' "\\x${h:i:2}"; done >"$tmp"
  # The kernel needs attributes and value in a single write.
  as_root dd if="$tmp" of="$f" bs=4096 conv=notrunc status=none || { rm -f "$tmp"; return 1; }
  rm -f "$tmp"
  as_root chattr +i "$f" 2>/dev/null || true
  [[ $(splash_var "$1") == "$2" ]] || { err "BootSplash$1 did not take the new value"; return 1; }
}

state_get() { jq -r --arg k "$1" '.[$k] // empty' "$STATE/state.json" 2>/dev/null || true; }

MANUAL_STEPS="reboot, press Esc at the logo, open System Configuration > Boot Splash Settings, set Logo source to Custom, choose Browse for BMP, pick EFI/BootSplash/logo.bmp on the EFI partition, then save"
