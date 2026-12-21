# shellcheck shell=bash
# jq filters are single-quoted on purpose:
# shellcheck disable=SC2016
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

# --- sessions -------------------------------------------------------------------------
# One session per feature, in $STATE_DIR/figure-out/<feature>/, until the owner
# says the feature works:
#   session.json   status (open|resolved), runs, the agent's conversation id
#   journal.md     the running log the agent keeps: what we know, what we tried,
#                  what changed on this machine, the next step
#   notes-*.md     what the owner said and the facts gathered, one per run
# Running figure-out again on an open session picks up from the journal and,
# where the agent can (Claude Code), reopens the same conversation.

session_dir() { printf '%s/figure-out/%s' "$STATE_DIR" "$1"; }
session_get() { jq -r "$2 // empty" "$(session_dir "$1")/session.json" 2>/dev/null; }
session_set() { # feature jq-filter [jq args...]
  local f
  f=$(session_dir "$1")/session.json
  shift
  [[ -f $f ]] || return 0
  jq "$@" "$f" >"$f.tmp" && mv "$f.tmp" "$f"
}
session_open() { [[ $(session_get "$1" .status) == open ]]; }

session_new() { # feature; an earlier, finished session is kept beside it
  local d
  d=$(session_dir "$1")
  [[ -d $d ]] && mv "$d" "$d-$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir -p "$d"
  jq -n --arg f "$1" --arg t "$(now_iso)" '{feature: $f, status: "open", started: $t, runs: []}' >"$d/session.json"
  cat >"$d/journal.md" <<EOF
# Figuring out $1

Kept up to date by the coding agent during each figure-out session, so the next one can pick up here.
Newest first within each section.

## What we know

## What we tried, and what happened

## Changes made to this machine, and how to undo each

## Next step

EOF
}

# The last "Next step" the agent wrote, for the resume summary.
journal_next_step() {
  awk '/^## Next step/ {n=1; next} /^## / {n=0} n && NF' "$(session_dir "$1")/journal.md" 2>/dev/null | head -n 3
}

# --- handing over to the agent ---------------------------------------------------------

agent_prompt() { # feature notes-file context-file journal resume(0|1)
  local f=$1 notes=$2 ctx=$3 journal=$4 resume=$5 pb="playbooks/$1.md"
  [[ -f $CHROMARCHY_HOME/$pb ]] || pb="(no playbook for $f yet: write playbooks/$f.md as you go)"
  if (( resume )); then
    cat <<EOF
Continue the chromarchy figure-out session for "$f" on this machine. This is the chromarchy repository.

This picks up an earlier session. If you remember it, carry on. Either way, read the journal first:
$journal records what we know, what was tried, what was changed on this machine and the next step.
Then read $notes: what the owner says has changed since, and fresh facts. The machine snapshot is $ctx.
AGENTS.md and $pb have the procedure and the rules.

Start by telling the owner in a few sentences where things stand and what you'll do next, then carry on.
EOF
  else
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
EOF
  fi
  cat <<EOF

Keep the journal, $journal, up to date as you go, not only at the end: after each finding, test or change,
add a line under the right heading, and keep "Next step" current. The session can end at any time (a sleep test
that doesn't come back, a closed terminal), and the next figure-out session starts from the journal.

Save your work as you go with: chromarchy save $f "<one line: what this commit does>". It commits what changed
in this checkout on the local branch my-fixes, labelled "$f", so this feature's work can be sent on its own later.
Save after each step that works (a new or changed fix module, a playbook update), not half-done experiments. Commit
only with chromarchy save, and push nothing. If you change files for another feature, save those with that
feature's name.

When it works: turn the change into a fix module under fixes/ (AGENTS.md step 4), prove it (chromarchy revert <id>,
check fails; chromarchy fix <id>, check passes), add what you learned to the playbook, and save. Then tell the owner
it's fixed and how to share it: when they exit you, chromarchy asks whether it works and offers
"chromarchy contribute $f", which shows them the diff and opens a pull request with just this feature's commits.
They can also keep going with other features first and send everything at once with "chromarchy contribute --all".
EOF
}

# Which agent to start: CHROMARCHY_AGENT, else Omarchy's default agent, else the
# first known agent on PATH. Sets AGENT_KIND (claude | other), AGENT_CMD (array,
# the prompt goes last) and AGENT_DESC; sets NO_OMARCHY_DEFAULT=1 when Omarchy
# has agents but no default picked.
#
# Claude Code is started directly, with the flags omarchy-agent gives it, because
# omarchy-agent can't pass --session-id or --resume, and those let a later
# figure-out session reopen the same conversation.
pick_agent() {
  AGENT_KIND=other AGENT_CMD=() AGENT_DESC="" NO_OMARCHY_DEFAULT=0
  if [[ -n ${CHROMARCHY_AGENT:-} ]]; then
    read -r -a AGENT_CMD <<<"$CHROMARCHY_AGENT"
    AGENT_DESC="$CHROMARCHY_AGENT (from CHROMARCHY_AGENT)"
    return 0
  fi
  local def=""
  have omarchy-default-agent && def=$(omarchy-default-agent 2>/dev/null | head -n 1)
  if [[ $def == claude ]] && have claude; then
    AGENT_KIND=claude AGENT_CMD=(claude --permission-mode auto)
    AGENT_DESC="your Omarchy default agent (claude)"
    return 0
  fi
  if have omarchy-agent; then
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
        claude) AGENT_KIND=claude AGENT_CMD=(claude --permission-mode auto) ;;
        opencode) AGENT_CMD=(opencode --prompt) ;;
        *) AGENT_CMD=("$a") ;;
      esac
      AGENT_DESC=$a
      return 0
    fi
  done
  return 1
}

# run_agent feature prompt resume(0|1): start the agent in the checkout and wait.
run_agent() {
  local f=$1 prompt=$2 resume=$3 sid rc start
  if [[ $AGENT_KIND != claude ]]; then
    (cd "$CHROMARCHY_HOME" && "${AGENT_CMD[@]}" "$prompt")
    return
  fi
  sid=$(session_get "$f" .claude_session)
  if (( resume )) && [[ -n $sid ]]; then
    start=$SECONDS
    (cd "$CHROMARCHY_HOME" && "${AGENT_CMD[@]}" --resume "$sid" -- "$prompt")
    rc=$?
    # A conversation Claude Code no longer has fails at once: start a new one; the journal carries over.
    (( rc == 0 || SECONDS - start > 15 )) && return "$rc"
    say "Couldn't reopen the earlier conversation; starting a new one from the journal."
  fi
  sid=$(cat /proc/sys/kernel/random/uuid)
  session_set "$f" '.claude_session = $s' --arg s "$sid"
  (cd "$CHROMARCHY_HOME" && "${AGENT_CMD[@]}" --session-id "$sid" --name "chromarchy figure-out $f" -- "$prompt")
}

cmd_figure_out() {
  local feature="" launch=1 fresh=0
  while (( $# )); do
    case $1 in
      --no-agent) launch=0 ;;
      --new) fresh=1 ;;
      -h | --help)
        say "Usage: chromarchy figure-out <feature> [--no-agent] [--new]"
        say "Asks what you see, gathers the facts and starts your coding agent on the feature's playbook."
        say "Run it again to pick up where the last session left off; --new starts over."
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

  local label=${FEATURE_LABEL[$feature]:-$feature} sdir resume=0
  sdir=$(session_dir "$feature")
  head1 "Chromarchy: figuring out ${label,,} on this machine"

  # An open session from before: offer to pick it up.
  if session_open "$feature"; then
    local started runs next
    started=$(session_get "$feature" .started)
    runs=$(session_get "$feature" '.runs | length')
    next=$(journal_next_step "$feature")
    say "You started on this ${started%%T*} (${runs:-0} session(s) so far)."
    [[ -n $(owner_answer "$feature" symptom_text) ]] && say "  You said: $(owner_answer "$feature" symptom_text)"
    [[ -n $next ]] && { say "  Next step, from the journal:"; printf '%s\n' "$next" | sed 's/^/    /'; }
    if (( fresh )) || ! ask_yn "Pick up where you left off?" y; then
      if (( fresh )) || ask_yn "Start over? The old notes are kept in $sdir-<date>." y; then
        mv "$sdir" "$sdir-$(date -u +%Y%m%dT%H%M%SZ)"
      else
        say "Nothing changed."
        return 0
      fi
    else
      resume=1
    fi
  fi
  (( resume )) || {
    say "First a few questions about what you see, then Chromarchy gathers what it can read"
    say "(read-only, no sudo) and hands both to your coding agent."
  }

  figure_save_leftovers "$feature"

  local ident json
  ident=$(identify_json)
  json=$(run_checks "$ident")
  save_check <<<"$json" >/dev/null
  head1 "What the checks see"
  jq -r --arg f "$feature" '.results[] | select(.feature == $f)
    | "  [\(.status)] \(.message)" + (if (.hint // "") != "" then "\n         -> \(.hint)" else "" end)' <<<"$json"

  head1 "Your turn"
  mkdir -p "$STATE_DIR/answers"
  local answers af
  af=$(answers_file "$feature")
  if (( resume )); then
    local changed
    changed=$(ask_text "Anything changed or new since last time (tried something, it happened again...)? (Enter to skip)")
    answers=$(cat "$af" 2>/dev/null || echo '{}')
    [[ -n $changed ]] && answers=$(jq --arg t "$(now_iso)" --arg c "$changed" \
      '.updates = ((.updates // []) + [{time: $t, said: $c}])' <<<"$answers")
  else
    session_new "$feature"
    if declare -F "questions_$feature" >/dev/null; then
      answers=$("questions_$feature")
    else
      answers=$(questions_generic)
    fi
    [[ -n $answers ]] || answers='{}'
    answers=$(jq --arg t "$(now_iso)" '. + {answered: $t}' <<<"$answers")
  fi
  answers=$(jq --arg b "$(readf /proc/sys/kernel/random/boot_id)" '. + {boot_id: $b}' <<<"$answers")
  printf '%s\n' "$answers" >"$af"

  local stamp notes ctx journal=$sdir/journal.md
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  notes=$sdir/notes-$stamp.md
  ctx=$sdir/context-$stamp.json
  cmd_context >"$ctx" 2>/dev/null || true
  {
    printf '# figure-out: %s (%s)\n\n' "$feature" "$( ((resume)) && echo "continued" || echo "first session")"
    jq -r '.machine | "Board \(.board) (\(.platform // "unknown platform")), firmware \(.firmware.version // "?"), kernel \(.software.kernel)"' <<<"$json"
    printf '\nGathered %s by chromarchy %s.\n\n## The owner says\n\n' "$(now_iso)" "$CHROMARCHY_VERSION"
    jq -r 'del(.boot_id, .updates) | to_entries[] | "- \(.key): \(.value)"' <<<"$answers"
    jq -r '(.updates // [])[] | "- update \(.time): \(.said)"' <<<"$answers"
    printf '\n## Check results\n\n'
    jq -r --arg f "$feature" '.results[] | select(.feature == $f)
      | "- [\(.status)] \(.message)" + (if (.hint // "") != "" then " (\(.hint))" else "" end)' <<<"$json"
    printf '\n## Facts\n'
    if declare -F "facts_$feature" >/dev/null; then "facts_$feature"; else facts_generic; fi
  } >"$notes"
  session_set "$feature" '.runs += [{time: $t, notes: $n}] | .updated = $t' --arg t "$(now_iso)" --arg n "$notes"

  head1 "Saved"
  say "  This session's notes: $notes"
  say "  Journal (kept by your agent, read next time): $journal"

  local prompt
  prompt=$(agent_prompt "$feature" "$notes" "$ctx" "$journal" "$resume")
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
  session_set "$feature" '.agent = $a' --arg a "$AGENT_DESC"
  say ""
  say "Your agent will work in $CHROMARCHY_HOME. It may ask to run commands with sudo or to put"
  say "the machine to sleep; it should say what each step does first. Save your work before sleep tests."
  if ask_yn "Start $AGENT_DESC now?" y; then
    run_agent "$feature" "$prompt" "$resume"
    figure_wrap_up "$feature" "$json"
    return 0
  fi
  say "Later: run this again to pick up here, or start your agent in $CHROMARCHY_HOME with the instructions above."
  say "Once it works: chromarchy contribute $feature"
}

# Changes in the checkout not saved yet, from an earlier session: save them for
# the feature they belong to before this one starts, so features stay apart.
figure_save_leftovers() { # feature about to be worked on
  have git && git -C "$CHROMARCHY_HOME" rev-parse --git-dir >/dev/null 2>&1 || return 0
  [[ -n $(contrib_dirty) ]] || return 0
  if ! tty_ok; then
    say "Note: the chromarchy checkout has unsaved changes. Save them first with: chromarchy save <feature>"
    return 0
  fi
  local last d guess
  last=$(for d in "$STATE_DIR"/figure-out/*/session.json; do
    [[ -f $d ]] && jq -r '"\(.updated // .started) \(.feature)"' "$d"; done | sort | tail -n 1 | cut -d' ' -f2)
  guess=${last:-$1}
  say "The chromarchy checkout has changes that aren't saved yet:"
  contrib_dirty | sed 's/^/  /'
  local f
  f=$(ask_text "Which feature are they for? [$guess]")
  f=${f:-$guess}
  [[ $f == sleep ]] && f=suspend
  if [[ " ${FEATURE_ORDER[*]} other " == *" $f "* ]]; then
    contrib_save "$f"
  else
    say "Unknown feature '$f'; leaving them unsaved. Save them later with: chromarchy save <feature>"
  fi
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
  local works=0
  ask_yn "Is ${label,,} working well now?" "$def" && works=1
  if have git && git -C "$CHROMARCHY_HOME" rev-parse --git-dir >/dev/null 2>&1 && [[ -n $(contrib_dirty) ]]; then
    say ""
    say "Changes from this session that aren't saved yet:"
    contrib_dirty | sed 's/^/  /'
    if ask_yn "Save them for $f?" y; then
      local msg
      msg=$(ask_text "One line on what they do (Enter for a default):")
      (( works )) || [[ -n $msg ]] || msg="$f: work in progress"
      contrib_save "$f" "$msg"
    fi
  fi
  if (( ! works )); then
    say "The session stays open. Run chromarchy figure-out $f again to pick up where you left off."
    return 0
  fi
  session_set "$f" '.status = "resolved" | .resolved = $t' --arg t "$(now_iso)"
  local af
  af=$(answers_file "$f")
  if [[ -f $af ]]; then
    jq --arg t "$(now_iso)" '. + {resolved: $t} | if .symptom then .symptom = "works" | .symptom_text = "It works well" else . end' \
      "$af" >"$af.tmp" && mv "$af.tmp" "$af"
  fi
  head1 "Fixed: please share it"
  local n=0
  have git && n=$(contrib_commits | awk -F'\t' -v f="$f" '$2 == f' | wc -l)
  if (( n > 0 )); then
    say "You have $n saved commit(s) for ${label,,}. Sending them back means the next owner of this board"
    say "gets the fix from plain 'chromarchy fix'. You can send this feature now on its own, or keep going"
    say "with other features and send everything at once later (chromarchy contribute --all)."
    if ask_yn "Send ${label,,} now (chromarchy contribute $f)?" y; then
      cmd_contribute "$f"
    else
      say "Any time: chromarchy contribute $f, or chromarchy contribute to see everything saved."
    fi
  else
    say "Nothing is saved for $f in the chromarchy checkout, so there's no fix module to send yet. If the"
    say "fix was made directly on the system, ask your agent to turn it into one (AGENTS.md step 4) and"
    say "save it (chromarchy save $f), then run: chromarchy contribute $f"
  fi
}
