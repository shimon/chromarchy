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
    # The kernel adds each suspend's hardware sleep (S0ix time in us, from intel_pmc_core or amd_pmc) to
    # total_hw_sleep. Prefer it to the LPIT counter low_power_idle_system_residency_us, which survives
    # reboots, so its value alone can't tell whether this boot reached S0ix. But the per-suspend value
    # wraps every 2^32 us (71.6 min; screebo, kernel 7.3.10), so trust only zero vs non-zero.
    local hw_total hw_last
    hw_total=$(readf /sys/power/suspend_stats/total_hw_sleep)
    hw_last=$(readf /sys/power/suspend_stats/last_hw_sleep)
    if [[ $mode == s2idle && -n $hw_total ]] && { exists /sys/module/intel_pmc_core || exists /sys/module/amd_pmc; }; then
      if [[ $hw_total == 0 ]]; then
        res suspend s0ix fail "Suspended ${successes} time(s), but the chip never reached S0ix (0 s of hardware sleep)" \
          "Asleep, the battery drains several times faster than it should (screebo: about 2% an hour instead of well under 1%). Something blocks S0ix: see playbooks/suspend.md, step 4. ${figure}"
      elif [[ $hw_last == 0 ]]; then
        res suspend s0ix warn "The last suspend did not reach S0ix ($(( hw_total / 1000000 )) s of hardware sleep this boot in all)" \
          "S0ix works sometimes. See playbooks/suspend.md, step 4."
      else
        res suspend s0ix ok "Reached S0ix while asleep ($(( hw_total / 1000000 )) s of hardware sleep this boot by the kernel's count, which can wrap on sleeps over an hour)"
      fi
    elif [[ $mode == s2idle && -n $residency ]]; then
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

  # Chromebook I2C touchpads (elan_i2c, cyapa) interrupt while suspending: if they may wake the
  # system, s2idle ends about 2 s after the lid closes. ChromeOS keeps them from waking it.
  local w tp_wake=0
  for w in "$R"/sys/bus/i2c/drivers/{elan_i2c,cyapa}/*/power/wakeup; do
    [[ -r $w && $(cat "$w") == enabled ]] && tp_wake=1
  done
  if (( tp_wake )); then
    res suspend touchpad-wake warn "The touchpad can wake the system, which ends sleep right after the lid closes" \
      "Fix: chromarchy fix suspend-touchpad-wake"
  fi

  [[ $ID_PLATFORM == mtl ]] && check_gsc_firmware_mtl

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

# Meteor Lake: linux-firmware's GSC firmware (i915/mtl_gsc_1.bin, release 102.1.15.1926) times out on
# MTL Chromebooks; the GPU's media engine then never idles and the package never gets past PC2, so
# s2idle never reaches S0ix. ChromeOS's 102.1.15.2024 loads (MrChromebox/firmware#1017).
GSC_MTL_BAD_MD5=7efc227ee2ad02cd0fa715be365f1911    # linux-firmware 102.1.15.1926
GSC_MTL_GOOD_MD5=03978d5457defa1816615f9936481f95   # ChromeOS 102.1.15.2024

# The file the kernel (and mkinitcpio) would load at the next boot: updates/ first.
gsc_mtl_file() {
  local d f
  for d in /usr/lib/firmware/updates/i915 /usr/lib/firmware/i915; do
    for f in "$R$d"/mtl_gsc_1.bin{,.zst,.xz}; do
      [[ -f $f ]] && { printf '%s\n' "$f"; return 0; }
    done
  done
  return 1
}

gsc_mtl_md5() { # file -> md5 of its uncompressed content
  case $1 in
    *.zst) have zstd && zstd -dcq "$1" | md5sum | cut -d' ' -f1 ;;
    *.xz) have xz && xz -dc "$1" | md5sum | cut -d' ' -f1 ;;
    *) md5sum "$1" | cut -d' ' -f1 ;;
  esac
}

# 0 when the media GT (gt1) is in RC6 at some point over half a second; 1 when its counter is frozen;
# 2 when there is nothing to read. A video playing keeps it busy too, so treat 1 as a hint.
gsc_mtl_media_idles() {
  local f a b
  f=$(compgen -G "$R/sys/class/drm/card*/gt/gt1/rc6_residency_ms" | head -1)
  [[ -n $f ]] || return 2
  a=$(cat "$f" 2>/dev/null) || return 2
  sleep 0.5
  b=$(cat "$f" 2>/dev/null) || return 2
  [[ $a != "$b" ]]
}

check_gsc_firmware_mtl() {
  local f sum idle=0
  f=$(gsc_mtl_file) || return 0
  sum=$(gsc_mtl_md5 "$f")
  gsc_mtl_media_idles || idle=$?
  if [[ $sum == "$GSC_MTL_BAD_MD5" ]]; then
    res suspend gsc-firmware fail \
      "The GPU's GSC firmware from linux-firmware (102.1.15.1926) fails to load on Meteor Lake Chromebooks, so sleep never reaches S0ix" \
      "Fix: chromarchy fix gpu-gsc-firmware-mtl, then reboot (installs ChromeOS's build of the firmware)."
  elif [[ $sum == "$GSC_MTL_GOOD_MD5" ]]; then
    if (( idle == 1 )); then
      res suspend gsc-firmware warn "ChromeOS's GSC firmware is installed, but the GPU's media engine never idles" \
        "Reboot to load it. If it persists: sudo journalctl -k -b | grep -i gsc"
    else
      res suspend gsc-firmware ok "GPU GSC firmware: ChromeOS's 102.1.15.2024, which loads on Meteor Lake Chromebooks"
    fi
  elif (( idle == 1 )); then
    res suspend gsc-firmware warn "The GPU's media engine never idles, which keeps sleep from reaching S0ix" \
      "Unless a video is playing, the GSC firmware probably failed to load: sudo journalctl -k -b | grep -i gsc. See playbooks/suspend.md."
  fi
}
