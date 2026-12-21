# shellcheck shell=bash
# jq filters are single-quoted on purpose:
# shellcheck disable=SC2016
# Saving and sending fixes, one feature at a time.
#
# All of this machine's fixes live as commits on one local branch of the
# checkout (my-fixes), so every fix stays active while the next feature is
# worked on. Each commit is labelled with the feature it is for, in a
# "Chromarchy-Feature: <feature>" trailer:
#
#   chromarchy save <feature> [message]   commit what changed, for that feature
#   chromarchy contribute                 list what is saved and what was sent
#   chromarchy contribute <feature>       send that feature's commits as one pull request
#   chromarchy contribute --all           send everything not sent yet, with the report
#   chromarchy update                     bring in upstream, dropping what was merged
#
# A pull request is built in a temporary worktree: the chosen commits are
# copied onto upstream main, on branch chromarchy/<board>-<feature>, so the
# checkout itself never changes branch. Sending a feature again rebuilds that
# branch and updates its pull request. Nothing leaves the machine without a yes.

WORK_BRANCH=my-fixes
FEATURE_TRAILER=Chromarchy-Feature

contrib_git() { git -C "$CHROMARCHY_HOME" "$@"; }

# The commit the checkout started from: its upstream branch, else origin/main.
contrib_base() {
  contrib_git rev-parse --verify -q '@{upstream}' 2>/dev/null ||
    contrib_git rev-parse --verify -q origin/main 2>/dev/null
}

contrib_need_git() {
  have git || die "this needs git"
  contrib_git rev-parse --git-dir >/dev/null 2>&1 ||
    die "$CHROMARCHY_HOME is not a git checkout; reinstall with the installer to save and send fixes"
}

# contrib_dirty -> "path" lines not committed yet
contrib_dirty() { contrib_git status --porcelain --untracked-files=all 2>/dev/null | cut -c4- | sed '/^$/d'; }

# contrib_commits -> "sha<TAB>feature<TAB>subject" for each commit not upstream yet, oldest first.
# A commit with no feature label shows as "other".
contrib_commits() {
  local base
  base=$(contrib_base)
  [[ -n $base ]] || return 0
  contrib_git log --reverse --no-merges \
    --format="%H%x09%(trailers:key=$FEATURE_TRAILER,valueonly,separator=%x2C)%x09%s" "$base..HEAD" 2>/dev/null |
    awk -F'\t' 'BEGIN{OFS="\t"} {if ($2 == "") $2 = "other"; print}'
}

contrib_features() { contrib_commits | cut -f2 | awk '!seen[$0]++'; }

# Fix ids a list of commits touches, comma separated.
contrib_fix_ids_of() { # sha...
  local c
  for c in "$@"; do contrib_git diff-tree --no-commit-id --name-only -r "$c"; done |
    sed -n 's|^fixes/\([^/]*\)/.*|\1|p' | sort -u | paste -sd, - | sed 's/,/, /g'
}

contrib_board() {
  local b
  b=$(jq -r '.machine.board // empty' "$STATE_DIR/latest.json" 2>/dev/null)
  [[ -n $b ]] || b=$(identify_json | jq -r .board)
  printf '%s' "$b"
}

# Sets GIT_ID (git -c arguments) and GH_LOGIN (empty without a signed-in gh).
contrib_identity() {
  local name email
  GH_LOGIN=""
  if have gh && gh auth status >/dev/null 2>&1; then
    GH_LOGIN=$(gh api user --jq .login 2>/dev/null) || GH_LOGIN=""
  fi
  name=$(contrib_git config user.name || true)
  email=$(contrib_git config user.email || true)
  [[ -z $name ]] && name=${GH_LOGIN:-chromarchy contributor}
  [[ -z $email ]] && email=${GH_LOGIN:+$GH_LOGIN@users.noreply.github.com}
  [[ -z $email ]] && email=contributor@users.noreply.github.com
  GIT_ID=(-c "user.name=$name" -c "user.email=$email")
}

# --- what was sent ------------------------------------------------------------------------
# $STATE_DIR/contributions.json: {"<feature>": {branch, repo, pr, number, sent: [local shas], time, state}}

contrib_state_file() { printf '%s/contributions.json' "$STATE_DIR"; }
contrib_state() { jq -r --arg f "$1" ".[\$f]$2 // empty" "$(contrib_state_file)" 2>/dev/null; }
contrib_state_set() { # feature jq-filter [args]
  local f st
  st=$(contrib_state_file)
  f=$1; shift
  state_init
  [[ -f $st ]] || echo '{}' >"$st"
  jq --arg f "$f" "$@" "$st" >"$st.tmp" && mv "$st.tmp" "$st"
}

# --- chromarchy save ------------------------------------------------------------------------

# Put the checkout on the work branch, so main stays as released for chromarchy update.
contrib_on_work_branch() {
  local br
  br=$(contrib_git branch --show-current 2>/dev/null)
  if [[ -z $br || $br == main || $br == chromarchy/* ]]; then
    if contrib_git rev-parse -q --verify "refs/heads/$WORK_BRANCH" >/dev/null; then
      contrib_git checkout -q "$WORK_BRANCH" ||
        die "could not switch to $WORK_BRANCH, where your saved fixes are; run: git -C $CHROMARCHY_HOME status"
    else
      contrib_git checkout -q -b "$WORK_BRANCH" || die "could not create branch $WORK_BRANCH"
    fi
    say "Saving on branch $WORK_BRANCH (main stays as released)."
  fi
}

# contrib_save <feature> [message]: commit everything not committed, labelled with the feature.
contrib_save() {
  local f=$1 msg=${2:-} ids
  [[ -n $(contrib_dirty) ]] || { say "Nothing new to save for $f."; return 0; }
  contrib_on_work_branch
  contrib_git add -A
  if [[ -z $msg ]]; then
    ids=$(contrib_git diff --cached --name-only | sed -n 's|^fixes/\([^/]*\)/.*|\1|p' | sort -u | paste -sd, - | sed 's/,/, /g')
    msg="$f: ${ids:+fix $ids}"
    [[ -n $ids ]] || msg+="work in progress"
  fi
  contrib_identity
  contrib_git "${GIT_ID[@]}" commit -q -m "$msg" --trailer "$FEATURE_TRAILER: $f" ||
    die "git commit failed; your changes are still in $CHROMARCHY_HOME"
  say "${C_G}Saved for $f:${C_N} $msg"
}

cmd_save() {
  local feature="" msg=""
  while (( $# )); do
    case $1 in
      -m | --message) msg=${2:-}; shift ;;
      -h | --help)
        say "Usage: chromarchy save <feature> [message]"
        say "Commits the changes in the chromarchy checkout, labelled with the feature, on branch $WORK_BRANCH."
        say "Nothing is sent. chromarchy contribute <feature> sends a feature's commits as one pull request."
        return 0 ;;
      -*) die "save: unknown option $1" ;;
      *) if [[ -z $feature ]]; then feature=$1; else msg=${msg:+$msg }$1; fi ;;
    esac
    shift
  done
  [[ -n $feature ]] || die "save: which feature? For example: chromarchy save suspend \"Wake on lid open\""
  [[ $feature == sleep ]] && feature=suspend
  [[ " ${FEATURE_ORDER[*]} other " == *" $feature "* ]] || die "save: unknown feature '$feature' (one of: ${FEATURE_ORDER[*]})"
  contrib_need_git
  contrib_save "$feature" "$msg"
}

# --- chromarchy contribute ----------------------------------------------------------------

contrib_list() {
  local f n subj pr new any=0
  head1 "Saved fixes, by feature"
  while IFS= read -r f; do
    [[ -n $f ]] || continue
    any=1
    n=$(contrib_commits | awk -F'\t' -v f="$f" '$2 == f' | wc -l)
    subj=$(contrib_commits | awk -F'\t' -v f="$f" '$2 == f {s=$3} END {print s}')
    pr=$(contrib_state "$f" .pr)
    printf '  %-16s %d commit(s), latest: %s\n' "$f" "$n" "$subj"
    if [[ -n $pr ]]; then
      new=$(comm -23 <(contrib_commits | awk -F'\t' -v f="$f" '$2 == f {print $1}' | sort) \
                     <(contrib_state "$f" '.sent[]' | sort) | wc -l)
      printf '  %-16s sent as %s%s\n' "" "$pr" "$( ((new)) && printf ' (%d new since: send again to update it)' "$new")"
    elif [[ -n $(contrib_state "$f" .branch) ]]; then
      printf '  %-16s committed on branch %s, not opened as a pull request yet\n' "" "$(contrib_state "$f" .branch)"
    else
      printf '  %-16s not sent\n' ""
    fi
  done <<<"$(contrib_features)"
  if [[ -n $(contrib_dirty) ]]; then
    any=1
    say ""
    say "  Not saved yet: $(contrib_dirty | wc -l) changed file(s). Save them with: chromarchy save <feature>"
  fi
  (( any )) || say "  Nothing saved yet. chromarchy figure-out <feature> saves its work here as it goes."
  return 0
}

# contrib_build <worktree> <sha>...: copy the commits onto upstream main in a new worktree.
# On a conflict, prints the files and fails, leaving nothing behind.
contrib_build() {
  local wt=$1 base c
  shift
  base=$(contrib_base)
  contrib_git worktree add -q --detach "$wt" "$base" >/dev/null 2>&1 || { err "could not make a worktree at $wt"; return 1; }
  for c in "$@"; do
    if ! git -C "$wt" "${GIT_ID[@]}" cherry-pick --allow-empty "$c" >/dev/null 2>&1; then
      err "Commit $(contrib_git log -1 --format='"%s"' "$c") doesn't apply on its own: it builds on changes"
      err "saved for another feature, in: $(git -C "$wt" diff --name-only --diff-filter=U | paste -sd' ' -)"
      git -C "$wt" cherry-pick --abort >/dev/null 2>&1
      contrib_drop_worktree "$wt"
      return 1
    fi
  done
}

contrib_drop_worktree() {
  contrib_git worktree remove --force "$1" >/dev/null 2>&1 || rm -rf "$1"
  contrib_git worktree prune >/dev/null 2>&1
}

# The body's "what changed" part: the commits, and for one feature its check results and what the owner said.
contrib_evidence() { # feature(or empty) sha...
  local f=$1 c af
  shift
  printf '\n**Commits:**\n\n'
  for c in "$@"; do contrib_git log -1 --format='- %s' "$c"; done
  [[ -n $f && $f != other ]] || return 0
  if [[ -f $STATE_DIR/latest.json ]]; then
    printf '\n**%s on this machine now** (chromarchy check):\n\n' "${FEATURE_LABEL[$f]:-$f}"
    jq -r --arg f "$f" '.results[] | select(.feature == $f) | "- [\(.status)] \(.message)"' "$STATE_DIR/latest.json"
  fi
  af=$STATE_DIR/answers/$f.json
  if [[ -f $af ]] && [[ -n $(jq -r '.symptom_text // .problem // empty' "$af") ]]; then
    printf '\n**Before, the owner said:** %s\n' "$(jq -r '.symptom_text // .problem' "$af")"
  fi
}

cmd_contribute() {
  local feature="" all=0
  while (( $# )); do
    case $1 in
      --all | -a) all=1 ;;
      -h | --help)
        say "Usage: chromarchy contribute [feature | --all]"
        say "  (nothing)   list what is saved, by feature, and what was sent"
        say "  <feature>   send that feature's saved commits as one pull request (send again to update it)"
        say "  --all       send everything not sent yet as one pull request, with this machine's report"
        return 0 ;;
      -*) die "contribute: unknown option $1" ;;
      *) feature=$1 ;;
    esac
    shift
  done
  [[ $feature == sleep ]] && feature=suspend
  contrib_need_git
  [[ -n $(contrib_base) ]] || die "can't find upstream main (origin/main) in $CHROMARCHY_HOME; run chromarchy update"

  head1 "Contributing your fixes back to Chromarchy"
  if (( ! all )) && [[ -z $feature ]]; then
    contrib_list
    local feats choice opts=() f
    feats=$(contrib_features)
    [[ -n $feats ]] || { contrib_offer_report; return 0; }
    while IFS= read -r f; do opts+=("$f|$f: ${FEATURE_LABEL[$f]:-other changes}"); done <<<"$feats"
    opts+=("--all|Everything not sent yet, in one pull request with your report")
    say ""
    choice=$(ask_choice "What do you want to send?" "${opts[@]}")
    if [[ -z $choice ]]; then
      say "Send one feature with: chromarchy contribute <feature>"
      say "Or, once the whole machine works well, everything at once: chromarchy contribute --all"
      return 0
    fi
    if [[ $choice == --all ]]; then all=1; else feature=$choice; fi
  fi

  # Changes not saved yet: save them first, for this feature, or as "other" for --all.
  if [[ -n $(contrib_dirty) ]]; then
    say "These changes are not saved yet:"
    contrib_dirty | sed 's/^/  /'
    if ask_yn "Save them for ${feature:-other} first?" y; then
      contrib_save "${feature:-other}"
    else
      say "Leaving them out."
    fi
  fi

  local shas=() sha f subj skipped=()
  while IFS=$'\t' read -r sha f subj; do
    [[ -n $sha ]] || continue
    if (( all )); then
      # A feature already in its own pull request stays there.
      [[ -n $(contrib_state "$f" .pr) ]] && { [[ " ${skipped[*]} " == *" $f "* ]] || skipped+=("$f"); continue; }
    else
      [[ $f == "$feature" ]] || continue
    fi
    shas+=("$sha")
  done <<<"$(contrib_commits)"

  if (( ${#skipped[@]} )); then
    say "Left out, because each already has its own pull request: ${skipped[*]}"
    say "(chromarchy contribute <feature> updates one.)"
  fi
  if (( ! ${#shas[@]} )); then
    if (( all )); then say "Nothing saved that hasn't been sent."
    else say "Nothing saved for $feature yet. chromarchy figure-out $feature saves its work as it goes, or: chromarchy save $feature"; fi
    contrib_offer_report
    return 0
  fi

  local board key
  board=$(contrib_board)
  key=$feature
  (( all )) && key=all
  contrib_identity

  local tmp wt
  tmp=$(mktemp -d)
  wt=$tmp/wt
  contrib_build "$wt" "${shas[@]}" || {
    rm -rf "$tmp"
    say "Send everything together instead: chromarchy contribute --all"
    return 1
  }

  # The report: part of --all; optional for one feature.
  local with_report=0
  if (( all )); then
    say "A pull request with everything includes this machine's report: it shows the fixes on real hardware."
    ask_yn "Write the report now and add it?" y && with_report=1
  else
    ask_yn "Add this machine's full report too? (Optional: you can send it later with --all or chromarchy report)" n &&
      with_report=1
  fi
  if (( with_report )); then
    cmd_check >/dev/null || true
    if (REPORT_INTO=$wt cmd_report); then
      git -C "$wt" add -A && git -C "$wt" "${GIT_ID[@]}" commit -q -m "Report: $board" >/dev/null
    else
      say "The report was not added; you can send it later with chromarchy report."
    fi
  fi

  head1 "What will be sent (${feature:-everything})"
  git -C "$wt" --no-pager log --format='  %s' "$(contrib_base)..HEAD"
  say ""
  git -C "$wt" --no-pager diff --stat "$(contrib_base)" HEAD
  say ""
  say "Please read it: it is public once sent. Leave out serial numbers, MAC addresses, hostnames and names."
  ask_yn "Show the full diff?" y && git -C "$wt" --no-pager diff "$(contrib_base)" HEAD
  say ""
  say "Before sending a fix, prove it: chromarchy revert <id>, check fails; chromarchy fix <id>, check passes."
  if ! ask_yn "Is it proven, and is this everything you want to send?" n; then
    contrib_drop_worktree "$wt"; rm -rf "$tmp"
    say "Not sent. Your fixes stay saved on $WORK_BRANCH. Run chromarchy contribute when ready."
    return 0
  fi

  local ids title default_title branch body
  ids=$(contrib_fix_ids_of "${shas[@]}")
  if (( all )); then default_title="$board: fixes${ids:+ ($ids)}"
  else default_title="$board: ${FEATURE_LABEL[$feature]:-$feature}${ids:+ ($ids)}"; fi
  title=$(contrib_state "$key" .title)
  title=$(ask_text "One-line title for the pull request [${title:-$default_title}]:")
  title=${title:-$(contrib_state "$key" .title)}
  title=${title:-$default_title}
  branch=chromarchy/$board-$key
  git -C "$wt" branch -f "$branch" HEAD >/dev/null 2>&1 || contrib_git branch -f "$branch" "$(git -C "$wt" rev-parse HEAD)"
  contrib_drop_worktree "$wt"; rm -rf "$tmp"
  say "${C_G}Ready on branch $branch${C_N} (your checkout stays on $WORK_BRANCH)"
  contrib_state_set "$key" '.[$f] = ((.[$f] // {}) + {branch: $b, title: $t, sent: $s, time: $now})' \
    --arg b "$branch" --arg t "$title" --arg now "$(now_iso)" \
    --argjson s "$(printf '%s\n' "${shas[@]}" | jq -R . | jq -sc .)"

  body=$(sed -e 's/^- \[ \] A fix/- [x] A fix/' \
             -e "$( ((with_report)) && echo 's/^- \[ \] A report/- [x] A report/')" \
             -e "s/^\*\*Board(s):\*\*.*/**Board(s):** $board/" \
             "$CHROMARCHY_HOME/.github/PULL_REQUEST_TEMPLATE.md" 2>/dev/null)
  body+=$'\n'"$title"$'\n'"$(contrib_evidence "$feature" "${shas[@]}")"
  body+=$'\n\n'"Sent with \`chromarchy contribute${feature:+ $feature}$( ((all)) && echo ' --all')\` (v$CHROMARCHY_VERSION)."

  if [[ -n $GH_LOGIN ]]; then
    contrib_open_pr "$key" "$branch" "$title" "$body" && return 0
    err "Sending with gh failed; the steps below do it by hand."
  fi
  contrib_manual_steps "$branch" "${feature:---all}"
}

contrib_offer_report() {
  say ""
  if ask_yn "Send just this machine's report instead? It still helps the next owner." n; then
    (cmd_report) || true
  fi
}

contrib_open_pr() { # <key> <branch> <title> <body>
  local key=$1 branch=$2 title=$3 body=$4 me=$GH_LOGIN
  local owner=${UPSTREAM%%/*} name=${UPSTREAM#*/} repo url num i
  if [[ $me == "$owner" ]]; then
    repo=$UPSTREAM
  else
    gh api -X POST "repos/$UPSTREAM/forks" >/dev/null || return 1
    repo=$me/$name
    for i in 1 2 3 4 5; do gh api "repos/$repo" >/dev/null 2>&1 && break; sleep "$i"; done
  fi
  num=$(contrib_state "$key" .number)
  # A pull request sent before and since closed or merged gets a new one.
  if [[ -n $num ]] && [[ $(gh api "repos/$UPSTREAM/pulls/$num" --jq .state 2>/dev/null) != open ]]; then num=""; fi
  ask_yn "Push branch $branch to github.com/$repo and ${num:+update}${num:-open} a pull request on github.com/$UPSTREAM?" y || {
    contrib_manual_steps "$branch" "$key"; return 0; }
  # The branch is rebuilt from upstream main each time, so a resend replaces it.
  contrib_git -c credential.helper= -c credential.helper='!gh auth git-credential' \
    push -q --force "https://github.com/$repo.git" "refs/heads/$branch:refs/heads/$branch" || return 1
  if [[ -n $num ]]; then
    url=$(gh api -X PATCH "repos/$UPSTREAM/pulls/$num" -f title="$title" --jq .html_url) || return 1
    say "${C_G}Updated $url${C_N}"
  else
    read -r num url < <(gh api -X POST "repos/$UPSTREAM/pulls" -f title="$title" -f head="$me:$branch" \
      -f base=main -f body="$body" --jq '"\(.number) \(.html_url)"') || return 1
    [[ -n $url ]] || return 1
    say "${C_G}Opened $url${C_N}"
  fi
  contrib_state_set "$key" '.[$f] += {repo: $r, pr: $u, number: ($n | tonumber), state: "open"}' \
    --arg r "$repo" --arg u "$url" --arg n "$num"
  say "A maintainer reviews every fix. Thank you: the next owner of this board gets it for free."
  say "Keep going on other features; chromarchy update drops this one from $WORK_BRANCH once it is merged."
}

contrib_manual_steps() { # <branch> <feature or --all>
  local branch=$1 name=${UPSTREAM#*/}
  say ""
  say "Your fix is committed on branch $branch in $CHROMARCHY_HOME. To send it:"
  say ""
  say "  Easiest: install and sign in to the GitHub CLI, then run this again:"
  say "    sudo pacman -S --needed github-cli && gh auth login"
  say "    chromarchy contribute $2"
  say ""
  say "  By hand: fork https://github.com/$UPSTREAM on GitHub, then"
  say "    git -C $CHROMARCHY_HOME push https://github.com/<your-github-name>/$name.git $branch"
  say "  and open the link GitHub prints, or https://github.com/$UPSTREAM/compare"
}

# --- chromarchy update ----------------------------------------------------------------------

# Bring in upstream. On main: fast-forward. On the work branch: copy the commits
# that are not upstream yet onto the new main, leaving out features whose pull
# request was merged and commits upstream already has.
cmd_update() {
  contrib_need_git
  local br
  br=$(contrib_git branch --show-current 2>/dev/null)
  contrib_git fetch -q origin main || die "could not fetch from origin"
  if [[ $br == main || -z $(contrib_commits) ]]; then
    if [[ $br != main && -n $br ]]; then contrib_git merge -q --ff-only origin/main || die "could not fast-forward $br"
    else contrib_git pull -q --ff-only origin main || die "could not fast-forward main"; fi
    say "Up to date with upstream."
    return 0
  fi

  # Which pull requests are merged now (needs gh), and which commits upstream already has.
  local key num merged=() merged_shas="" sha f subj in_up keep=()
  if have gh && gh auth status >/dev/null 2>&1; then
    while IFS= read -r key; do
      num=$(contrib_state "$key" .number)
      [[ -n $num && $(contrib_state "$key" .state) == open ]] || continue
      if [[ -n $(gh api "repos/$UPSTREAM/pulls/$num" --jq '.merged_at // empty' 2>/dev/null) ]]; then
        merged+=("$key")
        contrib_state_set "$key" '.[$f].state = "merged"'
      fi
    done < <(jq -r 'keys[]' "$(contrib_state_file)" 2>/dev/null)
  fi
  for key in "${merged[@]}"; do merged_shas+=$(contrib_state "$key" '.sent[]')$'\n'; done
  in_up=$(contrib_git cherry origin/main HEAD 2>/dev/null | awk '$1 == "-" {print $2}')
  while IFS=$'\t' read -r sha f subj; do
    [[ -n $sha ]] || continue
    grep -qx "$sha" <<<"$in_up"$'\n'"$merged_shas" && continue
    keep+=("$sha")
  done <<<"$(contrib_commits)"
  (( ${#merged[@]} )) && say "Merged upstream: ${merged[*]}"

  local tmp wt new
  contrib_identity
  tmp=$(mktemp -d)
  wt=$tmp/wt
  contrib_git worktree add -q --detach "$wt" origin/main >/dev/null 2>&1 || die "could not make a worktree"
  local map='{}'
  for sha in "${keep[@]}"; do
    if git -C "$wt" "${GIT_ID[@]}" cherry-pick --allow-empty --keep-redundant-commits "$sha" >/dev/null 2>&1; then
      map=$(jq -c --arg o "$sha" --arg n "$(git -C "$wt" rev-parse HEAD)" '. + {($o): $n}' <<<"$map")
    else
      git -C "$wt" cherry-pick --abort >/dev/null 2>&1
      contrib_drop_worktree "$wt"; rm -rf "$tmp"
      err "Your saved commit $(contrib_git log -1 --format='"%s"' "$sha") conflicts with upstream changes."
      err "Nothing changed. Ask your coding agent to rebase $WORK_BRANCH onto origin/main."
      return 1
    fi
  done
  new=$(git -C "$wt" rev-parse HEAD)
  contrib_drop_worktree "$wt"; rm -rf "$tmp"
  # --keep carries changes not saved yet across, and refuses if they would be lost.
  contrib_git reset -q --keep "$new" || die "could not move $br; save or set aside your unsaved changes and try again"
  # The commits have new ids now: keep the record of what was sent pointing at them.
  [[ -f $(contrib_state_file) ]] && contrib_state_set "" --argjson m "$map" \
    'with_entries(if .value.sent then .value.sent |= map($m[.] // .) else . end)'
  say "${C_G}Up to date with upstream;${C_N} ${#keep[@]} saved commit(s) of yours not merged yet are on top."
}
