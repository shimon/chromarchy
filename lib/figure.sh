# shellcheck shell=bash
# chromarchy figure-out <feature>: ask the owner what they see, gather the
# facts a probe can read, save both, and hand them to the owner's coding agent
# (Omarchy's default agent when one is set) with the feature's playbook.
# Read-only: nothing here changes the system or needs root.

# Answers are kept per feature, so later checks and reports can use them.
answers_file() { printf '%s/answers/%s.json' "$STATE_DIR" "$1"; }

# owner_answer <feature> <key> -> value from the saved answers, or nothing
owner_answer() {
  local f
  f=$(answers_file "$1")
  [[ -f $f ]] || return 0
  jq -r --arg k "$2" '.[$k] // empty' "$f" 2>/dev/null
}

# ask_choice "Question" "code|Label" ... -> chosen code on stdout (empty when
# skipped or not interactive)
ask_choice() {
  local q=$1 i=1 a opt
  shift
  tty_ok || return 0
  {
    printf '%s\n' "$q"
    for opt in "$@"; do printf '  %d) %s\n' "$i" "${opt#*|}"; i=$((i + 1)); done
    printf 'Number (Enter to skip): '
  } >/dev/tty
  read -r a </dev/tty || a=""
  [[ $a =~ ^[0-9]+$ ]] && (( a >= 1 && a <= $# )) || return 0
  opt=${!a}
  printf '%s' "${opt%%|*}"
}

# --- questions, per feature ------------------------------------------------------------
# Each prints a JSON object of answers. Questions about one feature live in one
# function; features without one get the generic questions.

SUSPEND_SYMPTOMS=(
  "nothing|Nothing happens: the screen stays on"
  "wakes|It goes to sleep, then wakes up by itself"
  "no_resume|It goes to sleep but won't wake up, or wakes to a black screen"
  "broken_after|It sleeps and wakes, but something is broken afterwards"
  "drain|It sleeps and wakes, but the battery drains while it's asleep"
  "works|It works well"
  "untested|I haven't tried"
)

suspend_symptom_label() {
  local s
  for s in "${SUSPEND_SYMPTOMS[@]}"; do
    [[ ${s%%|*} == "$1" ]] && { printf '%s' "${s#*|}"; return; }
  done
  printf '%s' "$1"
}

questions_suspend() {
  local lid menu detail="" power extra
  lid=$(ask_choice "What happens when you close the lid?" "${SUSPEND_SYMPTOMS[@]}")
  menu=$(ask_choice "Does choosing Suspend in the Omarchy menu (or running: systemctl suspend) put it to sleep?" \
    "yes|Yes, it goes to sleep" "no|No, nothing happens or it fails" "untested|I haven't tried")
  case $lid in
    wakes) detail=$(ask_text "About how long until it wakes up, and does it happen on battery as well as plugged in?") ;;
    no_resume) detail=$(ask_text "What do you see when you open the lid (black screen, backlight on, power LED)? How do you get it back?") ;;
    broken_after) detail=$(ask_text "What is broken after it wakes (Wi-Fi, sound, touchpad, screen...)?") ;;
    drain) detail=$(ask_text "Roughly how much battery does it lose overnight?") ;;
  esac
  power=$(ask_choice "When you tried, was it plugged in?" \
    "battery|On battery" "charger|Plugged in" "both|Both" "unsure|Not sure")
  extra=$(ask_text "Anything else you've noticed or tried? (Enter to skip)")
  jq -n --arg lid "$lid" --arg menu "$menu" --arg detail "$detail" --arg power "$power" \
    --arg extra "$extra" --arg label "$(suspend_symptom_label "$lid")" '
    {symptom: $lid, symptom_text: (if $lid != "" then $label else "" end), menu_suspend: $menu,
     details: $detail, power: $power, notes: $extra}
    | with_entries(select(.value != ""))'
}

questions_generic() {
  local what tried
  what=$(ask_text "What goes wrong? Describe what you expected and what happens instead:")
  tried=$(ask_text "What have you tried so far? (Enter to skip)")
  jq -n --arg w "$what" --arg t "$tried" '{problem: $w, tried: $t} | with_entries(select(.value != ""))'
}

# --- facts, per feature -------------------------------------------------------------
# Plain text for the agent. Read-only and no root: anything that needs root is
# left to the agent, which asks the owner first.

facts_section() { printf '\n### %s\n\n```\n' "$1"; }
facts_end() { printf '```\n'; }

facts_suspend() {
  local f p
  facts_section "Sleep state (/sys/power)"
  for f in mem_sleep state disk; do printf '%s: %s\n' "$f" "$(readf /sys/power/$f)"; done
  for f in "$R"/sys/power/suspend_stats/*; do
    [[ -f $f ]] && printf 'suspend_stats/%s: %s\n' "${f##*/}" "$(cat "$f" 2>/dev/null)"
  done
  printf 'low_power_idle_system_residency_us: %s\n' \
    "$(readf /sys/devices/system/cpu/cpuidle/low_power_idle_system_residency_us)"
  printf 'cmdline: %s\n' "$(readf /proc/cmdline)"
  facts_end

  facts_section "Lid and sleep settings (logind)"
  if have busctl; then
    for p in HandleLidSwitch HandleLidSwitchExternalPower HandleLidSwitchDocked HandleSuspendKey \
             LidClosed Docked; do
      printf '%s: %s\n' "$p" "$(logind_prop "$p")"
    done
  fi
  for f in /etc/systemd/logind.conf /etc/systemd/logind.conf.d/*.conf /usr/lib/systemd/logind.conf.d/*.conf \
           /etc/systemd/sleep.conf /etc/systemd/sleep.conf.d/*.conf; do
    [[ -f $R$f ]] || continue
    printf -- '--- %s\n' "$f"
    grep -vE '^\s*(#|$)' "$R$f" 2>/dev/null
  done
  facts_end

  facts_section "Lid switch input device (/proc/bus/input/devices)"
  awk 'BEGIN{RS=""} /[Ll]id/' "$R/proc/bus/input/devices" 2>/dev/null || true
  facts_end

  facts_section "Sleep inhibitors (systemd-inhibit --list)"
  have systemd-inhibit && systemd-inhibit --list --no-pager 2>/dev/null
  facts_end

  facts_section "Hyprland idle and lid bindings"
  for f in "$HOME/.config/hypr/hypridle.conf" "$HOME/.config/hypr/hyprland.conf" "$HOME"/.config/hypr/*.lua; do
    [[ -f $f ]] || continue
    grep -nHiE 'suspend|lid|switch:|sleep' "$f" 2>/dev/null
  done
  facts_end

  facts_section "logind this boot: lid and sleep events"
  journalctl -b -u systemd-logind --no-pager -o short-monotonic 2>/dev/null \
    | grep -iE 'lid|suspend|sleep|inhibit|power key' | tail -n 40
  facts_end

  facts_section "Kernel this boot: PM and wake messages"
  journalctl -k -b --no-pager -o short-monotonic 2>/dev/null \
    | grep -iE 'PM:|s2idle|suspend|resume|wake|cros_ec|lid|timeout' | tail -n 80
  facts_end

  facts_section "ACPI wake sources (/proc/acpi/wakeup)"
  readf /proc/acpi/wakeup
  facts_end

  facts_section "Wakeup sources with events (count name device)"
  for f in "$R"/sys/class/wakeup/wakeup*; do
    [[ -d $f ]] || continue
    printf '%s %s %s\n' "$(cat "$f/event_count" 2>/dev/null)" "$(cat "$f/name" 2>/dev/null)" \
      "$(readlink -f "$f/device" 2>/dev/null)"
  done | sort -rn | head -n 20
  facts_end

  facts_section "EC"
  printf 'version: %s\n' "$(readf /sys/class/chromeos/cros_ec/version | tr '\n' ' ')"
  facts_end
}

facts_generic() {
  facts_section "Kernel log this boot (errors and firmware)"
  journalctl -k -b --no-pager 2>/dev/null | grep -iE 'error|fail|firmware|timeout' | tail -n 80
  facts_end
}

# --- handing over to the agent ---------------------------------------------------------

agent_prompt() { # feature notes-file context-file
  local f=$1 notes=$2 ctx=$3 pb="playbooks/$1.md"
  [[ -f $CHROMARCHY_HOME/$pb ]] || pb="(no playbook for $f yet: write playbooks/$f.md as you go)"
  cat <<EOF
Do the chromarchy figure-out procedure for "$f" on this machine. This is the chromarchy repository.

1. Read AGENTS.md (the procedure and the hard rules) and the playbook: $pb.
2. Read $notes: the owner's own answers, the check results for $f and the facts gathered so far.
   The full machine snapshot (chromarchy context) is in $ctx.
3. Tell the owner in a few plain sentences what you think is going on and what you want to try first.
4. Ask the owner any questions you still need to assess the problem, one at a time. They can see and touch the
   machine; you can't. Ask them to try things (close the lid, plug in the charger) when that is the quickest test.
5. Work through the playbook from the step that fits. Ask before each step that needs sudo or puts the machine to
   sleep, and say what it does. Never write to the EC or firmware. Keep every change reversible.
6. When it works: turn the change into a fix module under fixes/ (AGENTS.md step 4), prove it (chromarchy revert
   <id>, check fails; chromarchy fix <id>, check passes) and add what you learned to the playbook. Commit nothing
   and push nothing.
7. Then tell the owner it's fixed and that the next step is to share it: when they exit you, chromarchy asks
   whether it works and runs "chromarchy contribute", which shows them the diff, adds their report and opens
   the pull request. If they'd rather stay here, they can run chromarchy contribute themselves.
EOF
}

# Which agent to start: CHROMARCHY_AGENT, else Omarchy's default agent, else the
# first known agent on PATH. Sets AGENT_CMD (array) and AGENT_DESC; sets
# NO_OMARCHY_DEFAULT=1 when Omarchy has agents but no default picked.
pick_agent() {
  AGENT_CMD=() AGENT_DESC="" NO_OMARCHY_DEFAULT=0
  if [[ -n ${CHROMARCHY_AGENT:-} ]]; then
    read -r -a AGENT_CMD <<<"$CHROMARCHY_AGENT"
    AGENT_DESC="$CHROMARCHY_AGENT (from CHROMARCHY_AGENT)"
    return 0
  fi
  if have omarchy-agent; then
    local def=""
    have omarchy-default-agent && def=$(omarchy-default-agent 2>/dev/null | head -n 1)
    if [[ -n $def ]] || ! have omarchy-default-agent; then
      AGENT_CMD=(omarchy-agent --inline --prompt)
      AGENT_DESC="your Omarchy default agent${def:+ ($def)}"
      return 0
    fi
    NO_OMARCHY_DEFAULT=1
  fi
  local a
  for a in claude codex opencode; do
    if have "$a"; then
      case $a in
        opencode) AGENT_CMD=(opencode --prompt) ;;
        *) AGENT_CMD=("$a") ;;
      esac
      AGENT_DESC=$a
      return 0
    fi
  done
  return 1
}

cmd_figure_out() {
  local feature="" launch=1
  while (( $# )); do
    case $1 in
      --no-agent) launch=0 ;;
      -h | --help)
        say "Usage: chromarchy figure-out <feature> [--no-agent]"
        say "Asks what you see, gathers the facts and starts your coding agent on the feature's playbook."
        say "Features: ${FEATURE_ORDER[*]}"
        return 0 ;;
      -*) die "figure-out: unknown option $1" ;;
      *) feature=$1 ;;
    esac
    shift
  done
  [[ -n $feature ]] || die "figure-out: which feature? For example: chromarchy figure-out suspend"
  [[ $feature == sleep ]] && feature=suspend
  [[ " ${FEATURE_ORDER[*]} " == *" $feature "* ]] || die "figure-out: unknown feature '$feature' (one of: ${FEATURE_ORDER[*]})"

  local label=${FEATURE_LABEL[$feature]:-$feature}
  head1 "Chromarchy: figuring out ${label,,} on this machine"
  say "First a few questions about what you see, then Chromarchy gathers what it can read"
  say "(read-only, no sudo) and hands both to your coding agent."

  local ident json
  ident=$(identify_json)
  json=$(run_checks "$ident")
  save_check <<<"$json" >/dev/null
  head1 "What the checks see"
  jq -r --arg f "$feature" '.results[] | select(.feature == $f)
    | "  [\(.status)] \(.message)" + (if (.hint // "") != "" then "\n         -> \(.hint)" else "" end)' <<<"$json"

  head1 "Your turn"
  local answers
  if declare -F "questions_$feature" >/dev/null; then
    answers=$("questions_$feature")
  else
    answers=$(questions_generic)
  fi
  [[ -n $answers ]] || answers='{}'
  answers=$(jq --arg t "$(now_iso)" --arg b "$(readf /proc/sys/kernel/random/boot_id)" \
    '. + {answered: $t, boot_id: $b}' <<<"$answers")
  mkdir -p "$STATE_DIR/answers" "$STATE_DIR/figure-out"
  printf '%s\n' "$answers" >"$(answers_file "$feature")"

  local stamp notes ctx
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  notes=$STATE_DIR/figure-out/$feature-$stamp.md
  ctx=$STATE_DIR/figure-out/context-$stamp.json
  cmd_context >"$ctx" 2>/dev/null || true
  {
    printf '# figure-out: %s\n\n' "$feature"
    jq -r '.machine | "Board \(.board) (\(.platform // "unknown platform")), firmware \(.firmware.version // "?"), kernel \(.software.kernel)"' <<<"$json"
    printf '\nGathered %s by chromarchy %s.\n\n## The owner says\n\n' "$(now_iso)" "$CHROMARCHY_VERSION"
    jq -r 'del(.boot_id) | to_entries[] | "- \(.key): \(.value)"' <<<"$answers"
    printf '\n## Check results\n\n'
    jq -r --arg f "$feature" '.results[] | select(.feature == $f)
      | "- [\(.status)] \(.message)" + (if (.hint // "") != "" then " (\(.hint))" else "" end)' <<<"$json"
    printf '\n## Facts\n'
    if declare -F "facts_$feature" >/dev/null; then "facts_$feature"; else facts_generic; fi
  } >"$notes"

  head1 "Saved"
  say "  Your answers and the facts: $notes"
  say "  Machine snapshot:           $ctx"

  local prompt
  prompt=$(agent_prompt "$feature" "$notes" "$ctx")
  if (( ! launch )) || ! tty_ok; then
    say ""
    say "To work on it with a coding agent, start one in $CHROMARCHY_HOME and give it this:"
    say ""
    printf '%s\n' "$prompt" | sed 's/^/  /'
    return 0
  fi
  if ! pick_agent; then
    say ""
    if (( NO_OMARCHY_DEFAULT )); then
      say "Omarchy has no default agent yet. Pick one in the Omarchy menu (Setup > Defaults > Agent)"
      say "or with: omarchy default agent <name>, then run this again."
    else
      say "No coding agent found (looked for omarchy-agent, claude, codex and opencode). Install one,"
      say "or start yours in $CHROMARCHY_HOME and give it this:"
      printf '%s\n' "$prompt" | sed 's/^/  /'
    fi
    return 0
  fi
  say ""
  say "Your agent will work in $CHROMARCHY_HOME. It may ask to run commands with sudo or to put"
  say "the machine to sleep; it should say what each step does first. Save your work before sleep tests."
  if ask_yn "Start $AGENT_DESC now?" y; then
    (cd "$CHROMARCHY_HOME" && "${AGENT_CMD[@]}" "$prompt")
    figure_wrap_up "$feature" "$json"
    return 0
  fi
  say "Later: run this again, or start your agent in $CHROMARCHY_HOME and give it the instructions above."
  say "Once it works: chromarchy contribute"
}

# After the agent: check again, ask whether it is fixed, and lead a fixed
# feature to a pull request.
figure_wrap_up() { # feature check-json-from-before
  local f=$1 before=$2 after label
  label=${FEATURE_LABEL[$f]:-$f}
  head1 "Back from your agent: checking ${label,,} again"
  after=$(run_checks "$(identify_json)")
  save_check <<<"$after" >/dev/null
  say "  Before: $(jq -r --arg f "$f" '.features[$f] // "not checked"' <<<"$before")    Now: $(jq -r --arg f "$f" '.features[$f] // "not checked"' <<<"$after")"
  jq -r --arg f "$f" '.results[] | select(.feature == $f and .status != "info") | "  [\(.status)] \(.message)"' <<<"$after"
  say ""
  local def=n
  [[ $(jq -r --arg f "$f" '.features[$f] // ""' <<<"$after") == ok ]] && def=y
  if ! ask_yn "Is ${label,,} working well now?" "$def"; then
    say "Your answers and notes are kept. Run chromarchy figure-out $f again to pick up where you left off."
    return 0
  fi
  local af
  af=$(answers_file "$f")
  if [[ -f $af ]]; then
    jq --arg t "$(now_iso)" '. + {resolved: $t} | if .symptom then .symptom = "works" | .symptom_text = "It works well" else . end' \
      "$af" >"$af.tmp" && mv "$af.tmp" "$af"
  fi
  head1 "Fixed: please share it"
  if contrib_has_changes; then
    say "Your fix is in $CHROMARCHY_HOME. Sending it back means the next owner of this board gets it from"
    say "plain 'chromarchy fix'. chromarchy contribute shows you every change first, adds your report and"
    say "opens one pull request."
    if ask_yn "Run chromarchy contribute now?" y; then
      cmd_contribute "$f"
    else
      say "Any time: chromarchy contribute $f"
    fi
  else
    say "Nothing changed in the chromarchy checkout, so there's no fix module to send yet. If the fix was"
    say "made directly on the system, ask your agent to turn it into one (AGENTS.md step 4), then run:"
    say "  chromarchy contribute $f"
    if ask_yn "Send this machine's report now? It still helps the next owner." y; then
      (cmd_report) || true
    fi
  fi
}
