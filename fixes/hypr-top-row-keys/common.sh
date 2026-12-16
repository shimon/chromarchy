# shellcheck shell=bash disable=SC2034 source-path=SCRIPTDIR
# Shared by check, apply and revert of hypr-top-row-keys. The bindings now come
# from `chromarchy keys` (lib/keys.sh); this fix is its default map.

# shellcheck source=../../lib/keys.sh
source "$CHROMARCHY_HOME/lib/keys.sh"

# Bound by chromarchy keys, by an old version of this fix, or by the owner.
top_row_bound() {
  keys_installed && return 0
  if hypr_live; then
    hyprctl binds 2>/dev/null | grep -qE 'key: XF86(FullScreen|LaunchA)$' && return 0
  fi
  cat "$KEYS_CFG"/hypr/*.lua 2>/dev/null | grep -qF -e "${KEYS_OLD_MARKERS[0]}" -e "${KEYS_OLD_MARKERS[1]}" && return 0
  cat "$KEYS_CFG"/hypr/*.lua 2>/dev/null | grep -qE '^[^-]*"(SHIFT \+ )?XF86(FullScreen|LaunchA)"'
}
