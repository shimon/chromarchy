# shellcheck shell=bash
# Wi-Fi and Bluetooth. Interface names and MAC addresses are never printed.

rfkill_state() { # type -> "soft", "hard" or ""
  local d t
  for d in "$R"/sys/class/rfkill/rfkill*; do
    [[ -d $d ]] || continue
    t=$(cat "$d/type" 2>/dev/null)
    [[ $t == "$1" ]] || continue
    [[ $(cat "$d/hard" 2>/dev/null) == 1 ]] && { echo hard; return; }
    [[ $(cat "$d/soft" 2>/dev/null) == 1 ]] && { echo soft; return; }
  done
}

check_wireless() {
  # --- Wi-Fi -----------------------------------------------------------------------
  local n drv="" id=""
  for n in "$R"/sys/class/net/*; do
    [[ -d $n/wireless ]] || continue
    drv=$(basename "$(readlink "$n/device/driver" 2>/dev/null)" 2>/dev/null)
    id=$(pci_id_of "$n/device")
    break
  done
  if [[ -n $drv || -n $id ]]; then
    res wifi device ok "Wi-Fi adapter ${id:-?} (driver ${drv:-unknown})"
    case $(rfkill_state wlan) in
      hard) res wifi rfkill fail "Wi-Fi is hard-blocked (rfkill)" "Check the airplane-mode key or firmware settings." ;;
      soft) res wifi rfkill warn "Wi-Fi is soft-blocked (rfkill)" "rfkill unblock wifi" ;;
    esac
  elif lspci_has_class 0280; then
    res wifi device fail "A Wi-Fi card is present but has no driver or interface" \
      "See journalctl -k -b | grep -iE 'iwlwifi|ath|mt7|rtw|firmware'. linux-firmware may be missing."
  else
    res wifi device fail "No Wi-Fi interface"
  fi

  # --- Bluetooth ----------------------------------------------------------------------
  if compgen -G "$R/sys/class/bluetooth/hci*" >/dev/null; then
    res bluetooth device ok "Bluetooth controller present"
    case $(rfkill_state bluetooth) in
      hard) res bluetooth rfkill fail "Bluetooth is hard-blocked (rfkill)" ;;
      soft) res bluetooth rfkill warn "Bluetooth is soft-blocked (rfkill)" "rfkill unblock bluetooth" ;;
    esac
    if have systemctl && [[ $(systemctl is-active bluetooth 2>/dev/null) != active ]]; then
      res bluetooth service warn "bluetooth.service is not running" "sudo systemctl enable --now bluetooth"
    fi
  else
    res bluetooth device unknown "No Bluetooth controller found" \
      "Most Chromebooks have one on the Wi-Fi card; see journalctl -k -b | grep -i bluetooth"
  fi
}

# True if any PCI device has this class prefix (4 hex digits, e.g. 0280 = network/other).
lspci_has_class() {
  local d
  for d in "$R"/sys/bus/pci/devices/*; do
    [[ $(cat "$d/class" 2>/dev/null) == 0x"$1"* ]] && return 0
  done
  return 1
}
