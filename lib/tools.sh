# shellcheck shell=bash
# Recommended tools: commands from other packages that some checks use. When
# one is missing, its checks are skipped (they show [ ?? ]), so chromarchy
# warns before a check, says which packages bring them and why, and offers to
# install them. Installing is the only step here that changes the system, and
# it runs only after the owner says yes at the terminal.

# One line per tool: commands|package|why|tag
#   commands  space-separated; any one of them is enough
#   tag       only recommended on machines with this identify tag (empty = all)
RECOMMENDED_TOOLS=(
  "alsaucm|alsa-utils|checks the sound card's UCM profile, without which speakers and headphones cannot be routed|"
  "amixer|alsa-utils|reads the mixer: the internal microphone switch and the speaker amp limits|"
  "pactl wpctl|libpulse|asks PipeWire which speakers, headphones and microphones it can use|"
  "vainfo|libva-utils|tests GPU video decode (VA-API)|"
  "fprintd-list|fprintd|checks that the fingerprint reader is seen and a finger is enrolled|cros_fp"
)

TOOLS_CHECKED=0  # warn at most once per run (main -> fix -> verify checks twice)

# tools_missing [TAGS] -> "commands|package|why" lines for tools not installed.
# TAGS is the identify tag list, space-separated; empty means skip tagged tools.
tools_missing() {
  local tags=" ${1:-} " line cmds pkg why tag c found
  for line in "${RECOMMENDED_TOOLS[@]}"; do
    IFS='|' read -r cmds pkg why tag <<<"$line"
    [[ -n $tag && $tags != *" $tag "* ]] && continue
    found=0
    for c in $cmds; do have "$c" && { found=1; break; }; done
    (( found )) || printf '%s|%s|%s\n' "$cmds" "$pkg" "$why"
  done
}

tools_packages() { # missing lines on stdin -> unique package names, one line
  cut -d'|' -f2 | awk '!seen[$0]++' | paste -sd' '
}

tools_install_cmd() { # PACKAGES -> the install command to show and run
  printf '%spacman -S --needed %s' "$( (( EUID == 0 )) || echo 'sudo ')" "$1"
}

# tools_details MISSING: what each package is for, and how to install them.
tools_details() {
  local missing=$1 pkg cmds why
  head1 "Recommended tools that are missing" >&2
  while read -r pkg; do
    [[ -z $pkg ]] && continue
    printf '  %s%s%s\n' "$C_B" "$pkg" "$C_N" >&2
    while IFS='|' read -r cmds _ why; do
      printf '    %s: %s\n' "${cmds// / or }" "$why" >&2
    done < <(awk -F'|' -v p="$pkg" '$2 == p' <<<"$missing")
  done < <(cut -d'|' -f2 <<<"$missing" | awk '!seen[$0]++')
  printf '\nInstall them with:\n  %s\n' "$(tools_install_cmd "$(tools_packages <<<"$missing")")" >&2
}

# tools_warn [TAGS] [--no-prompt]: warn about missing recommended tools and,
# at a terminal, offer details and the install. Output goes to stderr so
# --json stays clean. Never fails the caller.
tools_warn() {
  local tags=${1:-} prompt=1 missing pkgs n
  [[ ${2:-} == --no-prompt ]] && prompt=0
  (( TOOLS_CHECKED )) && return 0
  TOOLS_CHECKED=1
  [[ -n ${CHROMARCHY_NO_TOOLS_WARNING:-} ]] && return 0
  missing=$(tools_missing "$tags")
  [[ -z $missing ]] && return 0
  pkgs=$(tools_packages <<<"$missing")
  n=$(wc -w <<<"$pkgs")
  printf '%s[WARN]%s Some recommended tools are missing (%s), so some checks will be skipped.\n' \
    "$C_Y" "$C_N" "$(cut -d'|' -f1 <<<"$missing" | sed 's/ / or /g' | paste -sd, | sed 's/,/, /g')" >&2
  if (( ! prompt )) || ! tty_ok; then
    printf '       Run "chromarchy tools" to see why they matter and install them (%s package%s).\n' \
      "$n" "$( (( n == 1 )) || echo s)" >&2
    return 0
  fi
  ask_yn "See which packages they come from and why they are needed?" y || {
    printf '       Later: chromarchy tools\n' >&2
    return 0
  }
  tools_offer_install "$missing"
  return 0
}

# tools_offer_install MISSING: show details, then ask to run the install command now.
tools_offer_install() {
  local missing=$1 pkgs
  pkgs=$(tools_packages <<<"$missing")
  tools_details "$missing"
  printf '\n' >&2
  if ask_yn "Run this now?" y; then
    # shellcheck disable=SC2086 # one word per package
    if have pacman && as_root pacman -S --needed $pkgs; then
      say "Installed. The checks that needed them will run now." >&2
    else
      err "install did not finish; the checks that need these tools will be skipped"
    fi
  else
    say "Nothing installed. The checks that need these tools will be skipped." >&2
  fi
}

# chromarchy tools: list every recommended tool, then offer to install the missing ones.
cmd_tools() {
  [[ ${1:-} == -h || ${1:-} == --help ]] && { say "Usage: chromarchy tools"; return 0; }
  local tags line cmds pkg why tag c found missing
  tags=$(jq -r '.tags | join(" ")' <<<"$(identify_json)")
  head1 "Recommended tools (some checks are skipped without them)"
  for line in "${RECOMMENDED_TOOLS[@]}"; do
    IFS='|' read -r cmds pkg why tag <<<"$line"
    [[ -n $tag && " $tags " != *" $tag "* ]] && continue
    found=""
    for c in $cmds; do have "$c" && { found=$c; break; }; done
    if [[ -n $found ]]; then
      printf '  %s[ OK ]%s %s (%s): %s\n' "$C_G" "$C_N" "$found" "$pkg" "$why"
    else
      printf '  %s[MISS]%s %s (%s): %s\n' "$C_Y" "$C_N" "${cmds// / or }" "$pkg" "$why"
    fi
  done
  missing=$(tools_missing "$tags")
  if [[ -z $missing ]]; then
    say ""
    say "All recommended tools are installed."
    return 0
  fi
  say ""
  if tty_ok; then
    tools_offer_install "$missing"
  else
    printf 'Install them with:\n  %s\n' "$(tools_install_cmd "$(tools_packages <<<"$missing")")"
  fi
}
