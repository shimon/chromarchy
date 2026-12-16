# shellcheck shell=bash
# Helpers for fix scripts (fixes/<id>/check, apply, revert). Source with:
#   source "$CHROMARCHY_HOME/lib/fixlib.sh"
# Scripts run as the user; use as_root for the steps that need it.

: "${CHROMARCHY_HOME:?fix scripts are run by chromarchy}"
# shellcheck source=lib/common.sh
source "$CHROMARCHY_HOME/lib/common.sh"
# shellcheck source=lib/pkg.sh
source "$CHROMARCHY_HOME/lib/pkg.sh"

FIX_DIR=${CHROMARCHY_FIX_DIR:-}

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

# fix_json <jq filter>: read this fix's metadata.
fix_json() { jq -r "$1" "$FIX_DIR/fix.json"; }
