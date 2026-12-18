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

  # Signs the owner tried: logind saw the lid close, or they told figure-out.
  local lid_closes=0 symptom answered figure="Run: chromarchy figure-out suspend"
  if have journalctl; then
    lid_closes=$(journalctl -b -u systemd-logind --no-pager -o cat 2>/dev/null | grep -c '^Lid closed')
  fi
  symptom=$(owner_answer suspend symptom)
  answered=$(owner_answer suspend answered)
  answered=${answered%%T*}
  local this_boot=0
  [[ -n $symptom && $(owner_answer suspend boot_id) == "$(readf /proc/sys/kernel/random/boot_id)" ]] && this_boot=1

  if [[ -z $successes || $successes == 0 ]]; then
    if [[ -n $fails && $fails != 0 ]]; then
      res suspend cycle fail "Tried to suspend ${fails} time(s) this boot, and every attempt failed" \
        "See journalctl -b | grep -iE 'PM: |suspend'. ${figure}"
    elif (( lid_closes > 0 )); then
      res suspend cycle fail "The lid was closed ${lid_closes} time(s) this boot, but the machine never went to sleep" \
        "$figure"
    elif [[ $symptom == @(nothing|wakes|no_resume|broken_after|drain) ]]; then
      res suspend cycle fail "You said: $(suspend_symptom_label "$symptom") (${answered:-earlier})" "$figure"
    else
      res suspend cycle unknown "Not tested this boot: the machine has not suspended since it started" \
        "Close the lid for a minute, open it, then run chromarchy check again. If closing the lid does nothing: chromarchy figure-out suspend"
    fi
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
    if (( this_boot )) && [[ $symptom == @(wakes|no_resume|broken_after|drain) ]]; then
      res suspend owner warn "You said: $(suspend_symptom_label "$symptom") (${answered:-earlier})" "$figure"
    fi
    if [[ -n $fails && $fails != 0 ]]; then
      res suspend failures warn "${fails} suspend attempt(s) failed this boot" \
        "See journalctl -b | grep -iE 'PM: |suspend'"
    fi
  fi

  # The kernel's lid switch (ACPI button driver). Without it logind never hears the lid.
  if [[ -r $R/proc/bus/input/devices ]] && ! grep -q '^N: Name="Lid Switch"' "$R/proc/bus/input/devices"; then
    res suspend lid-switch warn "No lid switch input device: the kernel does not report the lid" \
      "Closing the lid can't suspend until it does. $figure"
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
