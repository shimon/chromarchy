# shellcheck shell=bash
# Firmware, board, kernel and distribution.

check_system() {
  local bios kernel family
  bios=$(jq -r .firmware.version <<<"$ID_JSON")
  family=$(jq -r .family <<<"$ID_JSON")
  kernel=$(jq -r .software.kernel <<<"$ID_JSON")

  if [[ -d $CHROMARCHY_HOME/boards/$ID_BOARD ]]; then
    res system board ok "Board ${ID_BOARD} is in the Chromarchy gallery"
  elif [[ -n $ID_BOARD ]]; then
    res system board info "Board '${ID_BOARD}' has no gallery page yet" \
      "Your report will create the first entry for it."
  fi
  if [[ -z $ID_PLATFORM ]]; then
    res system platform warn "Could not tell the SoC platform (product family '${family}')" \
      "Platform fixes (audio) will not be offered. Is this a Chromebook on MrChromebox firmware?"
  else
    res system platform info "Platform: ${ID_PLATFORM} (${family:-unknown} family)"
  fi

  if [[ $bios == MrChromebox* ]]; then
    local fw_state fw_installed fw_latest
    IFS=$'\x1f' read -r fw_state fw_installed fw_latest <<<"$(firmware_update "$bios" "$ID_BOARD")"
    res system firmware ok "MrChromebox UEFI firmware ${bios#MrChromebox-}$([[ $fw_state == current ]] && echo ' (latest)')"
    # Only ever info: older firmware is not a fault, and upgrading is the owner's call.
    if [[ $fw_state == update ]]; then
      res system firmware-update info "Newer MrChromebox firmware is available: ${fw_latest} (this machine has ${fw_installed})" \
        "For the upgrade steps, run: chromarchy fix firmware"
    elif [[ $fw_state == unknown ]]; then
      res system firmware-update info "Could not look up the latest MrChromebox firmware (offline?)"
    fi
  elif [[ -n $bios ]]; then
    res system firmware warn "Firmware is '${bios}', not MrChromebox UEFI" \
      "Chromarchy is built for MrChromebox's UEFI Full ROM: https://docs.mrchromebox.tech/"
  fi

  case $ID_PLATFORM in
    skl | kbl | apl | bsw | byt | bdw | st | pco | czn | mdn)
      res system platform-support warn "Chromarchy has no fixes for the ${ID_PLATFORM} platform yet" \
        "Checks still run. See https://docs.chrultrabook.com/ for known issues on this platform." ;;
  esac

  local kver=${kernel%%-*}
  if ver_ge "$kver" 6.19; then
    res system kernel ok "Kernel ${kernel}"
  else
    res system kernel warn "Kernel ${kernel} is older than 6.19" \
      "Chromebook support improves with each kernel; update with: sudo pacman -Syu"
  fi

  if grep -qsi omarchy "$R/etc/os-release" || have omarchy-version; then
    local ov
    ov=$(jq -r .software.omarchy <<<"$ID_JSON")
    res system distro ok "Omarchy ${ov:-(version unknown)}"
  else
    res system distro info "Not Omarchy: checks run, but fixes are tested on Omarchy only"
  fi

  if [[ $(readf /sys/class/dmi/id/sys_vendor) != Google && -n $(readf /sys/class/dmi/id/sys_vendor) ]]; then
    res system vendor info "DMI vendor is '$(readf /sys/class/dmi/id/sys_vendor)' (stock firmware or not a Chromebook?)"
  fi

  # Thermals: thermald's automatic DPTF import lowers PL1 on some boards.
  local pl1 pl1w
  pl1=$(readf /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw)
  if [[ -n $pl1 ]]; then
    pl1w=$(( pl1 / 1000000 ))
    res system power-limit info "CPU sustained power limit (PL1) ${pl1w} W"
  fi
  if have systemctl && [[ $(systemctl is-active thermald 2>/dev/null) == active ]]; then
    local exec_start
    exec_start=$(systemctl show thermald -p ExecStart --value 2>/dev/null)
    if [[ $exec_start == *--config-file=* ]]; then
      res system thermald ok "thermald uses an explicit config, not the ChromeOS DPTF tables"
    elif [[ -e $R/run/thermald/thermal-conf.xml.auto ]]; then
      if [[ -f $CHROMARCHY_HOME/fixes/thermald-package-guard/fix.json ]] &&
         jq -e --arg b "$ID_BOARD" '.applies_to.board | index($b)' "$CHROMARCHY_HOME/fixes/thermald-package-guard/fix.json" >/dev/null; then
        res system thermald warn "thermald applies the ChromeOS DPTF tables, which can hold PL1 below the firmware default" \
          "Fix available: thermald-package-guard (see chromarchy plan)."
      else
        res system thermald info "thermald applies the ChromeOS DPTF tables (thermal-conf.xml.auto)" \
          "On redrix these held PL1 at 13 W under load. Watch PL1 under sustained load if performance seems low."
      fi
    fi
  fi
}
