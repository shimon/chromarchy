# shellcheck shell=bash
# Identify the machine: board, platform, firmware, versions and detected parts.
# Read-only, no root. Never collects serial numbers, MAC addresses or hostnames.

# DMI product_family (google_<baseboard>) -> SoC platform code. From
# WeirdTreeThing/chromebook-linux-audio's get_platform (BSD-3-Clause).
family_platform() {
  case $1 in
    intel_strago) echo bsw ;;
    google_glados) echo skl ;;
    google_coral | google_reef) echo apl ;;
    google_atlas | google_poppy | google_nami | google_nautilus | google_nocturne | google_rammus | \
      google_soraka | google_eve | google_fizz | google_kalista | google_endeavour) echo kbl ;;
    google_octopus) echo glk ;;
    google_hatch | google_puff) echo cml ;;
    google_dedede) echo jsl ;;
    google_volteer) echo tgl ;;
    google_brya | google_brask | google_brox | google_nissa | google_trulo) echo adl ;;
    google_rex) echo mtl ;;
    google_kahlee) echo st ;;
    google_zork) echo pco ;;
    google_guybrush) echo czn ;;
    google_skyrim) echo mdn ;;
    *) echo "" ;;
  esac
}

# Fallback when product_family is empty: guess from the CPU model.
cpu_platform() {
  case $1 in
    *"Core(TM) Ultra"* | *"Core Ultra"*) echo mtl ;;
    *i[3579]-12[0-9][0-9]* | *i[3579]-13[0-9][0-9]* | *" N100"* | *" N200"* | *i3-N3*) echo adl ;;
    *i[3579]-11[0-9][0-9]G*) echo tgl ;;
    *i[3579]-10[0-9][0-9][0-9]U*) echo cml ;;
    *N4500* | *N5100* | *N6000* | *N4505* | *N5105*) echo jsl ;;
    *N4000* | *N4020* | *N4100* | *N4120* | *N5000* | *N5030*) echo glk ;;
    *) echo "" ;;
  esac
}

# ACPI hardware IDs of audio parts. From chromebook-linux-audio (BSD-3-Clause).
declare -A ACPI_AUDIO=(
  [MX98357A]=max98357a [MX98360A]=max98360a [MX98373]=max98373 [MX98927]=max98927
  [MX98390]=max98390 [10EC1011]=rt1011 [10EC1015]=rt1015 [RTL1015]=rt1015p
  [10EC1019]=rt1019 [RTL1019]=rt1019p [103C8C08]=cs35l53
  [10EC5682]=rt5682 [RTL5682]=rt5682s [10EC5663]=rt5663 [10134242]=cs42l42
  [DLGS7219]=da7219 [10508825]=nau8825 [193C9890]=max98090 [10EC5650]=rt5650
  [RT5677CE]=rt5677 [10EC5514]=rt5514
)
AMP_IDS=" max98357a max98360a max98373 max98927 max98390 rt1011 rt1015 rt1015p rt1019 rt1019p cs35l53 "
# MIPI camera sensors seen on Chromebooks (IPU6 / IPU3).
declare -A ACPI_CAMERA=(
  [OVTI5675]=ov5675 [INT3537]=hi556 [OVTI8856]=ov8856 [OVTI2740]=ov2740
  [OVTI13B1]=ov13b10 [OVTI01A0]=ov01a10 [OVTI01A1]=ov01a1s [OVTI08F4]=ov08f40
  [INT3474]=ov5670 [OVTID858]=ov8858 [OVTI9734]=ov9734 [GCTI2607]=gc2607
)

acpi_has() { compgen -G "$R/sys/bus/acpi/devices/$1:*" >/dev/null; }

pci_id_of() { # sysfs device dir -> vvvv:dddd
  local d=$1 v p
  v=$(cat "$d/vendor" 2>/dev/null) p=$(cat "$d/device" 2>/dev/null)
  [[ -n $v && -n $p ]] && printf '%s:%s' "${v#0x}" "${p#0x}"
}

input_names() { sed -n 's/^N: Name="\(.*\)"$/\1/p' "$R/proc/bus/input/devices" 2>/dev/null; }

pkg_version() { have pacman && pacman -Q "$1" 2>/dev/null | awk '{print $2}'; }

identify_json() {
  local product vendor family fam_l bios cpu platform board kernel omarchy ram_kb
  product=$(readf /sys/class/dmi/id/product_name)
  vendor=$(readf /sys/class/dmi/id/sys_vendor)
  family=$(readf /sys/class/dmi/id/product_family)
  bios=$(readf /sys/class/dmi/id/bios_version)
  cpu=$(sed -n 's/^model name[[:space:]]*: //p' "$R/proc/cpuinfo" 2>/dev/null | head -1)
  fam_l=${family,,}
  platform=$(family_platform "$fam_l")
  [[ -z $platform ]] && platform=$(cpu_platform "$cpu")
  board=${product,,}; board=${board//[^a-z0-9]/}
  kernel=${CHROMARCHY_KERNEL:-$(uname -r)}
  omarchy=""
  have omarchy-version && omarchy=$(omarchy-version 2>/dev/null | head -1)
  ram_kb=$(sed -n 's/^MemTotal: *\([0-9]*\) kB/\1/p' "$R/proc/meminfo" 2>/dev/null)

  local -a tags=()
  local -A comp=()
  local id name amps="" codec=""
  for id in "${!ACPI_AUDIO[@]}"; do
    acpi_has "$id" || continue
    name=${ACPI_AUDIO[$id]}
    tags+=("$name")
    if [[ $AMP_IDS == *" $name "* ]]; then amps+="${amps:+, }$name"; else codec+="${codec:+, }$name"; fi
  done
  [[ -n $codec ]] && comp[audio_codec]=$codec
  [[ -n $amps ]] && comp[speaker_amp]=$amps
  grep -qs '^ *[0-9]* \[sof' "$R/proc/asound/cards" && tags+=(sof)
  acpi_has GOOG0013 && tags+=(cros_ec_codec)

  local cams=""
  for id in "${!ACPI_CAMERA[@]}"; do
    acpi_has "$id" || continue
    cams+="${cams:+, }${ACPI_CAMERA[$id]}"; tags+=("${ACPI_CAMERA[$id]}" mipi_camera)
  done
  local d uvc=""
  for d in "$R"/sys/bus/usb/devices/*:*; do
    [[ $(cat "$d/bInterfaceClass" 2>/dev/null) == 0e ]] || continue
    uvc=$(cat "$d/../idVendor" 2>/dev/null):$(cat "$d/../idProduct" 2>/dev/null); break
  done
  [[ -n $uvc ]] && { cams+="${cams:+, }uvc $uvc"; tags+=(uvc_camera); }
  [[ -n $cams ]] && comp[camera]=$cams

  if [[ -e $R/dev/cros_fp || -d $R/sys/class/chromeos/cros_fp ]]; then
    comp[fingerprint]=cros_fp; tags+=(cros_fp)
  fi
  [[ -c $R/dev/cros_ec || -e $R/dev/cros_ec || -d $R/sys/class/chromeos/cros_ec ]] && tags+=(cros_ec)
  [[ -e $R/sys/class/power_supply/BAT0/charge_control_end_threshold ]] && tags+=(cros_charge_control)
  # Vivaldi top row: atkbd exposes function_row_physmap on ChromeOS-EC keyboards.
  if compgen -G "$R/sys/bus/serio/devices/serio*/function_row_physmap" >/dev/null || acpi_has GOOG0007; then
    tags+=(cros_keyboard)
  fi

  local n w=""
  for n in "$R"/sys/class/net/*; do
    [[ -d $n/wireless ]] || continue
    w=$(pci_id_of "$n/device"); break
  done
  [[ -n $w ]] && comp[wifi]=$w
  local tp ts
  tp=$(input_names | grep -i -m1 'touchpad' || true)
  ts=$(input_names | grep -i -m1 'touchscreen' || true)
  [[ -n $tp ]] && comp[touchpad]=$tp
  [[ -n $ts ]] && comp[touchscreen]=$ts

  local comp_json='{}' k
  for k in "${!comp[@]}"; do
    comp_json=$(jq -c --arg k "$k" --arg v "${comp[$k]}" '. + {($k): $v}' <<<"$comp_json")
  done

  jq -n \
    --arg board "$board" --arg product "$product" --arg vendor "$vendor" --arg family "$fam_l" \
    --arg platform "$platform" --arg bios "$bios" --arg cpu "$cpu" --arg kernel "$kernel" \
    --arg omarchy "$omarchy" --arg ram_kb "${ram_kb:-0}" \
    --arg mesa "$(pkg_version mesa)" --arg pipewire "$(pkg_version pipewire)" \
    --arg sof "$(pkg_version sof-firmware)" --arg chromarchy "$CHROMARCHY_VERSION" \
    --argjson components "$comp_json" \
    --args '{
      board: $board, product_name: $product, sys_vendor: $vendor,
      family: ($family | sub("^google_"; "")), platform: $platform,
      firmware: {version: $bios, mrchromebox: ($bios | test("^MrChromebox"))},
      cpu: $cpu, ram_gb: ((($ram_kb | tonumber) / 1048576) | ceil),
      software: {kernel: $kernel, omarchy: $omarchy, mesa: $mesa, pipewire: $pipewire,
                 sof_firmware: $sof, chromarchy: $chromarchy},
      components: $components,
      tags: ($ARGS.positional | unique)
    }' "${tags[@]}"
}
