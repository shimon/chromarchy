# shellcheck shell=bash
# chromarchy contribute: send what was fixed on this machine back to the
# project. Shows the owner every change in the checkout, adds their report,
# commits on a new branch and opens one pull request (with gh), or prints the
# exact steps to do it by hand. Nothing leaves the machine without a yes.

# The commit the checkout started from: its upstream branch, else origin/main.
contrib_base() {
  git -C "$CHROMARCHY_HOME" rev-parse --verify -q '@{upstream}' 2>/dev/null ||
    git -C "$CHROMARCHY_HOME" rev-parse --verify -q origin/main 2>/dev/null
}

# contrib_changes -> "path" lines changed since the base, committed or not
contrib_changes() {
  local base
  base=$(contrib_base)
  {
    [[ -n $base ]] && git -C "$CHROMARCHY_HOME" diff --name-only "$base" HEAD 2>/dev/null
    git -C "$CHROMARCHY_HOME" status --porcelain --untracked-files=all 2>/dev/null | cut -c4-
  } | sed '/^$/d' | sort -u
}

contrib_has_changes() { [[ -n $(contrib_changes) ]]; }

# Fix ids and features the changes touch, for the title and body.
contrib_fix_ids() { contrib_changes | sed -n 's|^fixes/\([^/]*\)/.*|\1|p' | sort -u; }

cmd_contribute() {
  local feature=""
  while (( $# )); do
    case $1 in
      -h | --help)
        say "Usage: chromarchy contribute [feature]"
        say "Shows your changes to the chromarchy checkout, adds your report and opens a pull request."
        return 0 ;;
      -*) die "contribute: unknown option $1" ;;
      *) feature=$1 ;;
    esac
    shift
  done
  have git || die "contribute needs git"
  git -C "$CHROMARCHY_HOME" rev-parse --git-dir >/dev/null 2>&1 ||
    die "$CHROMARCHY_HOME is not a git checkout; reinstall with the installer to contribute"

  head1 "Contributing your fix back to Chromarchy"
  if ! contrib_has_changes; then
    say "Your chromarchy checkout ($CHROMARCHY_HOME) has no changes, so there is no fix to send yet."
    say "If something was fixed by changing the system directly, ask your coding agent to turn it into a"
    say "fix module (AGENTS.md, step 4), then run chromarchy contribute again."
    say ""
    if ask_yn "Send just this machine's report instead? It still helps the next owner." y; then
      (cmd_report) || true
    fi
    return 0
  fi

  local board
  board=$(jq -r '.machine.board // empty' "$STATE_DIR/latest.json" 2>/dev/null)
  [[ -n $board ]] || board=$(identify_json | jq -r .board)

  # A fix pull request carries the report that proves it on real hardware.
  if ! grep -q "^reports/$board/" <<<"$(contrib_changes)"; then
    say "A fix pull request includes your report: it shows the fix working on real hardware."
    if ask_yn "Write the report now and add it to the pull request?" y; then
      cmd_check >/dev/null || true
      (REPORT_INTO=$CHROMARCHY_HOME cmd_report) ||
        say "The report was not added; you can send it later with chromarchy report."
    fi
  fi

  head1 "What will be sent"
  git -C "$CHROMARCHY_HOME" add -A
  local base
  base=$(contrib_base)
  if [[ -n $base ]]; then
    git -C "$CHROMARCHY_HOME" --no-pager diff --cached --stat "$base"
  else
    git -C "$CHROMARCHY_HOME" --no-pager diff --cached --stat
  fi
  say ""
  say "Please read it: it is public once sent. Leave out serial numbers, MAC addresses, hostnames and names."
  if ask_yn "Show the full diff?" y; then
    if [[ -n $base ]]; then
      git -C "$CHROMARCHY_HOME" diff --cached "$base"
    else
      git -C "$CHROMARCHY_HOME" diff --cached
    fi
  fi
  say ""
  say "Before sending a fix, prove it: chromarchy revert <id>, check fails; chromarchy fix <id>, check passes."
  ask_yn "Is it proven, and is this everything you want to send?" n || {
    say "Not sent. Your changes stay in $CHROMARCHY_HOME (staged). Run chromarchy contribute when ready."
    return 0; }

  local ids title default_title id branch
  ids=$(contrib_fix_ids | paste -sd, - | sed 's/,/, /g')
  default_title="$board: ${feature:+$feature fix}${feature:-fixes}${ids:+ ($ids)}"
  title=$(ask_text "One-line title for the pull request [$default_title]:")
  title=${title:-$default_title}
  id=$(od -An -N3 -tx1 /dev/urandom | tr -d ' \n')
  branch=$(git -C "$CHROMARCHY_HOME" branch --show-current 2>/dev/null)
  # A second run after sending by hand reuses the branch it made the first time.
  [[ $branch == chromarchy/* ]] || branch=""

  # Commit on a new branch, so main stays as it was for chromarchy update.
  local name email gh_ok=0 me=""
  if have gh && gh auth status >/dev/null 2>&1; then
    gh_ok=1
    me=$(gh api user --jq .login 2>/dev/null) || gh_ok=0
  fi
  name=$(git -C "$CHROMARCHY_HOME" config user.name || true)
  email=$(git -C "$CHROMARCHY_HOME" config user.email || true)
  [[ -z $name ]] && name=${me:-chromarchy contributor}
  [[ -z $email ]] && email=${me:+$me@users.noreply.github.com}
  [[ -z $email ]] && email=contributor@users.noreply.github.com
  if [[ -z $branch ]]; then
    branch=chromarchy/$board-${feature:-fix}-$id
    git -C "$CHROMARCHY_HOME" checkout -q -b "$branch" || die "could not create branch $branch"
  fi
  if ! git -C "$CHROMARCHY_HOME" diff --cached --quiet; then
    git -C "$CHROMARCHY_HOME" -c user.name="$name" -c user.email="$email" \
      commit -q -m "$title" -m "Sent with chromarchy contribute (v$CHROMARCHY_VERSION)." ||
      die "git commit failed; your changes are still in $CHROMARCHY_HOME"
  fi
  say "${C_G}Committed on branch $branch${C_N}"

  local body
  body=$(sed -e 's/^- \[ \] A fix/- [x] A fix/' \
             -e "$(grep -q "^reports/" <<<"$(contrib_changes)" && echo 's/^- \[ \] A report/- [x] A report/')" \
             -e "s/^\*\*Board(s):\*\*.*/**Board(s):** $board/" \
             "$CHROMARCHY_HOME/.github/PULL_REQUEST_TEMPLATE.md" 2>/dev/null)
  body+=$'\n'"$title"$'\n\n'"Sent with \`chromarchy contribute\` (v$CHROMARCHY_VERSION)."

  if (( gh_ok )); then
    if contrib_open_pr "$me" "$branch" "$title" "$body"; then
      return 0
    fi
    err "Opening the pull request with gh failed; the steps below do it by hand."
  fi
  contrib_manual_steps "$branch"
}

contrib_open_pr() { # <login> <branch> <title> <body>
  local me=$1 branch=$2 title=$3 body=$4
  local owner=${UPSTREAM%%/*} name=${UPSTREAM#*/} repo url i
  if [[ $me == "$owner" ]]; then
    repo=$UPSTREAM
  else
    gh api -X POST "repos/$UPSTREAM/forks" >/dev/null || return 1
    repo=$me/$name
    for i in 1 2 3 4 5; do gh api "repos/$repo" >/dev/null 2>&1 && break; sleep "$i"; done
  fi
  ask_yn "Push branch $branch to github.com/$repo and open a pull request on github.com/$UPSTREAM?" y || {
    contrib_manual_steps "$branch"; return 0; }
  git -C "$CHROMARCHY_HOME" -c credential.helper= -c credential.helper='!gh auth git-credential' \
    push -q "https://github.com/$repo.git" "HEAD:refs/heads/$branch" || return 1
  url=$(gh api -X POST "repos/$UPSTREAM/pulls" -f title="$title" -f head="$me:$branch" \
    -f base=main -f body="$body" --jq .html_url) || return 1
  say "${C_G}Opened $url${C_N}"
  say "A maintainer reviews every fix. Thank you: the next owner of this board gets it for free."
  say "To go back to the released version later: git -C $CHROMARCHY_HOME checkout main"
}

contrib_manual_steps() { # <branch>
  local branch=$1 name=${UPSTREAM#*/}
  say ""
  say "Your fix is committed on branch $branch in $CHROMARCHY_HOME. To send it:"
  say ""
  say "  Easiest: install and sign in to the GitHub CLI, then run this again:"
  say "    sudo pacman -S --needed github-cli && gh auth login"
  say "    chromarchy contribute"
  say ""
  say "  By hand: fork https://github.com/$UPSTREAM on GitHub, then"
  say "    cd $CHROMARCHY_HOME"
  say "    git push https://github.com/<your-github-name>/$name.git $branch"
  say "  and open the link GitHub prints, or https://github.com/$UPSTREAM/compare"
}
