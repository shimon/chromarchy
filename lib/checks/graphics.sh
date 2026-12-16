# shellcheck shell=bash
# Display, backlight, GPU driver, VA-API video decode and browser flags.

check_display() {
  local c found=0
  for c in "$R"/sys/class/drm/card*-eDP-*; do
    [[ -e $c/status ]] || continue
    found=1
    if [[ $(cat "$c/status") == connected ]]; then
      res display panel ok "Internal panel connected (${c##*-eDP-} eDP)"
    else
      res display panel fail "Internal panel reports '$(cat "$c/status")'"
    fi
    break
  done
  (( found )) || res display panel unknown "No eDP connector found in /sys/class/drm"
  if compgen -G "$R/sys/class/backlight/*" >/dev/null; then
    local b
    b=$(basename "$(compgen -G "$R/sys/class/backlight/*" | head -1)")
    res display backlight ok "Backlight control: $b"
  else
    res display backlight fail "No backlight device: brightness keys will not work" \
      "Look for i915/xe errors in: journalctl -k -b | grep -iE 'backlight|i915|xe'"
  fi
}

# Chromium reads one --enable-features line; a second one silently wins.
flags_line() { grep '^--enable-features=' "$1" 2>/dev/null | tail -n1; }

check_gpu() {
  local drv="" c
  for c in "$R"/sys/class/drm/card[0-9]; do
    [[ -e $c/device/driver ]] || continue
    drv=$(basename "$(readlink "$c/device/driver")")
    break
  done
  if [[ -n $drv ]]; then
    res gpu_video driver ok "GPU driver: $drv"
  else
    res gpu_video driver fail "No GPU driver bound" "See journalctl -k -b | grep -iE 'i915|xe|amdgpu'"
  fi

  if have vainfo; then
    local va n
    va=$(vainfo 2>&1)
    n=$(grep -c 'VAEntrypointVLD' <<<"$va" || true)
    if (( n > 0 )); then
      local drvname
      drvname=$(sed -n 's/.*Driver version: //p' <<<"$va" | head -1)
      res gpu_video vaapi ok "VA-API decodes ${n} profiles (${drvname:-driver unknown})"
    else
      res gpu_video vaapi fail "VA-API lists no decode profiles" \
        "On Intel: sudo pacman -S intel-media-driver (or libva-intel-driver on older chips)."
    fi
  else
    res gpu_video vaapi unknown "vainfo not installed, cannot test video decode" "sudo pacman -S libva-utils"
  fi

  local cfg=${XDG_CONFIG_HOME:-$HOME/.config} f label line n
  for f in chromium:chromium-flags.conf google-chrome-stable:chrome-flags.conf; do
    have "${f%%:*}" || continue
    label=${f%%:*}; label=${label/google-chrome-stable/Chrome}; label=${label/chromium/Chromium}
    if [[ ! -f $cfg/${f#*:} ]]; then
      res gpu_video browser-flags warn "$label: no ${f#*:}, so videos decode on the CPU" \
        "Fix available: browser-video-flags."
      continue
    fi
    n=$(grep -c '^--enable-features=' "$cfg/${f#*:}" || true)
    (( n > 1 )) && res gpu_video browser-flags warn "$label: $n --enable-features lines; only the last one counts" \
      "Fix available: browser-video-flags merges them."
    line=$(flags_line "$cfg/${f#*:}")
    if [[ $line == *AcceleratedVideoDecodeLinuxGL* ]]; then
      res gpu_video browser-flags ok "$label: VA-API video decode enabled"
    else
      res gpu_video browser-flags warn "$label: VA-API video decode not enabled; videos decode on the CPU" \
        "Fix available: browser-video-flags."
    fi
  done
}
