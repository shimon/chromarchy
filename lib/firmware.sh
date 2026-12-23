# shellcheck shell=bash
# Is there a newer MrChromebox firmware, and how to install it.
#
# Chromarchy never flashes firmware, unloads drivers or downloads the flashing
# script. This file only looks up the latest release number and prints the
# steps for the owner to run (chromarchy fix firmware).

# The release list MrChromebox's own Firmware Utility Script uses. It is read
# as text and never sourced or run.
MRCHROMEBOX_SOURCES=https://raw.githubusercontent.com/MrChromebox/scripts/main/sources.sh
MRCHROMEBOX_CACHE_MIN=720  # look again after 12 hours

# firmware_sources -> MrChromebox's release list, from the cache or the network.
# Fails quietly when offline.
firmware_sources() {
  local cache=$CACHE_DIR/mrchromebox-sources.sh text
  if [[ -n $(find "$cache" -mmin "-$MRCHROMEBOX_CACHE_MIN" 2>/dev/null) ]]; then
    cat "$cache"
    return
  fi
  have curl || return 1
  text=$(curl -fsSL --max-time 5 "$MRCHROMEBOX_SOURCES" 2>/dev/null) || return 1
  [[ $text == *release_current_version=* ]] || return 1
  { mkdir -p "$CACHE_DIR" && printf '%s\n' "$text" >"$cache.$$" && mv "$cache.$$" "$cache"; } 2>/dev/null
  printf '%s\n' "$text"
}

# firmware_update BIOS_VERSION BOARD -> "state<US>installed<US>latest"
#   state: update | current | unknown (offline, or a version we cannot read)
#   latest: a version, or "hotfix YYYY-MM-DD" where MrChromebox has replaced
#   the release with a newer build for this board
firmware_update() {
  local installed=${1#MrChromebox-} board=$2 sources latest hotfix built state=current
  [[ $installed =~ ^[0-9]+(\.[0-9]+)* ]] && installed=${BASH_REMATCH[0]} || installed=""
  sources=$(firmware_sources) || sources=""
  latest=$(sed -n 's/^export release_current_version="\([0-9][0-9.]*\)".*/\1/p' <<<"$sources" | head -1)
  if [[ -z $installed || -z $latest ]]; then
    printf 'unknown\x1f%s\x1f%s' "$installed" "$latest"
    return
  fi
  hotfix=$(sed -n "s/^[[:space:]]*\[$board\]=\"\{0,1\}\([0-9]\{8\}\).*/\1/p" <<<"$sources" | head -1)
  if [[ -n $hotfix ]]; then
    # bios_date is MM/DD/YYYY
    built=$(readf /sys/class/dmi/id/bios_date | sed -n 's|^\(..\)/\(..\)/\(....\)$|\3\1\2|p')
    latest="hotfix ${hotfix:0:4}-${hotfix:4:2}-${hotfix:6:2}"
    if [[ -z $built ]]; then state=unknown
    elif (( 10#$built < 10#$hotfix )); then state=update; fi
  elif ! ver_ge "$installed" "$latest"; then
    state=update
  fi
  printf '%s\x1f%s\x1f%s' "$state" "$installed" "$latest"
}

# chromarchy fix firmware: print the upgrade steps. Runs none of them.
firmware_instructions() {
  local ident bios board state installed latest
  ident=$(identify_json)
  bios=$(jq -r .firmware.version <<<"$ident")
  board=$(jq -r .board <<<"$ident")
  head1 "MrChromebox firmware upgrade"
  if [[ $bios != MrChromebox* ]]; then
    say "This machine's firmware is '${bios:-unknown}', not MrChromebox UEFI, so there is nothing to upgrade."
    say "To install it for the first time: https://docs.mrchromebox.tech/docs/firmware/"
    return 0
  fi
  IFS=$'\x1f' read -r state installed latest <<<"$(firmware_update "$bios" "$board")"
  case $state in
    current)
      say "You have ${installed}, the latest release. Nothing to do."
      return 0 ;;
    update) say "Installed: ${installed}   Latest: ${latest}" ;;
    *) say "Installed: ${bios#MrChromebox-}   Latest: could not look it up; MrChromebox's script will show it" ;;
  esac
  cat <<EOF2
What changed: https://docs.mrchromebox.tech/docs/news.html

Chromarchy does not flash firmware. These are the steps to run yourself:

1. Save your work, plug in the charger and keep it plugged in. Do not turn the
   machine off while the firmware is being written.

2. Run MrChromebox's Firmware Utility Script:

     cd; curl -LOf https://mrchromebox.tech/firmware-util.sh && sudo bash firmware-util.sh

   The script needs dmidecode. If you do not have it, "chromarchy tools" offers
   to install it.

3. Choose "Install/Update UEFI (Full ROM) Firmware" and follow the prompts.
   To keep a copy of what you have now, use the menu's firmware backup first.

4. Reboot, then run: chromarchy check

If step 2 stops with "Flashrom is unable to read current firmware" and
"/dev/mem mmap failed: Operation not permitted", the spi_intel_pci driver is
holding the flash chip. Unload it, then repeat step 2:

     sudo modprobe -r spi_intel_pci

This lasts until the next boot, when the driver loads again.
EOF2
  if exists /sys/module/spi_intel_pci; then
    say "spi_intel_pci is loaded on this machine now, so expect to need this."
  fi
  say ""
  say "Full guide: https://docs.mrchromebox.tech/docs/firmware/updating-firmware.html"
  say "Nothing was changed."
}
