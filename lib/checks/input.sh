# shellcheck shell=bash
# Keyboard, top-row keys, keyboard backlight, touchpad, touchscreen and pen.

# Input device names from /proc/bus/input/devices.
input_device_names() { sed -n 's/^N: Name="\(.*\)"$/\1/p' "$R/proc/bus/input/devices" 2>/dev/null; }

logind_prop() {
  have busctl || return 0
  busctl get-property org.freedesktop.login1 /org/freedesktop/login1 \
    org.freedesktop.login1.Manager "$1" 2>/dev/null | awk '{print $2}' | tr -d '"'
}

# devices_with_key KEYCODE -> names of real input devices whose key bitmap includes KEYCODE.
# Virtual devices (keyd) are skipped: they advertise every key.
devices_with_key() {
  local code=$1 f=$R/proc/bus/input/devices name='' sysfs='' line word
  local -a words
  [[ -r $f ]] || return 0
  while IFS= read -r line || [[ -n $line ]]; do
    case $line in
      'N: Name="'*) name=${line#N: Name=\"}; name=${name%\"} ;;
      'S: Sysfs='*) sysfs=${line#S: Sysfs=} ;;
      'B: KEY='*)
        [[ $sysfs == /devices/virtual/* ]] && continue
        read -ra words <<<"${line#B: KEY=}"
        # The bitmap is 64-bit words, most significant first.
        (( code / 64 < ${#words[@]} )) || continue
        word=${words[${#words[@]} - 1 - code / 64]}
        [[ $word =~ ^[0-9a-fA-F]+$ ]] || continue
        (( (0x$word >> (code % 64)) & 1 )) && printf '%s\n' "$name" ;;
      '') name='' sysfs='' ;;
    esac
  done <"$f"
}

# What a logind Handle*Key action does, as a phrase after "pressing it".
logind_action_phrase() {
  case $1 in
    suspend) echo "suspends" ;;
    hibernate) echo "hibernates" ;;
    hybrid-sleep) echo "hybrid-sleeps" ;;
    suspend-then-hibernate) echo "suspends, then hibernates" ;;
    poweroff) echo "powers off" ;;
    reboot) echo "reboots" ;;
    halt) echo "halts" ;;
    lock) echo "locks the screen" ;;
    kexec) echo "kexecs" ;;
    factory-reset) echo "factory-resets" ;;
    sleep) echo "sleeps" ;;
    *) echo "does $1" ;;
  esac
}

# Description of the Hyprland binding for KEY (an XF86 keysym), if any.
hypr_bind_desc() {
  have hyprctl && have jq && [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] || return 0
  hyprctl binds -j 2>/dev/null | jq -r --arg k "$1" \
    'first(.[] | select(.key == $k and .modmask == 0) | if .description != "" then .description else .dispatcher end) // empty' 2>/dev/null
}

check_input() {
  local names
  names=$(input_device_names)

  # --- Keyboard -------------------------------------------------------------
  local kb
  kb=$(grep -m1 -iE 'AT Translated Set 2 keyboard|cros_ec|keyboard' <<<"$names" | grep -viE 'consumer|system control|video bus|hotkeys' || true)
  if [[ -n $kb ]]; then
    res keyboard device ok "Keyboard: $kb"
  elif [[ -n $names ]]; then
    res keyboard device fail "No internal keyboard input device" \
      "See journalctl -k -b | grep -iE 'atkbd|cros_ec|i8042'"
  else
    res keyboard device unknown "Cannot read /proc/bus/input/devices"
  fi

  # --- Top-row keys ------------------------------------------------------------
  local physmap
  physmap=$(compgen -G "$R/sys/bus/serio/devices/serio*/function_row_physmap" | head -1)
  if [[ -n $physmap ]]; then
    res top_row_keys vivaldi ok "Top row reports its key layout (vivaldi function_row_physmap)"
  elif has_tag cros_keyboard; then
    res top_row_keys vivaldi info "ChromeOS keyboard found, but no function_row_physmap"
  else
    res top_row_keys vivaldi unknown "Could not tell the top-row layout"
  fi

  local cfg=${XDG_CONFIG_HOME:-$HOME/.config} bound=0
  if have hyprctl && [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    bound=$(hyprctl binds 2>/dev/null | grep -cE 'key: XF86(FullScreen|LaunchA)$' || true)
  elif compgen -G "$cfg/hypr/*" >/dev/null; then
    bound=$(cat "$cfg"/hypr/*.lua "$cfg"/hypr/*.conf 2>/dev/null | grep -cE '^[^#-]*XF86(FullScreen|LaunchA)' || true)
  fi
  if (( bound > 0 )); then
    res top_row_keys bindings ok "Hyprland binds the Fullscreen and Overview keys"
  elif compgen -G "$cfg/hypr/*" >/dev/null || [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    res top_row_keys bindings info "Fullscreen and Overview keys do nothing in Hyprland" \
      "Optional tweak: hypr-top-row-keys (chromarchy plan)."
  fi

  # A lock key (top right on newer Chromebooks) sends KEY_SLEEP (142); many keyboards have none.
  local sleep_dev sk
  sleep_dev=$(devices_with_key 142 | head -1)
  if [[ -n $sleep_dev ]]; then
    sk=$(logind_prop HandleSuspendKey)
    if [[ -n $sk && $sk != ignore ]]; then
      res top_row_keys lock-key info \
        "The lock key sends KEY_SLEEP, so pressing it $(logind_action_phrase "$sk") (logind HandleSuspendKey=$sk)"
    elif [[ $sk == ignore ]]; then
      res top_row_keys lock-key info "The lock key sends KEY_SLEEP; logind ignores it (HandleSuspendKey=ignore)"
    fi
  fi

  # Power key (KEY_POWER, 116): logind's HandlePowerKey, or a Hyprland binding when logind ignores it.
  local pk pdesc
  if [[ -n $(devices_with_key 116 | head -1) ]]; then
    pk=$(logind_prop HandlePowerKey)
    if [[ -n $pk && $pk != ignore ]]; then
      res top_row_keys power-key info \
        "Pressing the power key $(logind_action_phrase "$pk") (logind HandlePowerKey=$pk)"
    elif [[ $pk == ignore ]]; then
      pdesc=$(hypr_bind_desc XF86PowerOff)
      if [[ -n $pdesc ]]; then
        res top_row_keys power-key info \
          "The power key is handled by Hyprland: $pdesc (logind HandlePowerKey=ignore)"
      else
        res top_row_keys power-key info \
          "logind ignores the power key (HandlePowerKey=ignore), so only a desktop binding acts on it"
      fi
    fi
  fi

  # --- Keyboard backlight ------------------------------------------------------
  local kbl
  kbl=$(compgen -G "$R/sys/class/leds/*kbd_backlight*" | head -1)
  if [[ -n $kbl ]]; then
    res keyboard_backlight leds ok "Keyboard backlight control: $(basename "$kbl")"
  else
    res keyboard_backlight leds absent "No keyboard backlight"
  fi

  # --- Touchpad ------------------------------------------------------------------
  local tp
  tp=$(grep -m1 -iE 'touchpad' <<<"$names" || true)
  if [[ -n $tp ]]; then
    res touchpad device ok "Touchpad: $tp"
  elif [[ -n $names ]]; then
    res touchpad device fail "No touchpad input device" \
      "See journalctl -k -b | grep -iE 'i2c_hid|elan|synaptics|touchpad'"
  else
    res touchpad device unknown "Cannot read /proc/bus/input/devices"
  fi

  # --- Touchscreen and pen -------------------------------------------------------------
  local ts pen
  ts=$(grep -m1 -iE 'touchscreen' <<<"$names" || true)
  [[ -z $ts ]] && ts=$(grep -m1 -iE '^(ELAN|GTCH|GDIX|WDHT|Raydium)[^ ]* .*(Touch|[0-9A-F]{4}:[0-9A-F]{4})$' <<<"$names" | grep -viE 'touchpad|pen|stylus' || true)
  if [[ -n $ts ]]; then
    res touchscreen device ok "Touchscreen: $ts"
  else
    res touchscreen device absent "No touchscreen found"
  fi
  pen=$(grep -m1 -iE 'stylus|pen' <<<"$names" | grep -viE 'open' || true)
  if [[ -n $pen ]]; then
    res pen device ok "Pen input: $pen"
  else
    res pen device absent "No pen input device"
  fi
}
