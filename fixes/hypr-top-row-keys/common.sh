# shellcheck shell=bash disable=SC2034
# Shared by check, apply and revert of hypr-top-row-keys.

CFG=${XDG_CONFIG_HOME:-$HOME/.config}
BINDINGS=$CFG/hypr/bindings.lua
MARKER="-- chromarchy: Chromebook top row"
OLD_MARKER="-- omarchy-redrix: Chromebook top row"

hypr_running() { have hyprctl && [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; }

# Bindings can live in any file under ~/.config/hypr (e.g. local.lua), so ask
# the running compositor when possible and otherwise search every file.
top_row_bound() {
  if hypr_running; then
    hyprctl binds 2>/dev/null | grep -qE 'key: XF86(FullScreen|LaunchA)$' && return 0
  fi
  cat "$CFG"/hypr/*.lua 2>/dev/null | grep -qF -e "$MARKER" -e "$OLD_MARKER" && return 0
  cat "$CFG"/hypr/*.lua 2>/dev/null | grep -qE '^[^-]*"(SHIFT \+ )?XF86(FullScreen|LaunchA)"'
}

# Reload Hyprland; on config errors put back $1 (a backup) and fail.
reload_or_rollback() {
  local backup=$1 errors
  hypr_running || return 0
  hyprctl reload >/dev/null
  errors=$(hyprctl configerrors 2>/dev/null || true)
  if [[ -n $errors && $errors != *"no errors"* ]]; then
    say "   Hyprland reported config errors; restoring the backup:"
    say "$errors"
    cp -p "$backup" "$BINDINGS"
    hyprctl reload >/dev/null
    return 1
  fi
  say "   Hyprland reloaded without errors."
}
