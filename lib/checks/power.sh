# shellcheck shell=bash
# Charging (USB-PD through the ChromeOS EC), battery, charge limit, USB-C.

check_power() {
  local ps type mv ma watts name chargers=0 online=0
  for ps in "$R"/sys/class/power_supply/CROS_USBPD_CHARGER*; do
    [[ -d $ps ]] || continue
    chargers=$((chargers + 1))
    [[ $(cat "$ps/online" 2>/dev/null) == 1 ]] || continue
    online=1
    name=$(basename "$ps")
    type=$(grep -o '\[[A-Za-z_]*\]' "$ps/usb_type" 2>/dev/null | tr -d '[]')
    mv=$(( $(cat "$ps/voltage_now" 2>/dev/null || echo 0) / 1000 ))
    ma=$(( $(cat "$ps/current_max" 2>/dev/null || echo 0) / 1000 ))
    watts=$(( mv * ma / 1000000 ))
    if [[ $type == PD* ]]; then
      res charge_control charger ok "$name: USB-PD ${mv} mV x ${ma} mA (~${watts} W)"
      (( watts > 0 && watts < 40 )) && res charge_control charger-power warn "Charger contract is only ~${watts} W" \
        "Use a 45 W or stronger USB-C PD charger for full performance while charging."
    else
      res charge_control charger warn "$name: no USB-PD, only ${type:-unknown} ${mv} mV x ${ma} mA" \
        "Try the other USB-C port first (on one redrix unit one port never negotiated PD), then a 45 W+ PD charger with a C-to-C cable. On a weak supply the battery drains and the CPU is throttled."
    fi
  done
  if (( chargers == 0 )); then
    res charge_control charger unknown "No ChromeOS EC charger ports found (cros_usbpd_charger not loaded?)"
  elif (( ! online )); then
    res charge_control charger info "Running on battery: plug in a charger and run the check again to test charging"
  fi

  local bat=/sys/class/power_supply/BAT0
  if exists "$bat"; then
    res charge_control battery info "Battery $(readf $bat/capacity)% ($(readf $bat/status))"
    local end start widget
    widget=$(upower_limit_supported)
    end=$(readf $bat/charge_control_end_threshold)
    start=$(readf $bat/charge_control_start_threshold)
    if [[ -n $end && $end != 100 ]]; then
      res charge_control limit ok "Charge limit active: ${start:-?}-${end}% (cros-charge-control)"
    elif [[ -n $end ]]; then
      res charge_control limit ok "Charge limit supported; charging to 100%" \
        "$(if [[ $widget == true ]]; then echo "To stop at 80% and spare the battery, turn on the limit in the battery widget."
           else echo "Optional tweak: charge-limit stops at 80% to spare the battery."; fi)"
    else
      res charge_control limit unknown "No charge_control thresholds on BAT0 (cros-charge-control not loaded?)"
    fi
    if [[ -n $end && $widget == false ]]; then
      res charge_control limit-widget warn "The battery widget cannot change the charge limit: UPower started before the charge driver and reports no support" \
        "Fix available: charge-limit-upower (see chromarchy plan)."
    fi
  else
    res charge_control battery fail "No battery found (BAT0)" "See journalctl -k -b | grep -iE 'battery|sbs|acpi'"
  fi

  # --- USB-C ---------------------------------------------------------------------------
  local ports
  ports=$(compgen -G "$R/sys/class/typec/port[0-9]" | wc -l)
  if (( ports > 0 )); then
    res usb_c_display typec ok "${ports} USB-C port(s) managed by the kernel"
  elif module_loaded cros_ec_typec; then
    res usb_c_display typec warn "cros_ec_typec is loaded but no USB-C ports are registered"
  else
    res usb_c_display typec unknown "cros_ec_typec is not loaded, so USB-C mode switching (displays, docks) may not work" \
      "Check: journalctl -k -b | grep -i typec"
  fi
}
