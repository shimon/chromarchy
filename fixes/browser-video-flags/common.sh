# shellcheck shell=bash disable=SC2034
# Shared by check, apply and revert of browser-video-flags.

STATE=${CHROMARCHY_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/chromarchy}
CFG=${XDG_CONFIG_HOME:-$HOME/.config}
CREATED_LIST=$STATE/browser-video-flags.created   # flag files this fix created

machine_tags() {
  if [[ -n ${CHROMARCHY_TAGS:-} ]]; then
    printf '%s\n' "$CHROMARCHY_TAGS"
  elif [[ -f $STATE/latest.json ]]; then
    jq -r '.machine.tags // [] | join(" ")' "$STATE/latest.json" 2>/dev/null
  fi
}

# The features this machine needs, one per line.
wanted_features() {
  printf '%s\n' AcceleratedVideoDecodeLinuxGL AcceleratedVideoDecodeLinuxZeroCopyGL AcceleratedVideoEncoder
  # MIPI webcams only work in browsers through PipeWire.
  [[ " $(machine_tags) " == *" mipi_camera "* ]] && echo WebRtcPipeWireCamera
  return 0
}

# "binary:flags-file" for each installed browser.
browser_files() {
  have chromium && echo "chromium:$CFG/chromium-flags.conf"
  have google-chrome-stable && echo "google-chrome-stable:$CFG/chrome-flags.conf"
  return 0
}

# The features currently enabled (Chromium honours only the last line).
current_features() {
  grep '^--enable-features=' "$1" 2>/dev/null | tail -n1 | sed 's/^--enable-features=//' | tr ',' '\n' | sed '/^$/d'
}

# True when $1 enables every wanted feature on a single --enable-features line.
flags_ok() {
  local f=$1 cur want
  [[ -f $f ]] || return 1
  [[ $(grep -c '^--enable-features=' "$f") == 1 ]] || return 1
  cur=$(current_features "$f")
  while IFS= read -r want; do
    grep -qxF "$want" <<<"$cur" || return 1
  done < <(wanted_features)
}
