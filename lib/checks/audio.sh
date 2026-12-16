# shellcheck shell=bash
# Audio: speaker safety first, then the sound card, UCM profile and PipeWire
# devices. Never plays a sound; a report asks the owner whether they heard it.

module_loaded() { [[ -d $R/sys/module/$1 ]]; }

# Cards as "index id name" lines from /proc/asound/cards.
asound_cards() {
  sed -n 's/^ *\([0-9]*\) \[\([^] ]*\) *\]: \(.*\)$/\1 \2 \3/p' "$R/proc/asound/cards" 2>/dev/null
}

# PipeWire's view, through pactl (pipewire-pulse) or wpctl.
pw_dump() {
  if have pactl; then
    LC_ALL=C pactl list sinks 2>/dev/null
    LC_ALL=C pactl list sources 2>/dev/null
  elif have wpctl; then
    wpctl status 2>/dev/null
  fi
}

check_audio() {
  # --- Speaker safety ---------------------------------------------------------
  # MAX98357A has no volume limiter: on the AVS driver, loud audio can burn the
  # speakers. The AVS machine driver for it must stay blacklisted.
  if has_tag max98357a; then
    if module_loaded snd_soc_avs_max98357a; then
      res speakers speaker-safety fail "MAX98357A speaker amp is driven by AVS, which has no volume limiter: loud audio can damage the speakers" \
        "Turn the volume down now. Fix available: speaker-guard-avs-max98357a (chromarchy plan)."
    elif module_loaded snd_soc_avs; then
      res speakers speaker-safety ok "AVS driver loaded, MAX98357A speaker driver kept off (speakers disabled for safety)"
    else
      res speakers speaker-safety ok "MAX98357A amp is not on the AVS driver"
    fi
  fi

  # --- Sound card ---------------------------------------------------------------
  local cards real
  cards=$(asound_cards)
  real=$(grep -viE ' (HDA-Intel|HDMI|USB-Audio|Loopback|Dummy)' <<<"$cards" | grep -v '^$' || true)
  if [[ -z $cards ]]; then
    res speakers sound-card fail "No sound cards at all" \
      "The audio DSP did not start. Check sof-firmware is installed and see: journalctl -k -b | grep -i sof"
    res headphones sound-card fail "No sound card"
    res microphone sound-card fail "No sound card"
    if journalctl -k -b 2>/dev/null | grep -q 'CSE_IPC_RESET_PHASE_1, waiting for: CSE_CSR'; then
      res speakers intel-me fail "Intel ME is disabled, so the audio DSP cannot boot" \
        "Re-enable ME/CSE in the firmware settings."
    fi
    return 0
  fi
  if [[ -z $real ]]; then
    res speakers sound-card fail "Only HDMI/USB sound cards; the internal audio card did not load" \
      "See journalctl -k -b | grep -iE 'sof|avs|snd'. On $ID_PLATFORM, chromarchy plan lists the audio fix if there is one."
    res headphones sound-card fail "Internal audio card did not load"
    res microphone sound-card fail "Internal audio card did not load"
    return 0
  fi
  local idx cid cname
  read -r idx cid cname <<<"$(head -1 <<<"$real")"
  res speakers sound-card ok "Internal sound card: ${cname} (card ${idx})"
  if [[ $cid == sof* && ! -d $R/usr/lib/firmware/intel/sof && ! -d $R/usr/lib/firmware/intel/sof-ipc4 && ! -d $R/lib/firmware/intel/sof ]]; then
    res speakers sof-firmware warn "SOF firmware directory not found" "sudo pacman -S sof-firmware"
  fi

  # --- UCM profile ----------------------------------------------------------------
  # Without a UCM profile PipeWire shows only "Dummy Output" or a raw Pro Audio device.
  local ucm_name=${cname%% - *}
  if have alsaucm; then
    if alsaucm -c "hw:$idx" list _verbs >/dev/null 2>&1 || alsaucm -c "$ucm_name" list _verbs >/dev/null 2>&1; then
      res speakers ucm ok "UCM profile found for ${ucm_name}"
    else
      res speakers ucm fail "No UCM profile for ${ucm_name}" \
        "PipeWire cannot route speakers or headphones without it. chromarchy plan shows the audio fix for $ID_PLATFORM."
    fi
  else
    res speakers ucm unknown "alsaucm not installed, cannot check the UCM profile" "sudo pacman -S alsa-utils"
  fi

  # --- Alder Lake internal mics need dmic_num=4 ---------------------------------------
  if [[ $ID_PLATFORM == adl ]]; then
    local dmic
    dmic=$(readf /sys/module/snd_sof_intel_hda_generic/parameters/dmic_num)
    if [[ $dmic == 4 ]]; then
      res microphone dmic ok "Internal mic array set to 4 channels (dmic_num=4)"
    else
      res microphone dmic warn "dmic_num is '${dmic:-unset}': internal mics may not be detected" \
        "Alder Lake has no NHLT table; the audio fix sets snd_sof_intel_hda_generic dmic_num=4."
    fi
  fi

  # --- Internal mics muted in the mixer --------------------------------------------
  # Seen on screebo (MTL, rt5682): the IPC4 topology adds 'Dmic0 Capture Switch',
  # which starts off, so the built-in mics record pure silence.
  if have amixer; then
    local dsw
    dsw=$(amixer -c "$idx" cget name='Dmic0 Capture Switch' 2>/dev/null | sed -n 's/^ *: values=//p')
    if [[ -n $dsw && $dsw != *on* ]]; then
      res microphone dmic-switch fail "Internal mics are switched off in the mixer (Dmic0 Capture Switch: $dsw)" \
        "Test: amixer -c $idx cset name='Dmic0 Capture Switch' on"
    elif [[ -n $dsw ]]; then
      res microphone dmic-switch ok "Internal mic switch is on"
    fi
  fi

  # --- Redrix: amp current limit from the UCM BootSequence ---------------------------------
  if [[ $ID_BOARD == redrix && $cid == sofrt5682 ]] && have amixer; then
    local ctl val lim
    ctl=$(amixer -c "$idx" cget name='Left Current Limit' 2>/dev/null)
    val=$(sed -n 's/.*: values=//p' <<<"$ctl")
    lim=$(sed -n "s/.*Item #${val:-x} '\\(.*\\)'.*/\\1/p" <<<"$ctl")
    if [[ $lim == "2.20A" ]]; then
      res speakers amp-limit ok "Speaker amp current limit 2.20 A (REDRIX UCM boot settings applied)"
    elif [[ -n $lim ]]; then
      res speakers amp-limit warn "Speaker amp current limit is $lim, not the REDRIX profile's 2.20 A" \
        "Run 'sudo alsactl init && sudo alsactl store' to apply the profile's amp limits."
    fi
  fi

  # --- PipeWire devices ------------------------------------------------------------------
  local pw
  pw=$(pw_dump)
  if [[ -z $pw ]]; then
    res speakers pipewire unknown "Could not ask PipeWire (no pactl or wpctl, or no user session)" \
      "Run chromarchy check from your desktop session."
    return 0
  fi
  if grep -q 'Dummy Output' <<<"$pw" && ! grep -qiE 'speaker|headphone' <<<"$pw"; then
    res speakers pipewire fail "PipeWire only has 'Dummy Output'" \
      "UCM missing or WirePlumber not restarted (systemctl --user restart wireplumber)."
    res headphones pipewire fail "PipeWire only has 'Dummy Output'"
    res microphone pipewire fail "No internal microphone in PipeWire"
    return 0
  fi
  if grep -qiE '\[Out\] Speaker|Speaker' <<<"$pw"; then
    res speakers pipewire ok "PipeWire has a Speaker output"
  else
    res speakers pipewire fail "No Speaker output in PipeWire" \
      "The card loaded but the UCM profile exposes no speaker device."
  fi
  if grep -qiE 'Headphone|Headset' <<<"$pw"; then
    res headphones pipewire ok "PipeWire has a Headphones output"
  else
    res headphones pipewire warn "No Headphones output in PipeWire" \
      "Some profiles only show it with headphones plugged in. Plug them in and run the check again."
  fi
  # The headset jack's mic does not count: we want the built-in array, which
  # UCM exposes as Mic1/Mic2 ("Internal Microphone" / "Digital Microphone").
  local mics
  mics=$(grep -iE 'mic' <<<"$pw" | grep -viE 'monitor|headset|headphone' || true)
  if grep -qiE 'internal mic|digital mic|mic1|mic2|dmic' <<<"$mics"; then
    res microphone pipewire ok "PipeWire has the internal microphone"
  elif grep -qiE 'headset mic' <<<"$pw"; then
    res microphone pipewire fail "Only the headset jack's microphone; the internal mic array is missing" \
      "UCM did not set up the built-in mics (DMIC PCM 99). Often fixed by snd_sof_intel_hda_generic dmic_num=4."
  else
    res microphone pipewire fail "No internal microphone in PipeWire"
  fi
}
