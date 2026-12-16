# shellcheck shell=bash
# Keyboard, top-row keys, keyboard backlight, touchpad, touchscreen and pen.

# Input device names from /proc/bus/input/devices.
input_device_names() { sed -n 's/^N: Name="\(.*\)"$/\1/p' "$R/proc/bus/input/devices" 2>/dev/null; }

logind_prop() {
  have busctl || return 0
  busctl get-property org.freedesktop.login1 /org/freedesktop/login1 \
    org.freedesktop.login1.Manager "$1" 2>/dev/null | awk '{print $2}' | tr -d '"'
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

  local sk
  sk=$(logind_prop HandleSuspendKey)
  [[ $sk == suspend ]] && res top_row_keys lock-key info \
    "The lock key sends KEY_SLEEP, so pressing it suspends (logind HandleSuspendKey=suspend)"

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
