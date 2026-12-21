# shellcheck shell=bash
# Build pacman packages from this checkout with makepkg and install them.
# Nothing is installed from a binary the user has not seen the recipe for.

# pkgbuild_version <PKGBUILD> -> [epoch:]pkgver-pkgrel, read with sed (never sourced).
pkgbuild_version() {
  local f=$1 ver rel epoch
  ver=$(sed -n "s/^pkgver=['\"]\{0,1\}\([^'\" ]*\).*/\1/p" "$f" | head -1)
  rel=$(sed -n "s/^pkgrel=['\"]\{0,1\}\([^'\" ]*\).*/\1/p" "$f" | head -1)
  epoch=$(sed -n "s/^epoch=['\"]\{0,1\}\([^'\" ]*\).*/\1/p" "$f" | head -1)
  printf '%s%s-%s' "${epoch:+$epoch:}" "$ver" "$rel"
}

# pkg_installed_at <pkgname> <version>: true when that exact version is installed.
pkg_installed_at() {
  have pacman || return 1
  [[ $(pacman -Q "$1" 2>/dev/null | awk '{print $2}') == "$2" ]]
}

# pkg_all_current <package_dir> <pkgnames...>: every package installed at the recipe's version.
pkg_all_current() {
  local dir=$1; shift
  local want p
  want=$(pkgbuild_version "$CHROMARCHY_HOME/$dir/PKGBUILD")
  for p in "$@"; do
    pkg_installed_at "$p" "$want" || return 1
  done
}

# pkg_build_install <package_dir> <pkgnames...>
pkg_build_install() {
  local dir=$1; shift
  local src=$CHROMARCHY_HOME/$dir name build
  (( EUID != 0 )) || { err "makepkg cannot run as root; run chromarchy as your own user"; return 1; }
  [[ -f $src/PKGBUILD ]] || { err "no PKGBUILD in $dir"; return 1; }
  have makepkg || { err "makepkg not found: sudo pacman -S --needed base-devel"; return 1; }
  have git || { err "git not found: sudo pacman -S --needed git"; return 1; }
  name=$(basename "$dir")
  build=$CACHE_DIR/build/$name
  rm -rf "$build"
  mkdir -p "$CACHE_DIR/build"
  cp -r "$src" "$build" || return 1
  say "-- Building $name in $build"
  (cd "$build" && makepkg -sf --noconfirm) || { err "makepkg failed for $name"; return 1; }
  local -a files=()
  local f p base
  while IFS= read -r f; do
    base=$(basename "$f")
    for p in "$@"; do
      # <pkgname>-<ver>-<rel>-<arch>.pkg.tar.*: strip the last three fields.
      [[ ${base%-*-*-*} == "$p" ]] && files+=("$f")
    done
  done < <(cd "$build" && makepkg --packagelist 2>/dev/null)
  (( ${#files[@]} == $# )) || { err "could not find built packages for: $*"; return 1; }
  for f in "${files[@]}"; do [[ -f $f ]] || { err "missing $f"; return 1; }; done
  # Packages renamed from omarchy-redrix list the old name in replaces=().
  # pacman -U ignores replaces= and stops on the conflict, so remove the old
  # package first (its files come straight back from the new one).
  # Everything below needs root. Get sudo's password now, and if its prompt
  # times out, wait for the user instead of throwing the build away.
  root_ready || { err "sudo did not get a password; $name is built but not installed. Run the same command again to rebuild and install it."; return 1; }
  local old
  local -a olds=()
  for old in $(sed -n "s/^[[:space:]]*replaces=(\(.*\))/\1/p" "$src/PKGBUILD" | tr -d "'\""); do
    pacman -Q "$old" >/dev/null 2>&1 && olds+=("$old")
  done
  if (( ${#olds[@]} )); then
    say "-- Removing ${olds[*]}, which $name replaces"
    pkg_remove "${olds[@]}" || return 1
  fi
  say "-- Installing: $*"
  # No --noconfirm: pacman asks before replacing a conflicting package (such as
  # omarchy-redrix's chromebook-audio-cros), which --noconfirm would refuse.
  if [[ ${CHROMARCHY_ASSUME:-} == yes ]] || ! { : </dev/tty; } 2>/dev/null; then
    as_root pacman -U --needed --noconfirm "${files[@]}"
  else
    as_root pacman -U --needed "${files[@]}" </dev/tty
  fi
}

# pkg_remove <pkgnames...>: remove whichever are installed.
pkg_remove() {
  local -a inst=()
  local p
  for p in "$@"; do pacman -Q "$p" >/dev/null 2>&1 && inst+=("$p"); done
  (( ${#inst[@]} )) || { say "-- Not installed: $*"; return 0; }
  as_root pacman -R --noconfirm "${inst[@]}"
}
