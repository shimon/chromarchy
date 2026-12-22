# shellcheck shell=bash
# Globals here are used by the other files bin/chromarchy sources.
# shellcheck disable=SC2034
# Shared helpers for the chromarchy command. Sourced by bin/chromarchy.

# Every read of /sys, /proc and /dev goes through $R so tests can point the
# probes at a fake machine (tests/run builds one). Empty on a real machine.
R=${CHROMARCHY_SYSROOT:-}

CHROMARCHY_VERSION=$(cat "$CHROMARCHY_HOME/VERSION" 2>/dev/null || echo unknown)
STATE_DIR=${CHROMARCHY_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/chromarchy}
CACHE_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/chromarchy
UPSTREAM=${CHROMARCHY_UPSTREAM:-shimon/chromarchy}

if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  C_G=$'\e[32m' C_Y=$'\e[33m' C_R=$'\e[31m' C_B=$'\e[1m' C_D=$'\e[2m' C_N=$'\e[0m'
else
  C_G="" C_Y="" C_R="" C_B="" C_D="" C_N=""
fi

say()  { printf '%s\n' "$*"; }
err()  { printf '%schromarchy:%s %s\n' "$C_R" "$C_N" "$*" >&2; }
die()  { err "$*"; exit 1; }
head1() { printf '\n%s%s%s\n' "$C_B" "$*" "$C_N"; }
have() { command -v "$1" >/dev/null 2>&1; }
readf() { cat "$R$1" 2>/dev/null; }
exists() { [[ -e $R$1 ]]; }
# upower_limit_supported -> true | false, or nothing when UPower does not say.
upower_limit_supported() {
  have busctl || return 0
  busctl get-property org.freedesktop.UPower /org/freedesktop/UPower/devices/battery_BAT0 \
    org.freedesktop.UPower.Device ChargeThresholdSupported 2>/dev/null | awk '$1 == "b" {print $2}' || true
}

# Interactive questions read the terminal, so they work under `curl | bash`.
# CHROMARCHY_ASSUME=yes|no answers every question (used by --yes and tests).
tty_ok() { [[ -z ${CHROMARCHY_ASSUME:-} ]] && { : </dev/tty; } 2>/dev/null; }
ask_yn() { # ask_yn "Question" default(y|n)
  local q=$1 def=${2:-n} a
  if [[ -n ${CHROMARCHY_ASSUME:-} ]]; then [[ $CHROMARCHY_ASSUME == yes ]]; return; fi
  tty_ok || { [[ $def == y ]]; return; }
  printf '%s %s ' "$q" "$([[ $def == y ]] && echo '[Y/n]' || echo '[y/N]')" >/dev/tty
  read -r a </dev/tty || a=""
  a=${a:-$def}
  [[ $a == [yY]* ]]
}
ask_text() { # ask_text "Prompt" -> answer on stdout (empty when not interactive)
  local a=""
  tty_ok || return 0
  printf '%s ' "$1" >/dev/tty
  read -r a </dev/tty || a=""
  printf '%s' "$a"
}

ensure_jq() {
  have jq || die "jq is required: sudo pacman -S --needed jq"
}

state_init() { mkdir -p "$STATE_DIR/history"; }

now_iso() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# Compare dotted versions: ver_ge 6.19.2 6.19 -> true
ver_ge() { [[ $(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1) == "$2" ]]; }

# Run something as root, once the user has agreed. Never used by check or plan.
as_root() {
  if (( EUID == 0 )); then "$@"; else sudo "$@"; fi
}

# root_ready: make sure sudo has the password cached before a step that needs
# root, so a long build is not thrown away when the user is away from the
# keyboard. sudo's own password prompt times out (passwd_timeout, 5 minutes by
# default); when it does, or the password is wrong three times, show a big
# warning and wait with no time limit until the user is back, then ask again.
# Returns 1 only when the user gives up (or there is no terminal to ask on).
root_ready() {
  (( EUID == 0 )) && return 0
  sudo -n true 2>/dev/null && return 0
  local a
  while :; do
    sudo -v && return 0
    # No terminal (or --no): nobody to wait for.
    [[ ${CHROMARCHY_ASSUME:-} != no ]] && { : </dev/tty; } 2>/dev/null || return 1
    {
      printf '\a\n%s' "$C_R$C_B"
      printf '%s\n' \
        '################################################################' \
        '##                                                            ##' \
        '##   WARNING: sudo did not get your password.                 ##' \
        '##   Nothing has been installed yet, and your build is kept.  ##' \
        '##                                                            ##' \
        '################################################################'
      printf '%s\n' "$C_N"
      printf 'This prompt does not time out. Press Enter to try sudo again\n'
      printf 'and continue where you left off, or type q and Enter to stop. '
    } >/dev/tty
    read -r a </dev/tty || return 1
    [[ $a == [qQ]* ]] && return 1
  done
}

# backup_file <path>: copy to <path>.chromarchy-bak.<stamp> (if it exists) and print the backup path.
backup_file() {
  local f=$1 b
  [[ -e $f ]] || return 0
  b="$f.chromarchy-bak.$(date +%Y%m%d%H%M%S.%N)"
  cp -p "$f" "$b" && say "   backup: $b"
}

# restore_latest_backup <path>: put back the newest backup; fails when there is none.
restore_latest_backup() {
  local f=$1 b
  b=$(compgen -G "$f.chromarchy-bak.*" | sort | tail -1)
  [[ -n $b ]] || { err "no backup of $f"; return 1; }
  cp -p "$b" "$f" && say "   restored $f from $b"
}
