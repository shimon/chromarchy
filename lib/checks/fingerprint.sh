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
    if grep -qs pam_fprintd.so /etc/pam.d/sudo; then
      res fingerprint pam ok "Fingerprint enabled for sudo"
    else
      res fingerprint pam info "Fingerprint not enabled for sudo or the lock screen"
    fi
  else
    res fingerprint driver fail "No driver for the ChromeOS fingerprint reader (stock libfprint lacks it)" \
      "Experimental fix available: fingerprint-crfpmoc."
  fi
}
