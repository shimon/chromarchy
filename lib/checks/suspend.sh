# shellcheck shell=bash
# Sleep and resume. Reads counters only: never suspends the machine.

check_suspend() {
  local mode successes fails residency
  mode=$(readf /sys/power/mem_sleep | grep -o '\[[a-z0-9]*\]' | tr -d '[]')
  if [[ -n $mode ]]; then
    res suspend mode info "Sleep mode: ${mode}"
  else
    res suspend mode fail "No suspend-to-RAM support (/sys/power/mem_sleep missing)"
    return 0
  fi

  successes=$(readf /sys/power/suspend_stats/success)
  fails=$(readf /sys/power/suspend_stats/fail)
  residency=$(readf /sys/devices/system/cpu/cpuidle/low_power_idle_system_residency_us)

  if [[ -z $successes || $successes == 0 ]]; then
    res suspend cycle unknown "Not tested this boot: the machine has not suspended since it started" \
      "Close the lid for a minute, open it, then run chromarchy check again."
  else
    res suspend cycle ok "Suspended and resumed ${successes} time(s) this boot"
    if [[ $mode == s2idle && -n $residency ]]; then
      if [[ $residency == 0 ]]; then
        res suspend s0ix warn "Suspends happened, but the CPU never reached its deepest idle state (S0ix 0 us)" \
          "The battery drains fast while asleep. A device is blocking S0ix; see playbooks/suspend.md in the chromarchy repo."
      else
        res suspend s0ix ok "Reached S0ix while asleep ($(( residency / 1000000 )) s total)"
      fi
    fi
  fi
  if [[ -n $fails && $fails != 0 ]]; then
    res suspend failures warn "${fails} suspend attempt(s) failed this boot" \
      "See journalctl -b | grep -iE 'PM: |suspend'"
  fi

  # --- Hibernation and lid close (informational) ----------------------------------
  local hib_ok=0 lid
  if have omarchy-hibernation-available; then
    omarchy-hibernation-available >/dev/null 2>&1 && hib_ok=1
  elif grep -qsw disk "$R/sys/power/state" && grep -qs 'resume=' "$R/proc/cmdline"; then
    hib_ok=1
  fi
  if (( hib_ok )); then
    res suspend hibernation info "Hibernation is set up"
  else
    res suspend hibernation info "Hibernation is not set up (Omarchy: omarchy-hibernation-setup)"
  fi
  if have busctl; then
    lid=$(busctl get-property org.freedesktop.login1 /org/freedesktop/login1 \
      org.freedesktop.login1.Manager HandleLidSwitch 2>/dev/null | awk '{print $2}' | tr -d '"')
  fi
  if [[ $lid == suspend-then-hibernate ]]; then
    if (( ! hib_ok )); then
      res suspend lid warn "Lid close is suspend-then-hibernate, but hibernation is not set up" \
        "Run omarchy-hibernation-setup and reboot, or revert the hybrid-sleep tweak."
    else
      res suspend lid info "Lid close: suspend, then hibernate after a delay"
    fi
    grep -qs 'rtc_cmos.use_acpi_alarm=1' "$R/proc/cmdline" || \
      res suspend rtc-alarm warn "rtc_cmos.use_acpi_alarm=1 is missing from the kernel command line" \
        "On s2idle the delayed wake may never fire; omarchy-hibernation-setup adds it."
  elif [[ -n $lid ]]; then
    res suspend lid info "Lid close: ${lid} (optional tweak: hybrid-sleep)"
  fi
}
