# shellcheck shell=bash
# chromarchy plan / fix / revert / verify.
#
# A fix is fixes/<id>/fix.json plus optional check, apply and revert scripts
# (see docs/fixes.md). Matching is pure data (applies_to against identify);
# the check script then says whether this machine still needs it.

FIXES_DIR=${CHROMARCHY_FIXES_DIR:-$CHROMARCHY_HOME/fixes}

# Run one of a fix's scripts with the documented environment.
fix_script() { # fix_script <id> <check|apply|revert>
  local dir=$FIXES_DIR/$1
  [[ -n ${FIX_IDENT:-} ]] || FIX_IDENT=$(identify_json)
  CHROMARCHY_HOME=$CHROMARCHY_HOME CHROMARCHY_SYSROOT=${CHROMARCHY_SYSROOT:-} \
    CHROMARCHY_FIX_DIR=$dir CHROMARCHY_STATE=$STATE_DIR \
    CHROMARCHY_TAGS="$(jq -r '.tags | join(" ")' <<<"$FIX_IDENT")" \
    CHROMARCHY_BOARD="$(jq -r .board <<<"$FIX_IDENT")" \
    CHROMARCHY_PLATFORM="$(jq -r .platform <<<"$FIX_IDENT")" \
    bash "$dir/$2"
}

# all_fixes_json -> array of every fix.json, with .dir added
all_fixes_json() {
  local f
  local -a files=()
  for f in "$FIXES_DIR"/*/fix.json; do [[ -f $f ]] && files+=("$f"); done
  (( ${#files[@]} )) || { echo '[]'; return; }
  jq -s '.' "${files[@]}"
}

# fix_state <fix-json> -> "state<US>reason", state: needed | done | na
fix_state() {
  local fj=$1 id dir out rc pkgdir
  id=$(jq -r .id <<<"$fj")
  dir=$FIXES_DIR/$id
  if [[ -f $dir/check ]]; then
    out=$(fix_script "$id" check 2>/dev/null); rc=$?
    out=$(head -1 <<<"$out")
    case $rc in
      0) printf 'done\x1f%s' "${out:-Not needed or already applied}" ;;
      1) printf 'needed\x1f%s' "$out" ;;
      2) printf 'na\x1f%s' "${out:-Not applicable}" ;;
      *) printf 'na\x1f%s' "Check script failed (exit $rc): ${out}" ;;
    esac
    return
  fi
  pkgdir=$(jq -r '.package_dir // empty' <<<"$fj")
  if [[ -n $pkgdir ]]; then
    local -a pkgs
    mapfile -t pkgs < <(jq -r '.packages[]?' <<<"$fj")
    if pkg_all_current "$pkgdir" "${pkgs[@]}"; then
      printf 'done\x1f%s' "Installed: ${pkgs[*]} $(pkgbuild_version "$CHROMARCHY_HOME/$pkgdir/PKGBUILD")"
    else
      printf 'needed\x1f%s' "Installs ${pkgs[*]} $(pkgbuild_version "$CHROMARCHY_HOME/$pkgdir/PKGBUILD")"
    fi
    return
  fi
  printf 'needed\x1f%s' ""
}

# plan_json <identify-json> -> array of fixes with .matches, .state, .reason, .group
plan_json() {
  local ident=$1 fixes out='[]' fj m st reason sr
  FIX_IDENT=$ident
  fixes=$(all_fixes_json)
  local n i
  n=$(jq length <<<"$fixes")
  for (( i = 0; i < n; i++ )); do
    fj=$(jq -c ".[$i]" <<<"$fixes")
    m=$(jq -n --argjson f "$fj" --argjson id "$ident" '
      ($f.applies_to // {}) as $a
      | (($a.platform // null) == null or ($a.platform | index($id.platform)) != null)
        and (($a.board // null) == null or ($a.board | index($id.board)) != null)
        and (($a.tags // null) == null or ([$a.tags[] | select(. as $t | $id.tags | index($t))] | length > 0))
        and (($a.not_tags // []) | all(. as $t | ($id.tags | index($t)) == null))')
    if [[ $m == true ]]; then
      sr=$(fix_state "$fj")
      st=${sr%%$'\x1f'*}; reason=${sr#*$'\x1f'}
    else
      st=na; reason="Not for this machine"
    fi
    out=$(jq -c --argjson f "$fj" --arg m "$m" --arg st "$st" --arg r "$reason" \
      '. + [$f + {matches: ($m == "true"), state: $st, reason: $r}]' <<<"$out")
  done
  jq '
    map(. + {group: (
      if .state == "na" then "not_applicable"
      elif .state == "done" then "applied"
      elif .kind == "tweak" then "tweak"
      elif .status == "experimental" then "experimental"
      else "repair" end)})
    | sort_by(.priority, .id)' <<<"$out"
}

print_fix_line() { # JSON fix on stdin
  jq -r '
    "  \(.id)  \(.title)",
    "      \([.feature,
             (if .needs_reboot then "needs reboot" else empty end),
             "risk " + (.risk // "?"),
             (if (.verified_on // []) | length > 0 then "verified on " + (.verified_on | join(", ")) else "not yet verified on hardware" end)
            ] | join("; "))",
    (if .reason != "" then "      \(.reason)" else empty end)'
}

print_plan() { # plan JSON on stdin
  local plan g title
  plan=$(cat)
  for g in repair experimental tweak applied not_applicable; do
    case $g in
      repair) title="Repairs (applied by: chromarchy fix)" ;;
      experimental) title="Experimental repairs (not verified yet; run one with: chromarchy fix <id>)" ;;
      tweak) title="Optional tweaks (run one with: chromarchy fix <id>)" ;;
      applied) title="Already applied or not needed" ;;
      not_applicable) title="Not applicable here" ;;
    esac
    local items
    if [[ $g == not_applicable ]]; then
      # Fixes for other machines are only counted; blocked ones show why.
      items=$(jq -c --arg g "$g" '.[] | select(.group == $g and .matches)' <<<"$plan")
      local others
      others=$(jq '[.[] | select(.matches | not)] | length' <<<"$plan")
      [[ -z $items && $others == 0 ]] && continue
      head1 "$title"
      [[ -n $items ]] && while IFS= read -r l; do print_fix_line <<<"$l"; done <<<"$items"
      (( others > 0 )) && say "  ($others fix(es) for other boards or platforms)"
      continue
    fi
    items=$(jq -c --arg g "$g" '.[] | select(.group == $g)' <<<"$plan")
    [[ -z $items ]] && continue
    head1 "$title"
    while IFS= read -r l; do print_fix_line <<<"$l"; done <<<"$items"
  done
  if [[ $(jq '[.[] | select(.group == "repair")] | length' <<<"$plan") == 0 ]]; then
    say ""
    say "No repairs to apply."
  fi
}

cmd_plan() {
  local as_json=0
  while (( $# )); do
    case $1 in
      --json) as_json=1 ;;
      -h | --help) say "Usage: chromarchy plan [--json]"; return 0 ;;
      *) die "plan: unknown option $1" ;;
    esac
    shift
  done
  local plan
  plan=$(plan_json "$(identify_json)")
  if (( as_json )); then printf '%s\n' "$plan"; else print_plan <<<"$plan"; fi
}

applied_file() { echo "$STATE_DIR/applied.json"; }
applied_json() { local f; f=$(applied_file); if [[ -f $f ]]; then cat "$f"; else echo '[]'; fi; }

record_applied() { # record_applied <fix-json>
  local fj=$1 ver pkgdir f
  state_init
  pkgdir=$(jq -r '.package_dir // empty' <<<"$fj")
  ver=$CHROMARCHY_VERSION
  [[ -n $pkgdir ]] && ver=$(pkgbuild_version "$CHROMARCHY_HOME/$pkgdir/PKGBUILD")
  f=$(applied_file)
  applied_json | jq --argjson fx "$fj" --arg t "$(now_iso)" --arg v "$ver" '
    map(select(.id != $fx.id)) + [{id: $fx.id, feature: $fx.feature, time: $t,
      packages: ($fx.packages // []), version: $v}]' >"$f.tmp" && mv "$f.tmp" "$f"
}

forget_applied() {
  local f; f=$(applied_file)
  [[ -f $f ]] || return 0
  jq --arg id "$1" 'map(select(.id != $id))' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
}

# confirm_speaker <id>: typed "yes" on the terminal, never assumed.
confirm_speaker() {
  local a
  if ! { : </dev/tty; } 2>/dev/null; then
    err "$1 changes speaker amplifier settings and needs a typed yes at a terminal; skipped"
    return 1
  fi
  printf '%s%s changes how the speaker amplifier is driven.%s Type yes to apply it: ' "$C_Y" "$1" "$C_N" >/dev/tty
  read -r a </dev/tty || a=""
  [[ $a == yes ]]
}

apply_one() { # apply_one <fix-json> -> 0 ok
  local fj=$1 id dir pkgdir sr st
  id=$(jq -r .id <<<"$fj")
  dir=$FIXES_DIR/$id
  head1 "Applying $id: $(jq -r .title <<<"$fj")"
  if [[ -f $dir/apply ]]; then
    fix_script "$id" apply || { err "$id: apply failed"; return 1; }
  else
    pkgdir=$(jq -r '.package_dir // empty' <<<"$fj")
    [[ -n $pkgdir ]] || { err "$id has no apply script and no package"; return 1; }
    local -a pkgs
    mapfile -t pkgs < <(jq -r '.packages[]?' <<<"$fj")
    pkg_build_install "$pkgdir" "${pkgs[@]}" || { err "$id: package install failed"; return 1; }
  fi
  sr=$(fix_state "$fj"); st=${sr%%$'\x1f'*}
  if [[ $st == needed ]]; then
    err "$id: applied, but its check still says it is needed (${sr#*$'\x1f'})"
    return 1
  fi
  record_applied "$fj"
  say "${C_G}-- $id applied${C_N}"
}

# verify_diff <before.json> <after.json>: per-feature before -> after.
verify_diff() {
  jq -r -n --slurpfile b "$1" --slurpfile a "$2" '
    ($b[0].features) as $bf | ($a[0].features) as $af
    | ([$bf, $af] | map(keys) | add | unique)[] as $f
    | select($f != "system")
    | ($bf[$f] // "-") as $x | ($af[$f] // "-") as $y
    | "  \($f | . + (" " * ([18 - length, 1] | max)))\($x) -> \($y)\(if $x != $y then "   *" else "" end)"'
}

cmd_verify() {
  [[ ${1:-} == -h || ${1:-} == --help ]] && { say "Usage: chromarchy verify"; return 0; }
  local before=${1:-$STATE_DIR/baseline.json} json after ident
  ident=$(identify_json)
  tools_warn "$(jq -r '.tags | join(" ")' <<<"$ident")"
  json=$(run_checks "$ident")
  save_check <<<"$json" >/dev/null
  print_check <<<"$json"
  after=$STATE_DIR/latest.json
  if [[ -f $before ]]; then
    head1 "Feature status: $( [[ $before == "$STATE_DIR/baseline.json" ]] && echo baseline || echo before ) -> now"
    verify_diff "$before" "$after"
  fi
}

cmd_fix() {
  local yes=0 firmware=0
  local -a ids=()
  while (( $# )); do
    case $1 in
      --yes | -y) yes=1 ;;
      -h | --help) say "Usage: chromarchy fix [--yes] [id...]"
        say "       chromarchy fix firmware   (prints the MrChromebox upgrade steps, runs none)"
        return 0 ;;
      -*) die "fix: unknown option $1" ;;
      firmware) firmware=1 ;;  # not a fix module: instructions only, even with --yes
      *) ids+=("$1") ;;
    esac
    shift
  done
  if (( firmware )); then
    firmware_instructions
    (( ${#ids[@]} )) || return 0
  fi
  local ident plan sel
  ident=$(identify_json)
  plan=$(plan_json "$ident")
  if (( ${#ids[@]} )); then
    local id
    for id in "${ids[@]}"; do
      [[ $(jq --arg id "$id" 'map(select(.id == $id)) | length' <<<"$plan") == 1 ]] || die "no fix named $id (see chromarchy plan)"
      [[ $(jq -r --arg id "$id" '.[] | select(.id == $id) | .matches' <<<"$plan") == true ]] || \
        die "$id does not apply to this machine"
    done
    sel=$(jq -c --args '[.[] | select(.id as $i | $ARGS.positional | index($i))]' "${ids[@]}" <<<"$plan")
    local skip
    skip=$(jq -r '.[] | select(.state != "needed") | "  \(.id): \(.reason)"' <<<"$sel")
    [[ -n $skip ]] && { say "Skipping, not needed or not applicable:"; say "$skip"; }
    sel=$(jq -c 'map(select(.state == "needed"))' <<<"$sel")
  else
    sel=$(jq -c 'map(select(.group == "repair"))' <<<"$plan")
  fi
  local n
  n=$(jq length <<<"$sel")
  if (( n == 0 )); then say "Nothing to apply."; return 0; fi

  head1 "Will apply"
  jq -c '.[]' <<<"$sel" | while IFS= read -r l; do print_fix_line <<<"$l"; done
  if (( ! yes )); then
    ask_yn "Apply these $n fix(es)?" n || { say "Nothing changed."; return 0; }
  fi

  local before
  before=$(mktemp)
  if [[ -f $STATE_DIR/latest.json ]]; then cp "$STATE_DIR/latest.json" "$before"
  else run_checks "$ident" >"$before"; fi

  local ok=0 failed=0 reboot=0 i fj
  for (( i = 0; i < n; i++ )); do
    fj=$(jq -c ".[$i]" <<<"$sel")
    if [[ $(jq -r '.confirm // empty' <<<"$fj") == speaker ]]; then
      confirm_speaker "$(jq -r .id <<<"$fj")" || { say "Skipped $(jq -r .id <<<"$fj")."; continue; }
    fi
    if apply_one "$fj"; then
      ok=$((ok + 1))
      [[ $(jq -r '.needs_reboot // false' <<<"$fj") == true ]] && reboot=1
    else
      failed=$((failed + 1))
    fi
  done
  head1 "Applied $ok, failed $failed"
  (( reboot )) && say "${C_Y}Reboot to finish, then run: chromarchy verify${C_N}"
  cmd_verify "$before"
  rm -f "$before"
  (( failed == 0 ))
}

cmd_revert() {
  [[ $# == 1 && $1 != -* ]] || { say "Usage: chromarchy revert <id>"; return 2; }
  local id=$1 dir fj pkgdir
  dir=$FIXES_DIR/$id
  [[ -f $dir/fix.json ]] || die "no fix named $id"
  fj=$(cat "$dir/fix.json")
  ask_yn "Revert $id ($(jq -r .title <<<"$fj"))?" n || { say "Nothing changed."; return 0; }
  if [[ -f $dir/revert ]]; then
    fix_script "$id" revert || die "$id: revert failed"
  else
    pkgdir=$(jq -r '.package_dir // empty' <<<"$fj")
    [[ -n $pkgdir ]] || die "$id has no revert script and no package"
    local -a pkgs
    mapfile -t pkgs < <(jq -r '.packages[]?' <<<"$fj")
    pkg_remove "${pkgs[@]}" || die "$id: package removal failed"
  fi
  forget_applied "$id"
  say "${C_G}-- $id reverted${C_N}"
  [[ $(jq -r '.needs_reboot // false' <<<"$fj") == true ]] && say "Reboot to finish."
  return 0
}
