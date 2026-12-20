# shellcheck shell=bash
# Globals here are used by the other files bin/chromarchy sources.
# shellcheck disable=SC2034
# chromarchy check: run every probe, print OK/WARN/FAIL with hints, save the
# result. The first saved run is the baseline that reports compare against.
# Read-only: probes never write to the system and never need root.

# Features use the report schema's names, plus "system" for things that are
# not a feature (firmware, kernel, thermals, power delivery).
FEATURE_ORDER=(system speakers headphones microphone display gpu_video keyboard top_row_keys
  keyboard_backlight touchpad touchscreen pen wifi bluetooth suspend camera fingerprint
  charge_control usb_c_display sd_card)

declare -A FEATURE_LABEL=(
  [system]="Firmware and system" [speakers]=Speakers [headphones]=Headphones [microphone]=Microphone
  [display]=Display [gpu_video]="GPU video decode" [keyboard]=Keyboard [top_row_keys]="Top-row keys"
  [keyboard_backlight]="Keyboard backlight" [touchpad]=Touchpad [touchscreen]=Touchscreen [pen]=Pen
  [wifi]=Wi-Fi [bluetooth]=Bluetooth [suspend]="Sleep and resume" [camera]=Camera
  [fingerprint]=Fingerprint [charge_control]="Charging and charge limit" [usb_c_display]="USB-C"
  [sd_card]="SD card"
)

US=$'\x1f'
# res FEATURE CHECK-ID STATUS MESSAGE [HINT]
# STATUS: ok | warn | fail | unknown | absent | info
res() {
  printf '%s\n' "$1$US$2$US$3$US$4$US${5:-}" >>"$CHECK_TSV"
}

for _f in "$CHROMARCHY_HOME"/lib/checks/*.sh; do
  # shellcheck source=/dev/null
  source "$_f"
done
unset _f

run_checks() { # -> JSON on stdout
  local ident=$1
  CHECK_TSV=$(mktemp)
  ID_JSON=$ident
  ID_BOARD=$(jq -r .board <<<"$ident")
  ID_PLATFORM=$(jq -r .platform <<<"$ident")
  ID_TAGS=" $(jq -r '.tags | join(" ")' <<<"$ident") "
  local fn
  for fn in check_system check_audio check_display check_gpu check_input check_wireless \
            check_suspend check_camera check_fingerprint check_power check_storage; do
    "$fn" || res system "$fn" unknown "Probe $fn stopped with an error" "Please report this as a Chromarchy bug."
  done
  local missing
  missing=$(tools_missing "$ID_TAGS")
  if [[ -n $missing ]]; then
    res system tools info "Recommended tools missing, some checks skipped: $(cut -d'|' -f1 <<<"$missing" | sed 's/ / or /g' | paste -sd, | sed 's/,/, /g')" \
      "chromarchy tools shows why they matter and installs them"
  fi
  jq -R -s --argjson machine "$ident" --arg time "$(now_iso)" --arg v "$CHROMARCHY_VERSION" '
    def rank: {fail: 5, warn: 4, ok: 3, unknown: 2, absent: 1, info: 0}[.];
    (split("\n") | map(select(length > 0) | split("\u001f")
      | {feature: .[0], check: .[1], status: .[2], message: .[3], hint: .[4]})) as $r
    | {schema: 1, time: $time, chromarchy: $v, machine: $machine, results: $r,
       features: ($r | map(select(.status != "info")) | group_by(.feature)
         | map({key: .[0].feature, value: (map(.status) | max_by(rank))}) | from_entries)}
  ' "$CHECK_TSV"
  rm -f "$CHECK_TSV"
}

has_tag() { [[ $ID_TAGS == *" $1 "* ]]; }

save_check() { # JSON on stdin -> state files; prints "baseline" when this was the first run
  state_init
  local tmp stamp
  tmp=$(mktemp)
  cat >"$tmp"
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  cp "$tmp" "$STATE_DIR/history/$stamp.json"
  cp "$tmp" "$STATE_DIR/latest.json"
  if [[ ! -f $STATE_DIR/baseline.json ]]; then
    cp "$tmp" "$STATE_DIR/baseline.json"
    echo baseline
  fi
  rm -f "$tmp"
}

print_check() { # JSON on stdin -> human output
  local json
  json=$(cat)
  jq -r '.machine | "\(.product_name // "?") (board \(.board), \(.family // "?") / \(.platform // "unknown platform")), firmware \(.firmware.version // "?")\nCPU \(.cpu), \(.ram_gb) GB RAM, kernel \(.software.kernel)\(if .software.omarchy != "" then ", Omarchy " + .software.omarchy else "" end)"' <<<"$json"
  local f label lines
  for f in "${FEATURE_ORDER[@]}"; do
    lines=$(jq -r --arg f "$f" '.results[] | select(.feature == $f) | [.status, .message, .hint] | join("\u001f")' <<<"$json")
    [[ -z $lines ]] && continue
    label=${FEATURE_LABEL[$f]:-$f}
    head1 "$label"
    local st msg hint tag
    while IFS=$'\x1f' read -r st msg hint; do
      case $st in
        ok) tag="${C_G}[ OK ]${C_N}" ;;
        warn) tag="${C_Y}[WARN]${C_N}" ;;
        fail) tag="${C_R}[FAIL]${C_N}" ;;
        unknown) tag="${C_D}[ ?? ]${C_N}" ;;
        absent) tag="${C_D}[ -- ]${C_N}" ;;
        *) tag="${C_D}[INFO]${C_N}" ;;
      esac
      printf '  %s %s\n' "$tag" "$msg"
      [[ -n $hint ]] && printf '         -> %s\n' "$hint"
    done <<<"$lines"
  done
  local fails warns
  fails=$(jq '[.results[] | select(.status == "fail")] | length' <<<"$json")
  warns=$(jq '[.results[] | select(.status == "warn")] | length' <<<"$json")
  printf '\n%s%s failure(s), %s warning(s)%s\n' "$C_B" "$fails" "$warns" "$C_N"
}

cmd_check() {
  local as_json=0 save=1
  while (( $# )); do
    case $1 in
      --json) as_json=1 ;;
      --no-save) save=0 ;;
      -h | --help) say "Usage: chromarchy check [--json] [--no-save]"; return 0 ;;
      *) die "check: unknown option $1" ;;
    esac
    shift
  done
  local ident json first=""
  ident=$(identify_json)
  local -a tw=()
  (( as_json )) && tw=(--no-prompt)
  tools_warn "$(jq -r '.tags | join(" ")' <<<"$ident")" "${tw[@]}"
  json=$(run_checks "$ident")
  (( save )) && first=$(save_check <<<"$json")
  if (( as_json )); then
    printf '%s\n' "$json"
  else
    print_check <<<"$json"
    if [[ $first == baseline ]]; then
      say "Saved as this machine's baseline: $STATE_DIR/baseline.json"
    fi
  fi
  [[ $(jq '[.results[] | select(.status == "fail")] | length' <<<"$json") == 0 ]]
}
