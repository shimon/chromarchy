# shellcheck shell=bash
# shellcheck disable=SC2034
# chromarchy keys: show, test and tweak the Chromebook keyboard.
#
# Everything lives in the owner's Hyprland config, so no root and no daemon:
#   ~/.config/hypr/chromarchy-keys.lua   generated; top-row bindings and tweaks
#   ~/.config/xkb/symbols/chromarchy     the tweaks' key definitions (XKB)
#   one marked line at the end of ~/.config/hypr/hyprland.lua that loads the
#   Lua file only if it exists, so a config shared with other machines is safe.
# Tweaks apply only to the built-in keyboard (a per-device Hyprland setting),
# so external keyboards keep their normal layout.

KEYS_CFG=${XDG_CONFIG_HOME:-$HOME/.config}
KEYS_LUA=$KEYS_CFG/hypr/chromarchy-keys.lua
KEYS_MAIN=$KEYS_CFG/hypr/hyprland.lua
KEYS_XKB=$KEYS_CFG/xkb/symbols/chromarchy
KEYS_LOADER_TAG="-- chromarchy keys"
KEYS_LOADER='do local f = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/chromarchy-keys.lua"; local h = io.open(f, "r"); if h then h:close(); dofile(f) end end '"$KEYS_LOADER_TAG"
# Blocks the hypr-top-row-keys fix (and omarchy-redrix) used to append to bindings.lua.
KEYS_OLD_MARKERS=("-- chromarchy: Chromebook top row" "-- omarchy-redrix: Chromebook top row")

# --- Tweaks -------------------------------------------------------------------------------
KEY_TWEAKS=(launcher-ctrl lctrl-super ralt-super rctrl-dictation)
declare -A KT_TITLE=(
  [launcher-ctrl]="Launcher (Search) key acts as Ctrl"
  [lctrl-super]="Left Ctrl acts as Super"
  [ralt-super]="Right Alt acts as Super"
  [rctrl-dictation]="Right Ctrl is push-to-talk dictation (hold to talk)"
)
declare -A KT_XKB=(
  [launcher-ctrl]=launcher_ctrl [lctrl-super]=lctrl_super
  [ralt-super]=ralt_super [rctrl-dictation]=rctrl_free
)
# kb_options (globs) that remap the same key. They are left out on the built-in
# keyboard while the tweak is on; other keyboards keep them.
declare -A KT_CONFLICTS=(
  [launcher-ctrl]="ctrl:swap_lwin_lctl ctrl:swap_lalt_lctl_lwin altwin:* compose:lwin* lv3:lwin_switch* lv3:win_switch*"
  [lctrl-super]="ctrl:swap_lwin_lctl ctrl:swap_lalt_lctl ctrl:swap_lalt_lctl_lwin ctrl:lctrl_meta ctrl:hyper_capscontrol compose:lctrl*"
  [ralt-super]="compose:ralt lv3:ralt_* ctrl:swap_ralt_rctl ctrl:ralt_rctrl altwin:*"
  [rctrl-dictation]="compose:rctrl* lv3:switch ctrl:rctrl_ralt ctrl:swap_ralt_rctl ctrl:swap_rwin_rctl"
)

keys_is_tweak() { [[ -n ${KT_TITLE[$1]:-} ]]; }

# --- Top row ----------------------------------------------------------------------------
# Vivaldi scan codes (function_row_physmap) -> "label|keysym".
declare -A KEYS_VIVALDI=(
  [EA]="Back|XF86Back" [E9]="Forward|XF86Forward" [E7]="Refresh|XF86Reload"
  [91]="Fullscreen|XF86FullScreen" [92]="Overview|XF86LaunchA" [93]="Screenshot|Print"
  [94]="Brightness down|XF86MonBrightnessDown" [95]="Brightness up|XF86MonBrightnessUp"
  [96]="Privacy screen|XF86PrivacyScreenToggle"
  [97]="Keyboard light down|XF86KbdBrightnessDown" [98]="Keyboard light up|XF86KbdBrightnessUp"
  [9E]="Keyboard light on/off|XF86KbdLightOnOff"
  [90]="Previous track|XF86AudioPrev" [99]="Next track|XF86AudioNext" [9A]="Play/pause|XF86AudioPlay"
  [9B]="Microphone mute|XF86AudioMicMute"
  [A0]="Mute|XF86AudioMute" [AE]="Volume down|XF86AudioLowerVolume" [B0]="Volume up|XF86AudioRaiseVolume"
)
# Laptops without a physmap: the classic Chromebook top row.
KEYS_CLASSIC_ROW="EA E9 E7 91 92 94 95 A0 AE B0"

# What Omarchy (and the Chromarchy top-row bindings) do with each key, when
# Hyprland is not running to ask. "@" marks a Chromarchy binding.
declare -A KEYS_ACTION=(
  [XF86Back]="Back, in the browser and file manager" [XF86Forward]="Forward, in the browser"
  [XF86Reload]="Reload, in the browser"
  [XF86FullScreen]="@Full screen" [XF86LaunchA]="@Apps (Shift: Omarchy menu)"
  [Print]="Screenshot (Alt: screen recording)" [XF86SelectiveScreenshot]="@Screenshot"
  [XF86MonBrightnessDown]="Screen brightness down" [XF86MonBrightnessUp]="Screen brightness up"
  [XF86KbdBrightnessDown]="Keyboard brightness down" [XF86KbdBrightnessUp]="Keyboard brightness up"
  [XF86KbdLightOnOff]="Keyboard backlight cycle" [XF86PrivacyScreenToggle]=""
  [XF86AudioMute]="Mute" [XF86AudioLowerVolume]="Volume down" [XF86AudioRaiseVolume]="Volume up"
  [XF86AudioPrev]="Previous track" [XF86AudioNext]="Next track" [XF86AudioPlay]="Play"
  [XF86AudioMicMute]="Mute microphone"
)

# Names for physical keys by XKB key code, for the live test.
declare -A KEYS_PHYS=(
  [9]="Esc" [22]="Backspace" [23]="Tab" [36]="Enter" [65]="Space"
  [133]="Launcher (Search)" [37]="Left Ctrl" [64]="Left Alt" [108]="Right Alt" [105]="Right Ctrl"
  [50]="Left Shift" [62]="Right Shift" [166]="Back" [167]="Forward" [181]="Refresh"
  [380]="Fullscreen" [128]="Overview" [107]="Screenshot" [642]="Screenshot"
  [232]="Brightness down" [233]="Brightness up" [236]="Keyboard light on/off"
  [237]="Keyboard light down" [238]="Keyboard light up" [641]="Privacy screen"
  [121]="Mute" [122]="Volume down" [123]="Volume up" [256]="Microphone mute"
  [124]="Power" [150]="Lock" [605]="Quick Insert"
  [111]="Up" [116]="Down" [113]="Left" [114]="Right"
)

# --- Reading the current state ----------------------------------------------------------

hypr_live() { have hyprctl && [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; }

keys_installed() { [[ -f $KEYS_LUA ]] && grep -qF -- "$KEYS_LOADER_TAG" "$KEYS_MAIN" 2>/dev/null; }

# Enabled tweaks, one per line, from the generated file's header.
keys_enabled() {
  [[ -f $KEYS_LUA ]] || return 0
  sed -n 's/^-- tweaks: *//p' "$KEYS_LUA" | head -1 | tr ' ' '\n' | sed '/^$/d'
}
keys_on() { keys_enabled | grep -qx -- "$1"; }

# Hyprland's name for the built-in keyboard.
keys_device() {
  local n
  if hypr_live; then
    n=$(hyprctl devices -j 2>/dev/null | jq -r '.keyboards[]?.name' 2>/dev/null |
      grep -m1 -E '^(at-translated-set-2-keyboard|cros-ec-keyboard|cros_ec)' || true)
    [[ -n $n ]] && { echo "$n"; return; }
  fi
  n=$(sed -n 's/^N: Name="\(.*\)"$/\1/p' "$R/proc/bus/input/devices" 2>/dev/null |
    grep -m1 -iE '^(AT Translated Set 2 keyboard|cros-ec-keyboard|cros_ec)' || true)
  if [[ -n $n ]]; then
    tr '[:upper:] ' '[:lower:]-' <<<"$n"
  else
    echo at-translated-set-2-keyboard
  fi
}

# The top row's scan codes, left to right.
keys_physmap() {
  local f
  f=$(compgen -G "$R/sys/bus/serio/devices/serio*/function_row_physmap" | head -1)
  if [[ -n $f ]]; then tr 'a-f' 'A-F' <"$f"; else echo "$KEYS_CLASSIC_ROW"; fi
}

# A global input option (kb_layout, kb_options...), from Hyprland or input.lua.
keys_input_option() {
  local v=""
  if hypr_live; then
    v=$(hyprctl getoption "input:$1" -j 2>/dev/null | jq -r '.str // .value // empty' 2>/dev/null)
    [[ $v == "[[EMPTY]]" ]] && v=""
    printf '%s' "$v"
    return
  fi
  # Not running: the last uncommented assignment in the owner's input.lua.
  v=$(grep -hE "^[[:space:]]*$1[[:space:]]*=" "$KEYS_CFG/hypr/input.lua" 2>/dev/null |
    tail -1 | sed -E 's/^[^=]*=[[:space:]]*"([^"]*)".*/\1/')
  printf '%s' "$v"
}

# kb_options the given tweaks leave out on the built-in keyboard.
keys_dropped_options() { # keys_dropped_options "<options>" tweak...
  local opts=$1 o t g; shift
  local -a out=()
  IFS=, read -ra all <<<"$opts"
  for o in "${all[@]}"; do
    for t in "$@"; do
      for g in ${KT_CONFLICTS[$t]}; do
        # shellcheck disable=SC2053
        [[ $o == $g ]] && { out+=("$o"); continue 3; }
      done
    done
  done
  (( ${#out[@]} )) && printf '%s\n' "${out[@]}"
  return 0
}

# Hyprland's binds as JSON ([] when it is not running).
keys_binds_json() {
  local j=""
  hypr_live && j=$(hyprctl binds -j 2>/dev/null)
  jq -e 'type == "array"' >/dev/null 2>&1 <<<"$j" || j='[]'
  printf '%s' "$j"
}

# --- The map ---------------------------------------------------------------------------

keys_map_json() {
  local binds layout options dev installed=false kbl
  local -a on=()
  mapfile -t on < <(keys_enabled)
  keys_installed && installed=true
  binds=$(keys_binds_json)
  layout=$(keys_input_option kb_layout)
  options=$(keys_input_option kb_options)
  dev=$(keys_device)
  kbl=$(compgen -G "$R/sys/class/leds/*kbd_backlight*" | head -1)

  local row="" code entry label sym action pos=0
  for code in $(keys_physmap); do
    pos=$((pos + 1))
    entry=${KEYS_VIVALDI[$code]:-"Key $code|"}
    label=${entry%%|*} sym=${entry#*|}
    action=${KEYS_ACTION[$sym]:-}
    row+=$(jq -nc --argjson pos "$pos" --arg code "$code" --arg label "$label" --arg sym "$sym" \
      --arg action "$action" '{pos: $pos, code: $code, label: $label, keysym: $sym, action: $action}')$'\n'
  done
  local dropped=""
  (( ${#on[@]} )) && dropped=$(keys_dropped_options "$options" "${on[@]}")

  jq -n --argjson installed "$installed" --arg device "$dev" \
    --arg tweaks_on "${on[*]:-}" --arg layout "$layout" --arg options "$options" \
    --arg dropped "$dropped" --arg kbl "${kbl##*/}" --argjson binds "$binds" \
    --argjson live "$(hypr_live && echo true || echo false)" \
    --argjson dictation "$(have omarchy-dictation && echo true || echo false)" \
    --argjson row "$(jq -sc . <<<"$row")" \
    --argjson defs "$(for t in "${KEY_TWEAKS[@]}"; do jq -nc --arg id "$t" --arg title "${KT_TITLE[$t]}" '{id: $id, title: $title}'; done | jq -sc .)" '
    def on($t): ($tweaks_on | split(" ") | index($t)) != null;
    def bound($sym; $mask):
      [$binds[] | select((.key | ascii_downcase) == ($sym | ascii_downcase) and .modmask == $mask
        and (.release | not))] | first;
    def ctrl_keys($active): ([if on("launcher-ctrl") then "Launcher" else empty end,
                     if on("lctrl-super") or ($active | index("compose:lctrl")) then empty else "Left Ctrl" end,
                     if on("rctrl-dictation") or ($active | index("compose:rctrl")) then empty else "Right Ctrl" end]);
    ($options | split(",") | map(select(. != ""))) as $opts
    | ($dropped | split("\n") | map(select(. != ""))) as $drop
    | ($opts - $drop) as $active
    | {
      installed: $installed, live: $live, device: $device,
      tweaks: [$defs[] | . + {on: on(.id)}],
      top_row: [$row[] |
        (if $live then bound(.keysym; 0) else null end) as $b
        | .action = (if $b then ($b.description // ($b.dispatcher + " " + $b.arg))
                     elif $live then (if (.action | startswith("@")) or .action == "" then ""
                                      elif (.keysym | test("^XF86(Back|Forward|Reload)$")) then .action else "" end)
                     elif (.action | startswith("@")) then (if $installed then .action[1:] else "" end)
                     else .action end)
        | .action = (if .action == "" then "nothing" else .action end)],
      modifiers: [
        {key: "Launcher (Search)", acts_as: (if on("launcher-ctrl") then "Ctrl" else "Super (Omarchy shortcuts)" end)},
        {key: "Left Ctrl", acts_as: (if on("lctrl-super") then "Super"
            elif ($active | index("compose:lctrl")) then "Compose (your kb_options: compose:lctrl), so no Left Ctrl"
            else "Ctrl" end)},
        {key: "Left Alt", acts_as: "Alt"},
        {key: "Right Alt", acts_as: (if on("ralt-super") then "Super"
            elif ($layout | test("ralt_super")) then "Super (your own XKB symbols)"
            elif ($layout | test("\\+")) then "Alt, unless your extra XKB symbols (\($layout)) change it"
            elif ($active | index("compose:ralt")) then "Compose (your kb_options)"
            else "Alt; held alone: push-to-talk, if Omarchy dictation is set up" end)},
        {key: "Right Ctrl", acts_as: (if on("rctrl-dictation") then "Push-to-talk dictation (hold to talk)"
              + (if $dictation then "" else "; set up dictation first: Omarchy menu > Setup > Defaults > Dictation" end)
            elif ($active | index("compose:rctrl")) then "Compose (your kb_options)"
            else "Ctrl" end)}
      ],
      brightness: {
        screen: "Brightness down / Brightness up (Shift: minimum / maximum, Alt: fine steps)",
        keyboard: (if $kbl == "" then "This keyboard has no backlight"
          elif ([$row[] | select(.keysym | test("^XF86Kbd"))] | length) > 0 then
            "Keyboard light keys on the top row (also Ctrl + Brightness down / up)"
          elif (ctrl_keys($active) | length) == 0 then "Ctrl + Brightness down / up, but no key acts as Ctrl"
          else (ctrl_keys($active) | join(" or ")) + " + Brightness down / up" end)
      },
      settings: {layout: $layout, options: $opts, left_out_on_builtin: $drop}
    }'
}

keys_print_map() {
  local j=$1
  head1 "Chromebook keyboard"
  jq -r --arg B "$C_B" --arg N "$C_N" --arg D "$C_D" '
    "Top row, left to right:",
    (.top_row[] | "  \(.label | .[0:22] | . + (" " * (22 - length)))  \(.action)"),
    "",
    "\($B)Screen brightness:\($N)   \(.brightness.screen)",
    "\($B)Keyboard backlight:\($N)  \(.brightness.keyboard)",
    "",
    "Bottom row:",
    (.modifiers[] | "  \(.key | . + (" " * (20 - length)))\(.acts_as)"),
    "",
    "Tweaks (built-in keyboard only):",
    (.tweaks | to_entries[] | "  \(.key + 1). [\(if .value.on then "x" else " " end)] \(.value.id | . + (" " * (16 - length))) \(.value.title)"),
    (if (.settings.left_out_on_builtin | length) > 0 then
      "", "Left out on the built-in keyboard (they remap the same keys as a tweak): \(.settings.left_out_on_builtin | join(", "))"
     else empty end),
    (if (.settings.layout | test("\\+")) and ([.tweaks[] | select(.on)] | length) > 0 then
      "Your extra XKB symbols in kb_layout (\(.settings.layout)) are left out on the built-in keyboard."
     else empty end),
    (if .installed then empty else "",
      "Fullscreen and Overview are not bound yet: chromarchy keys default" end),
    (if .live then empty else "\($D)(Hyprland is not running here, so actions are Omarchy'"'"'s defaults.)\($N)" end)
  ' <<<"$j"
}

# --- Writing the config --------------------------------------------------------------------

lua_str() { local s=${1//\\/\\\\}; s=${s//\"/\\\"}; printf '"%s"' "$s"; }

# glob (altwin:*) -> anchored Lua pattern (^altwin:.*$)
lua_pattern() { local p=${1//./%.}; p=${p//-/%-}; p=${p//\*/.*}; printf '"^%s$"' "$p"; }

keys_generate_lua() { # keys_generate_lua device tweak...
  local dev=$1 t g symbols="" drops=""; shift
  local -A seen=()
  for t in "$@"; do
    symbols+="+chromarchy(${KT_XKB[$t]})"
    for g in ${KT_CONFLICTS[$t]}; do
      [[ -n ${seen[$g]:-} ]] && continue
      seen[$g]=1
      drops+="$(lua_pattern "$g"), "
    done
  done
  cat <<LUA
-- Generated by \`chromarchy keys\`. Edits here are overwritten: run \`chromarchy keys\` instead.
-- Loaded by the "$KEYS_LOADER_TAG" line at the end of hyprland.lua, after your own files.
-- tweaks: $*

local keyboard = $(lua_str "$dev")

-- Bind a key, replacing any earlier binding of it (Omarchy may add its own one day).
local function rebind(keys, description, action, options)
  pcall(hl.unbind, keys)
  o.bind(keys, description, action, options)
end

-- Chromebook top row. Brightness, volume and Screenshot (Print) are Omarchy's own.
rebind("XF86FullScreen", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
rebind("XF86LaunchA", "Apps", "omarchy-shell omarchy.dock apps")
rebind("SHIFT + XF86LaunchA", "Omarchy menu", { menu = "root" })
-- Some Chromebooks send "selective screenshot" instead of Print.
rebind("XF86SelectiveScreenshot", "Screenshot", "omarchy-capture-screenshot")
LUA
  (( $# )) || return 0
  cat <<LUA

-- Tweaks, on the built-in keyboard only. Its layout is your own layout plus
-- Chromarchy's key definitions (~/.config/xkb/symbols/chromarchy).
local function setting(name, fallback)
  local ok, value = pcall(hl.get_config, name)
  if ok and type(value) == "string" then return value end
  return fallback
end

local layouts = {}
for layout in (setting("input.kb_layout", "us") .. ","):gmatch("([^,]*),") do
  if layout == "" then layout = "us" end
  -- Extra symbols on your layout (like "us+custom(x)") are left out here.
  layouts[#layouts + 1] = (layout:gsub("%+.*\$", "")) .. "$symbols"
end

-- kb_options that remap the same keys as these tweaks are left out here.
local conflicting = { ${drops%, } }
local options = {}
for option in setting("input.kb_options", ""):gmatch("[^,]+") do
  local keep = true
  for _, pattern in ipairs(conflicting) do
    if option:match(pattern) then keep = false end
  end
  if keep then options[#options + 1] = option end
end

hl.device({
  name = keyboard,
  kb_layout = table.concat(layouts, ","),
  kb_variant = setting("input.kb_variant", ""),
  kb_options = table.concat(options, ","),
})
LUA
  if [[ " $* " == *" ralt-super "* ]]; then
    cat <<'LUA'

-- Right Alt is Super now. Hyprland matches bindings against the main layout,
-- where it is still Alt_R, so drop Omarchy's Right Alt push-to-talk.
pcall(hl.unbind, "ALT + Alt_R")
pcall(hl.unbind, "ISO_Level3_Shift")
LUA
  fi
  if [[ " $* " == *" rctrl-dictation "* ]]; then
    cat <<'LUA'

-- Right Ctrl (key code 105): hold to dictate with Omarchy's dictation backend.
if o.bind_hold and o.dictation_installed and o.dictation_installed() then
  o.bind_hold("code:105", "Start dictation (push-to-talk)", "omarchy-dictation start",
    "Stop dictation (push-to-talk)", "omarchy-dictation stop",
    { ignore_mods = true, device = { inclusive = true, list = { keyboard } } })
end
LUA
  fi
}

# Remove the top-row block hypr-top-row-keys used to put in bindings.lua.
keys_remove_old_block() {
  local f=$KEYS_CFG/hypr/bindings.lua tmp
  [[ -f $f ]] || return 0
  grep -qF -e "${KEYS_OLD_MARKERS[0]}" -e "${KEYS_OLD_MARKERS[1]}" "$f" || return 0
  backup_file "$f" >/dev/null
  tmp=$(mktemp "$f.XXXXXX")
  awk -v m1="${KEYS_OLD_MARKERS[0]}" -v m2="${KEYS_OLD_MARKERS[1]}" '
    $0 == m1 || $0 == m2 { skip = 1; held = 0; next }
    skip && /^o\.bind\("(SHIFT \+ )?XF86(FullScreen|LaunchA)"/ { next }
    { skip = 0
      if (held) { print ""; held = 0 }
      if ($0 == "") { held = 1; next }
      print }
    END { if (held) print "" }' "$f" >"$tmp"
  mv "$tmp" "$f"
  say "   moved the old top-row block out of $f"
}

# Reload Hyprland; on config errors run the given rollback and fail.
keys_reload() { # keys_reload rollback-function
  local errors
  hypr_live || { say "   Hyprland is not running; the change applies at next login."; return 0; }
  hyprctl reload >/dev/null 2>&1
  sleep 0.3
  errors=$(hyprctl configerrors 2>/dev/null || true)
  if [[ -n ${errors//[[:space:]]/} && $errors != *"no errors"* ]]; then
    say "   Hyprland reported config errors; undoing:"
    say "$errors"
    "$1"
    hyprctl reload >/dev/null 2>&1
    return 1
  fi
  say "   Hyprland reloaded without errors."
}

KEYS_PREV=""
keys_rollback() {
  if [[ -n $KEYS_PREV ]]; then cp -p "$KEYS_PREV" "$KEYS_LUA"; else rm -f "$KEYS_LUA"; fi
}

# Write the config with exactly these tweaks on (none = the default map).
keys_write() { # keys_write tweak...
  [[ -f $KEYS_MAIN ]] || die "no $KEYS_MAIN: chromarchy keys needs Omarchy's Lua Hyprland config"
  local dev t tmp
  for t in "$@"; do keys_is_tweak "$t" || die "unknown tweak '$t' (see: chromarchy keys tweaks)"; done
  # Keep the canonical order.
  local -a ordered=()
  for t in "${KEY_TWEAKS[@]}"; do [[ " $* " == *" $t "* ]] && ordered+=("$t"); done
  dev=$(keys_device)

  mkdir -p "${KEYS_XKB%/*}"
  cp "$CHROMARCHY_HOME/lib/keys/xkb-symbols" "$KEYS_XKB"
  KEYS_PREV=""
  if [[ -f $KEYS_LUA ]]; then
    KEYS_PREV=$(mktemp)
    cp -p "$KEYS_LUA" "$KEYS_PREV"
  fi
  tmp=$(mktemp "$KEYS_LUA.XXXXXX")
  keys_generate_lua "$dev" "${ordered[@]}" >"$tmp"
  mv "$tmp" "$KEYS_LUA"
  if ! grep -qF -- "$KEYS_LOADER_TAG" "$KEYS_MAIN"; then
    backup_file "$KEYS_MAIN"
    printf '\n%s\n' "$KEYS_LOADER" >>"$KEYS_MAIN"
    say "   added one line to the end of $KEYS_MAIN to load $KEYS_LUA"
  fi
  keys_remove_old_block
  say "-- Keyboard: top-row bindings${ordered[*]:+, tweaks: ${ordered[*]}} (built-in keyboard: $dev)"
  local rc=0
  keys_reload keys_rollback || rc=1
  [[ -n $KEYS_PREV ]] && rm -f "$KEYS_PREV"
  return $rc
}

# Take out everything chromarchy keys added.
keys_remove() {
  local tmp
  rm -f "$KEYS_LUA" "$KEYS_XKB"
  rmdir "${KEYS_XKB%/*}" "${KEYS_XKB%/*/*}" 2>/dev/null || true
  if grep -qF -- "$KEYS_LOADER_TAG" "$KEYS_MAIN" 2>/dev/null; then
    backup_file "$KEYS_MAIN" >/dev/null
    tmp=$(mktemp "$KEYS_MAIN.XXXXXX")
    # Drop the loader line and the blank line we put before it.
    awk -v tag="$KEYS_LOADER_TAG" '
      index($0, tag) { held = 0; next }
      { if (held) { print ""; held = 0 }
        if ($0 == "") { held = 1; next }
        print }
      END { if (held) print "" }' "$KEYS_MAIN" >"$tmp"
    mv "$tmp" "$KEYS_MAIN"
  fi
  keys_remove_old_block
  say "-- Removed Chromarchy's keyboard bindings and tweaks; Omarchy's defaults apply."
  keys_reload true
}

# --- Live test ------------------------------------------------------------------------------

# XKB key code -> keysym for the built-in keyboard, as "code<TAB>keysym" lines.
keys_keysym_table() {
  have xkbcli || return 0
  local layout options variant t dropped
  local -a on=()
  mapfile -t on < <(keys_enabled)
  layout=$(keys_input_option kb_layout); layout=${layout:-us}
  options=$(keys_input_option kb_options)
  variant=$(keys_input_option kb_variant)
  if (( ${#on[@]} )); then
    layout=${layout%%,*}; layout=${layout%%+*}
    for t in "${on[@]}"; do layout+="+chromarchy(${KT_XKB[$t]})"; done
    dropped=$(keys_dropped_options "$options" "${on[@]}")
    options=$(tr ',' '\n' <<<"$options" | grep -vxF -f <(printf '%s\n' "$dropped") | paste -sd, -)
  fi
  xkbcli compile-keymap --layout "${layout%%,*}" --variant "${variant%%,*}" --options "$options" 2>/dev/null |
    awk '
      /xkb_keycodes/ { sec = "k" } /xkb_symbols/ { sec = "s" } /xkb_types|xkb_compat/ { sec = "" }
      sec == "k" && match($0, /<[^>]+> *= *[0-9]+;/) {
        s = substr($0, RSTART, RLENGTH); n = s; sub(/>.*/, "", n); sub(/^</, "", n)
        c = s; sub(/.*= */, "", c); sub(/;/, "", c); code[n] = c }
      sec == "k" && /alias/ && match($0, /<[^>]+> *= *<[^>]+>/) {
        s = substr($0, RSTART, RLENGTH); split(s, p, /[<> =]+/); alias[p[2]] = p[3] }
      sec == "s" && /key </ { cur = $0; sub(/.*key </, "", cur); sub(/>.*/, "", cur); got = 0 }
      sec == "s" && cur != "" && !got && /\[/ {
        s = $0; gsub(/(symbols|actions)\[[^]]*\]/, "", s)
        if (s !~ /\[/) next
        sub(/^[^[]*\[ */, "", s); sub(/[ ,\]].*/, "", s)
        if (s != "") { sym[cur] = s; got = 1 } }
      END {
        for (a in alias) if (!(a in code) && (alias[a] in code)) code[a] = code[alias[a]]
        for (n in sym) if (n in code) print code[n] "\t" sym[n] }'
}

keys_test() {
  hypr_live || die "the key test listens through Hyprland: run it in a terminal on the Hyprland desktop"
  local log syms binds line code state sym phys mods=0 bit desc last_esc=0 now
  log="${XDG_RUNTIME_DIR:-/tmp}/chromarchy-keytest.$$"
  : >"$log"
  syms=$(keys_keysym_table)
  binds=$(keys_binds_json)
  declare -A SYM=()
  while IFS=$'\t' read -r code sym; do [[ -n $code ]] && SYM[$code]=$sym; done <<<"$syms"

  # Hyprland's Lua calls this on every key; it appends to $log while the test runs.
  local lua logq
  logq=$(lua_str "$log")
  lua='chromarchy_keytest = '"$logq"'
if not chromarchy_keytest_hooked then
  chromarchy_keytest_hooked = true
  hl.on("input.keyboard.key", function(code, _, state)
    if not chromarchy_keytest then return end
    local f = io.open(chromarchy_keytest, "a")
    if f then f:write(code, " ", state, "\n") f:close() end
  end)
end'
  local r
  r=$(hyprctl eval "$lua" 2>&1)
  [[ $r == *ok* ]] || { rm -f "$log"; die "Hyprland refused the key listener: $r"; }

  local stty_saved=""
  if [[ -t 0 ]]; then stty_saved=$(stty -g); stty -echo -icanon; fi
  # shellcheck disable=SC2329
  keys_test_stop() {
    hyprctl eval 'chromarchy_keytest = nil' >/dev/null 2>&1
    [[ -n ${tail_pid:-} ]] && kill "$tail_pid" 2>/dev/null
    [[ -n $stty_saved ]] && stty "$stty_saved"
    rm -f "$log"
  }
  trap 'keys_test_stop; say ""; exit 0' INT TERM

  head1 "Key test: press keys to see what they do. Press Esc twice to stop."
  say "Keys still do their job while you test, so skip Power and Lock."
  say ""
  printf '%s%-20s %-22s %s%s\n' "$C_D" "Key" "Types" "Does" "$C_N"
  local tail_pid
  exec {fd}< <(tail -n0 -F "$log" 2>/dev/null)
  tail_pid=$!
  while :; do
    if read -r -t 0.2 -u "$fd" line; then
      code=${line%% *} state=${line##* }
      sym=${SYM[$code]:-}
      bit=0
      case $sym in
        Shift_L | Shift_R) bit=1 ;;
        Control_L | Control_R) bit=4 ;;
        Alt_L | Alt_R | Meta_L | Meta_R) bit=8 ;;
        Super_L | Super_R | Hyper_L | Hyper_R) bit=64 ;;
        ISO_Level3_Shift) bit=128 ;;
      esac
      if [[ $state == 0 ]]; then
        (( bit )) && mods=$(( mods & ~bit ))
        continue
      fi
      [[ $state == 2 ]] && continue
      phys=${KEYS_PHYS[$code]:-${sym:-key code $code}}
      if (( bit )); then
        desc="modifier"
      else
        desc=$(jq -r --arg s "$sym" --argjson c "$code" --argjson m "$mods" '
          [.[] | select(((.key | ascii_downcase) == ($s | ascii_downcase) or .key == "code:\($c)" or .keycode == $c)
                        and (.modmask == $m or .ignore_mods == true) and (.release | not))]
          | first | if . == null then "" else (.description // "") as $d
            | if $d != "" then $d else "\(.dispatcher) \(.arg)" end end' <<<"$binds" 2>/dev/null)
        [[ -z $desc ]] && desc="goes to the window (no shortcut)"
      fi
      local modtxt=""
      (( mods & 64 )) && modtxt+="Super+"
      (( mods & 4 )) && modtxt+="Ctrl+"
      (( mods & 8 )) && modtxt+="Alt+"
      (( mods & 1 )) && modtxt+="Shift+"
      printf '%-20s %-22s %s\n' "$phys" "$modtxt${sym:-?}" "$desc"
      (( bit )) && mods=$(( mods | bit ))
      if [[ $code == 9 ]]; then
        now=$(date +%s%N)
        (( now - last_esc < 1000000000 )) && break
        last_esc=$now
      fi
    fi
    # Swallow what the terminal received, so the test does not type into the shell.
    while read -r -s -t 0.01 -n 64 _ 2>/dev/null; do :; done
  done
  exec {fd}<&-
  keys_test_stop
  trap - INT TERM
  say ""
}

# --- Command --------------------------------------------------------------------------------

keys_usage() {
  cat <<EOF
Usage: chromarchy keys [command]

  (no command)       show the keyboard map, then offer the actions below
  show [--json]      show the map: what each top-row key does, which keys
                     control screen and keyboard brightness, the bottom row
  default            load the default map: Omarchy's keys plus Fullscreen,
                     Overview and Screenshot bindings, with every tweak off
  test               listen to the keyboard and show what each key does
  tweaks             list the optional tweaks
  on <tweak>...      turn tweaks on (built-in keyboard only)
  off <tweak>...     turn tweaks off
  remove             take out everything chromarchy keys added

Tweaks:
EOF
  local t
  for t in "${KEY_TWEAKS[@]}"; do printf '  %-17s %s\n' "$t" "${KT_TITLE[$t]}"; done
}

keys_set() { # keys_set on|off tweak...
  local mode=$1 t; shift
  (( $# )) || die "name at least one tweak (see: chromarchy keys tweaks)"
  for t in "$@"; do keys_is_tweak "$t" || die "unknown tweak '$t' (see: chromarchy keys tweaks)"; done
  local -a now=()
  mapfile -t now < <(keys_enabled)
  if [[ $mode == on ]]; then
    now+=("$@")
  else
    local -a keep=()
    for t in "${now[@]}"; do [[ " $* " == *" $t "* ]] || keep+=("$t"); done
    now=("${keep[@]}")
  fi
  keys_write "${now[@]}"
}

keys_menu() {
  local a t i
  local -a on
  while :; do
    keys_print_map "$(keys_map_json)"
    say ""
    say "[d] load the default map   [t] test keys   [1-${#KEY_TWEAKS[@]}] turn a tweak on/off"
    say "[r] remove Chromarchy's key settings       [q] quit"
    a=$(ask_text ">")
    case $a in
      d) keys_write ;;
      t) ( keys_test ) ;;
      r) keys_remove ;;
      [1-9])
        i=$((a - 1))
        t=${KEY_TWEAKS[$i]:-}
        [[ -n $t ]] || continue
        mapfile -t on < <(keys_enabled)
        if [[ " ${on[*]} " == *" $t "* ]]; then keys_set off "$t"; else keys_set on "$t"; fi
        if [[ $t == rctrl-dictation ]] && keys_on rctrl-dictation && ! have omarchy-dictation; then
          say "   Note: Omarchy dictation is not installed, so Right Ctrl does nothing yet."
        fi ;;
      *) return 0 ;;
    esac
  done
}

cmd_keys() {
  local sub=${1:-}
  [[ $# -gt 0 ]] && shift
  case $sub in
    "")
      if tty_ok; then keys_menu; else keys_print_map "$(keys_map_json)"; fi ;;
    show)
      if [[ ${1:-} == --json ]]; then keys_map_json; else keys_print_map "$(keys_map_json)"; fi ;;
    default) keys_write ;;
    test) keys_test ;;
    tweaks)
      local t
      for t in "${KEY_TWEAKS[@]}"; do
        printf '[%s] %-17s %s\n' "$(keys_on "$t" && echo x || echo ' ')" "$t" "${KT_TITLE[$t]}"
      done ;;
    on | off) keys_set "$sub" "$@" ;;
    remove) keys_remove ;;
    -h | --help | help) keys_usage ;;
    *) keys_usage >&2; return 2 ;;
  esac
}
