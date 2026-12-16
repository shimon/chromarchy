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

# fix_json <jq filter>: read this fix's metadata.
fix_json() { jq -r "$1" "$FIX_DIR/fix.json"; }
