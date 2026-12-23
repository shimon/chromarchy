# shellcheck shell=bash
# Fingerprint: the ChromeOS fingerprint MCU (cros_fp) needs libfprint-crfpmoc.

check_fingerprint() {
  if ! has_tag cros_fp; then
    res fingerprint device absent "No ChromeOS fingerprint reader"
    return 0
  fi
  local fpver
  fpver=$(sed -n 's/^RW version: *//p' "$R/sys/class/chromeos/cros_fp/version" 2>/dev/null)
  res fingerprint device info "Fingerprint MCU present (cros_fp${fpver:+, $fpver})"
  if ! have pacman; then
    res fingerprint driver unknown "Cannot check packages (no pacman)"
    return 0
  fi
  if pacman -Q libfprint-crfpmoc >/dev/null 2>&1; then
    res fingerprint driver ok "libfprint-crfpmoc $(pacman -Q libfprint-crfpmoc 2>/dev/null | awk '{print $2}') installed"
    if have fprintd-list; then
      local fplist
      fplist=$(timeout 15 fprintd-list "$USER" 2>&1)
      if grep -q 'Match-on-Chip' <<<"$fplist"; then
        if grep -qE '^[[:space:]]*-[[:space:]]*#[0-9]+:' <<<"$fplist"; then
          res fingerprint enrolled ok "fprintd sees the reader and a finger is enrolled"
        else
          res fingerprint enrolled info "fprintd sees the reader; no finger enrolled yet (fprintd-enroll)"
        fi
      else
        res fingerprint enrolled warn "fprintd does not list the ChromeOS reader" \
          "sudo systemctl stop fprintd, then try again."
      fi
    else
      res fingerprint enrolled info "fprintd not installed (sudo pacman -S fprintd)"
    fi
    # Omarchy hides its fingerprint setup unless this finds a reader; it only looks at USB
    # and at what chromebook-fingerprint-reader installs.
    if have omarchy-hw-fingerprint; then
      if omarchy-hw-fingerprint; then
        res fingerprint omarchy ok "Omarchy sees the reader (menu: Setup > Security > Fingerprint)"
      else
        res fingerprint omarchy warn "Omarchy doesn't see the reader, so its menu has no fingerprint setup" \
          "Fix: chromarchy fix fingerprint-omarchy-setup"
      fi
    fi
    # Which logins use it. Off is a choice, so never a warning.
    local -a on=() off=()
    if grep -qs pam_fprintd.so "$R/etc/pam.d/omarchy-lock-fingerprint"; then on+=("lock screen"); else off+=("lock screen"); fi
    if grep -qs pam_fprintd.so "$R/etc/pam.d/sudo"; then on+=("sudo"); else off+=("sudo"); fi
    if grep -qs pam_fprintd.so "$R/etc/pam.d/polkit-1"; then on+=("app prompts"); else off+=("app prompts"); fi
    if (( ${#off[@]} == 0 )); then
      res fingerprint pam ok "Fingerprint is on for the lock screen, sudo and app prompts"
    else
      local on_list off_list
      printf -v on_list '%s, ' "${on[@]}"
      printf -v off_list '%s, ' "${off[@]}"
      if (( ${#on[@]} )); then on_list=" (on for: ${on_list%, })"; else on_list=""; fi
      res fingerprint pam info "Fingerprint is off for: ${off_list%, }$on_list" \
        "Turn it on in Setup > Security > Fingerprint, or with a finger enrolled: sudo $CHROMARCHY_HOME/fixes/fingerprint-crfpmoc/enable-auth"
    fi
  else
    res fingerprint driver fail "No driver for the ChromeOS fingerprint reader (stock libfprint lacks it)" \
      "Experimental fix available: fingerprint-crfpmoc."
  fi
}
