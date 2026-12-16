# shellcheck shell=bash
# shellcheck disable=SC2034
# chromarchy keys: show, test and tweak the Chromebook keyboard.
#
# Two layers, each doing what it is good at:
#   keyd (/etc/keyd/chromarchy.conf) decides what key you pressed, everywhere:
#     desktop, text consoles and login screens. It gives the top row F-keys
#     (Super + top row) and console switching (Super + Alt + top row = Ctrl +
#     Alt + F1...), and does the modifier swaps. It only grabs the built-in
#     keyboard, so external keyboards are untouched.
#   Hyprland (~/.config/hypr/chromarchy-keys.lua) decides what a key does:
#     full screen, app launcher, screenshot, push-to-talk. It is loaded by one
#     marked line at the end of hyprland.lua, only where the file exists, so a
#     Hyprland config shared with other machines is safe.

KEYS_CFG=${XDG_CONFIG_HOME:-$HOME/.config}
KEYS_LUA=$KEYS_CFG/hypr/chromarchy-keys.lua
KEYS_MAIN=$KEYS_CFG/hypr/hyprland.lua
KEYS_KEYD_DIR=${CHROMARCHY_KEYD_DIR:-/etc/keyd}
KEYS_KEYD_CONF=$KEYS_KEYD_DIR/chromarchy.conf
KEYS_KEYD_DEVICE="keyd-virtual-keyboard"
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
# kb_options that remap the bottom-row modifiers. keyd already decides what
# those keys are, so they are left out on the keyd keyboard (other keyboards keep them).
KEYS_MOD_OPTIONS="ctrl:* altwin:* compose:lctrl* compose:rctrl* compose:ralt compose:lwin* compose:rwin* lv3:ralt_* lv3:lwin_switch* lv3:win_switch* lv3:switch"

keys_is_tweak() { [[ -n ${KT_TITLE[$1]:-} ]]; }

# --- Top row ----------------------------------------------------------------------------
# Vivaldi scan codes (function_row_physmap) -> "label|keysym|keyd key name".
declare -A KEYS_VIVALDI=(
  [EA]="Back|XF86Back|back" [E9]="Forward|XF86Forward|forward" [E7]="Refresh|XF86Reload|refresh"
  [91]="Fullscreen|XF86FullScreen|zoom" [92]="Overview|XF86LaunchA|scale" [93]="Screenshot|Print|sysrq"
  [94]="Brightness down|XF86MonBrightnessDown|brightnessdown" [95]="Brightness up|XF86MonBrightnessUp|brightnessup"
  [96]="Privacy screen|XF86PrivacyScreenToggle|"
  [97]="Keyboard light down|XF86KbdBrightnessDown|kbdillumdown" [98]="Keyboard light up|XF86KbdBrightnessUp|kbdillumup"
  [9E]="Keyboard light on/off|XF86KbdLightOnOff|kbdillumtoggle"
  [90]="Previous track|XF86AudioPrev|previoussong" [99]="Next track|XF86AudioNext|nextsong"
  [9A]="Play/pause|XF86AudioPlay|playpause" [9B]="Microphone mute|XF86AudioMicMute|micmute"
  [A0]="Mute|XF86AudioMute|mute" [AE]="Volume down|XF86AudioLowerVolume|volumedown"
  [B0]="Volume up|XF86AudioRaiseVolume|volumeup"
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

# Names for keys by XKB key code, for the live test. With keyd running these
# are the keys keyd sends, so a remapped key shows under its new name.
declare -A KEYS_PHYS=(
  [9]="Esc" [22]="Backspace" [23]="Tab" [36]="Enter" [65]="Space"
  [133]="Launcher/Super" [134]="Right Super" [37]="Left Ctrl" [64]="Left Alt" [108]="Right Alt" [105]="Right Ctrl"
  [50]="Left Shift" [62]="Right Shift" [166]="Back" [167]="Forward" [181]="Refresh"
  [380]="Fullscreen" [128]="Overview" [107]="Screenshot" [642]="Screenshot"
  [232]="Brightness down" [233]="Brightness up" [236]="Keyboard light on/off"
  [237]="Keyboard light down" [238]="Keyboard light up" [641]="Privacy screen"
  [121]="Mute" [122]="Volume down" [123]="Volume up" [256]="Microphone mute"
  [124]="Power" [150]="Lock" [605]="Quick Insert" [197]="F19 (Right Ctrl push-to-talk)"
  [67]="F1" [68]="F2" [69]="F3" [70]="F4" [71]="F5" [72]="F6" [73]="F7" [74]="F8" [75]="F9" [76]="F10"
  [111]="Up" [116]="Down" [113]="Left" [114]="Right" [119]="Delete"
)

# --- Reading the current state ----------------------------------------------------------

# Hyprland is running for this user. Terminals that were not started from the
# desktop (an app's built-in terminal, ssh) may lack HYPRLAND_INSTANCE_SIGNATURE:
# find the instance from its runtime directory then.
hypr_live() {
  have hyprctl || return 1
  if [[ -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    local d
    # shellcheck disable=SC2012
    d=$(ls -td "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/hypr/*/ 2>/dev/null | head -1)
    [[ -n $d && -S $d/.socket.sock ]] || return 1
    d=${d%/}
    export HYPRLAND_INSTANCE_SIGNATURE=${d##*/}
  fi
  hyprctl version >/dev/null 2>&1
}

keys_installed() { [[ -f $KEYS_LUA ]] && grep -qF -- "$KEYS_LOADER_TAG" "$KEYS_MAIN" 2>/dev/null; }
keys_keyd_configured() { [[ -f $KEYS_KEYD_CONF ]]; }
keys_keyd_running() { have systemctl && systemctl is-active --quiet keyd 2>/dev/null; }

# Enabled tweaks, one per line, from the generated files' header.
keys_enabled() {
  local f
  for f in "$KEYS_LUA" "$KEYS_KEYD_CONF"; do
    [[ -f $f ]] || continue
    sed -n 's/^[-#]* tweaks: *//p' "$f" | head -1 | tr ' ' '\n' | sed '/^$/d'
    return 0
  done
}
keys_on() { keys_enabled | grep -qx -- "$1"; }

# The built-in keyboard's name in /proc/bus/input/devices and its "vendor:product" id.
keys_builtin_name() {
  sed -n 's/^N: Name="\(.*\)"$/\1/p' "$R/proc/bus/input/devices" 2>/dev/null |
    grep -m1 -iE '^(AT Translated Set 2 keyboard|cros-ec-keyboard|cros_ec)' || true
}
keys_builtin_id() {
  local name id=""
  name=$(keys_builtin_name)
  [[ -n $name ]] && id=$(awk -v n="N: Name=\"$name\"" '
    /^I: / { v = ""; p = ""
      for (i = 1; i <= NF; i++) { if ($i ~ /^Vendor=/) v = substr($i, 8); if ($i ~ /^Product=/) p = substr($i, 9) } }
    $0 == n { print v ":" p; exit }' "$R/proc/bus/input/devices")
  echo "${id:-0001:0001}"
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

# The kb_options in "<options>" that remap bottom-row modifiers.
keys_dropped_options() {
  local o g
  local -a all=()
  IFS=, read -ra all <<<"$1"
  for o in "${all[@]}"; do
    for g in $KEYS_MOD_OPTIONS; do
      # shellcheck disable=SC2053
      [[ $o == $g ]] && { printf '%s\n' "$o"; continue 2; }
    done
  done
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
  local binds layout options installed=false kbl keyd=none dropped=""
  local -a on=()
  mapfile -t on < <(keys_enabled)
  keys_installed && installed=true
  if keys_keyd_configured; then
    keyd=configured
    keys_keyd_running && keyd=running
  elif have keyd; then
    keyd=installed
  fi
  # Only the fields the map needs, through a file: the full list can pass the
  # 128 KiB limit on one command-line argument.
  binds=$(mktemp)
  keys_binds_json | jq -c '[.[] | {key, modmask, release, description, dispatcher, arg}]' >"$binds"
  layout=$(keys_input_option kb_layout)
  options=$(keys_input_option kb_options)
  [[ $keyd == configured || $keyd == running ]] && dropped=$(keys_dropped_options "$options")
  kbl=$(compgen -G "$R/sys/class/leds/*kbd_backlight*" | head -1)

  local row="" code entry label sym rest kd action fkey pos=0
  for code in $(keys_physmap); do
    pos=$((pos + 1))
    entry=${KEYS_VIVALDI[$code]:-"Key $code||"}
    label=${entry%%|*} rest=${entry#*|}
    sym=${rest%%|*} kd=${rest#*|}
    action=${KEYS_ACTION[$sym]:-}
    fkey=""
    (( pos <= 12 )) && [[ -n $kd ]] && fkey="F$pos"
    row+=$(jq -nc --argjson pos "$pos" --arg code "$code" --arg label "$label" --arg sym "$sym" \
      --arg action "$action" --arg fkey "$fkey" \
      '{pos: $pos, code: $code, label: $label, keysym: $sym, fkey: $fkey, action: $action}')$'\n'
  done

  jq -n --argjson installed "$installed" --arg keyd "$keyd" \
    --arg tweaks_on "${on[*]:-}" --arg layout "$layout" --arg options "$options" \
    --arg dropped "$dropped" --arg kbl "${kbl##*/}" --slurpfile bindsf "$binds" \
    --argjson live "$(hypr_live && echo true || echo false)" \
    --argjson dictation "$(have omarchy-dictation && echo true || echo false)" \
    --argjson row "$(jq -sc . <<<"$row")" \
    --argjson defs "$(for t in "${KEY_TWEAKS[@]}"; do jq -nc --arg id "$t" --arg title "${KT_TITLE[$t]}" '{id: $id, title: $title}'; done | jq -sc .)" '
    def on($t): ($tweaks_on | split(" ") | index($t)) != null;
    $bindsf[0] as $binds |
    def bound($sym; $mask):
      [$binds[] | select((.key | ascii_downcase) == ($sym | ascii_downcase) and .modmask == $mask
        and (.release | not))] | first;
    ($options | split(",") | map(select(. != ""))) as $opts
    | ($dropped | split("\n") | map(select(. != ""))) as $drop
    | ($opts - $drop) as $active
    | ($keyd == "configured" or $keyd == "running") as $haskeyd
    | ([if on("launcher-ctrl") then empty else "Launcher" end,
        if on("lctrl-super") then "Left Ctrl" else empty end,
        if on("ralt-super") then "Right Alt" else empty end]) as $super
    | ([if on("launcher-ctrl") then "Launcher" else empty end,
        if on("lctrl-super") or ($active | index("compose:lctrl")) then empty else "Left Ctrl" end,
        if on("rctrl-dictation") or ($active | index("compose:rctrl")) then empty else "Right Ctrl" end]) as $ctrl
    | {
      installed: $installed, live: $live, keyd: $keyd,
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
            elif ($layout | test("ralt_super")) and ($haskeyd | not) then "Super (your own XKB symbols)"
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
          elif ($ctrl | length) == 0 then "Ctrl + Brightness down / up, but no key acts as Ctrl"
          else ($ctrl | join(" or ")) + " + Brightness down / up" end)
      },
      fkeys: (if ($haskeyd | not) then "Not set up (needs keyd: chromarchy keys default)"
              elif ($super | length) == 0 then "None: no key acts as Super"
              else ($super | join(" or ")) + " + top row = F1, F2, ..." end),
      consoles: (if ($haskeyd | not) or ($super | length) == 0 then "Alt + Left / Right on a text console only"
                 else ($super | join(" or ")) + " + Alt + top row = Ctrl + Alt + F1, F2, ... (desktop and consoles)" end),
      settings: {layout: $layout, options: $opts, left_out_on_builtin: $drop}
    }'
  local rc=$?
  rm -f "$binds"
  return $rc
}

keys_show() {
  local j
  j=$(keys_map_json) || die "could not build the keyboard map (see the jq error above)"
  keys_print_map "$j"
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
    "\($B)F-keys:\($N)              \(.fkeys)",
    "\($B)Switch console:\($N)      \(.consoles)",
    "",
    "Bottom row:",
    (.modifiers[] | "  \(.key | . + (" " * (20 - length)))\(.acts_as)"),
    "",
    "Tweaks (built-in keyboard only, through keyd):",
    (.tweaks | to_entries[] | "  \(.key + 1). [\(if .value.on then "x" else " " end)] \(.value.id | . + (" " * (16 - length))) \(.value.title)"),
    (if (.settings.left_out_on_builtin | length) > 0 then
      "", "Left out on the built-in keyboard, where keyd sets the modifiers: \(.settings.left_out_on_builtin | join(", "))"
     else empty end),
    (if (.settings.layout | test("\\+")) and (.keyd == "configured" or .keyd == "running") then
      "Your extra XKB symbols in kb_layout (\(.settings.layout)) are left out on the built-in keyboard."
     else empty end),
    (if .keyd == "configured" then "", "keyd is set up but not running: sudo systemctl enable --now keyd" else empty end),
    (if .installed then empty else "",
      "Not set up yet. Load the default map: chromarchy keys default" end),
    (if .live then empty else "\($D)(Hyprland is not running here, so actions are Omarchy'"'"'s defaults.)\($N)" end)
  ' <<<"$j"
}

# --- keyd ------------------------------------------------------------------------------------

# Run as root, except in tests where the keyd directory is a temp dir.
keys_root() { if [[ -n ${CHROMARCHY_KEYD_DIR:-} ]]; then "$@"; else as_root "$@"; fi; }

keys_keyd_conf() { # keys_keyd_conf tweak...
  local launcher="layer(fkeys)" code entry kd pos=0 fk="" ca=""
  [[ " $* " == *" launcher-ctrl "* ]] && launcher="layer(control)"
  for code in $(keys_physmap); do
    pos=$((pos + 1))
    (( pos <= 12 )) || break
    entry=${KEYS_VIVALDI[$code]:-"||"}
    kd=${entry##*|}
    [[ -n $kd ]] || continue
    fk+="$kd = f$pos"$'\n'
    ca+="$kd = C-A-f$pos"$'\n'
  done
  cat <<EOF
# Generated by \`chromarchy keys\`. Edits here are overwritten: run \`chromarchy keys\` instead.
# Undo: chromarchy keys remove. If the keyboard ever stops working, press
# Backspace + Escape + Enter together: keyd stops and the keyboard is back to normal.
# tweaks: $*

[ids]
# The built-in keyboard only; external keyboards are left alone.
k:$(keys_builtin_id)

[main]
leftmeta = $launcher
EOF
  [[ " $* " == *" lctrl-super "* ]] && echo "leftcontrol = layer(fkeys)"
  [[ " $* " == *" ralt-super "* ]] && echo "rightalt = layer(fkeys)"
  [[ " $* " == *" rctrl-dictation "* ]] && echo "rightcontrol = f19"
  cat <<EOF

# Super, plus F-keys on the top row.
[fkeys:M]
${fk}
# Super + Alt + top row: Ctrl + Alt + F-key, to switch to a text console and back.
[fkeys+alt]
${ca}
EOF
}

# Install keyd if needed (asks first). Fails when the owner says no.
keys_keyd_ensure() {
  have keyd && return 0
  say "   F-keys, console switching and the key swaps need keyd, a small service that"
  say "   remaps the built-in keyboard everywhere (desktop and text consoles)."
  if ask_yn "Install keyd now (sudo pacman -S keyd)?" n; then
    as_root pacman -S --needed --noconfirm keyd || return 1
    return 0
  fi
  return 1
}

# Write /etc/keyd/chromarchy.conf and (re)start keyd.
keys_keyd_write() { # keys_keyd_write tweak...
  local tmp out
  tmp=$(mktemp --suffix=.conf)
  keys_keyd_conf "$@" >"$tmp"
  # keyd check validates without touching the running keyboard (keyd 2.5+).
  if out=$(keyd check "$tmp" 2>&1); then :; elif [[ $out == *"nvalid command"* || $out == *sage* ]]; then :; else
    err "keyd rejected the generated config:"; printf '%s\n' "$out" >&2; rm -f "$tmp"; return 1
  fi
  if [[ -f $KEYS_KEYD_CONF ]] && ! cmp -s "$tmp" "$KEYS_KEYD_CONF"; then
    keys_root cp -p "$KEYS_KEYD_CONF" "$KEYS_KEYD_CONF.chromarchy-bak.$(date +%Y%m%d%H%M%S)"
  fi
  keys_root install -Dm644 "$tmp" "$KEYS_KEYD_CONF"
  rm -f "$tmp"
  say "   wrote $KEYS_KEYD_CONF"
  if keys_keyd_running; then
    keys_root keyd reload >/dev/null 2>&1 || say "   keyd reload failed: sudo keyd reload"
  else
    keys_root systemctl enable --now keyd >/dev/null 2>&1 ||
      say "   keyd is not running yet: sudo systemctl enable --now keyd"
  fi
  return 0
}

keys_keyd_remove() {
  [[ -f $KEYS_KEYD_CONF ]] || return 0
  keys_root rm -f "$KEYS_KEYD_CONF"
  if keys_keyd_running; then keys_root keyd reload >/dev/null 2>&1 || true; fi
  say "   removed $KEYS_KEYD_CONF (keyd stays installed: sudo pacman -R keyd removes it)"
}

# --- Hyprland -------------------------------------------------------------------------------

lua_str() { local s=${1//\\/\\\\}; s=${s//\"/\\\"}; printf '"%s"' "$s"; }

# glob (altwin:*) -> anchored Lua pattern (^altwin:.*$)
lua_pattern() { local p=${1//./%.}; p=${p//-/%-}; p=${p//\*/.*}; printf '"^%s$"' "$p"; }

keys_generate_lua() { # keys_generate_lua with-keyd(0|1) tweak...
  local keyd=$1 g drops=""; shift
  cat <<LUA
-- Generated by \`chromarchy keys\`. Edits here are overwritten: run \`chromarchy keys\` instead.
-- Loaded by the "$KEYS_LOADER_TAG" line at the end of hyprland.lua, after your own files.
-- tweaks: $*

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
  if (( keyd )); then
    for g in $KEYS_MOD_OPTIONS; do drops+="$(lua_pattern "$g"), "; done
    cat <<LUA

-- keyd sets the modifiers on the built-in keyboard, which Hyprland sees as
-- $(lua_str "$KEYS_KEYD_DEVICE"). Your layout and options still apply there, except
-- options that remap modifiers and extra symbols on the layout.
local function setting(name, fallback)
  local ok, value = pcall(hl.get_config, name)
  if ok and type(value) == "string" then return value end
  return fallback
end

local layouts = {}
-- (Lua 5.5 loop variables are constants, so work on a copy.)
for entry in (setting("input.kb_layout", "us") .. ","):gmatch("([^,]*),") do
  local layout = entry ~= "" and entry or "us"
  layouts[#layouts + 1] = (layout:gsub("%+.*\$", ""))
end

local modifier_options = { ${drops%, } }
local options = {}
for option in setting("input.kb_options", ""):gmatch("[^,]+") do
  local keep = true
  for _, pattern in ipairs(modifier_options) do
    if option:match(pattern) then keep = false end
  end
  if keep then options[#options + 1] = option end
end

hl.device({
  name = $(lua_str "$KEYS_KEYD_DEVICE"),
  kb_layout = table.concat(layouts, ","),
  kb_variant = setting("input.kb_variant", ""),
  kb_options = table.concat(options, ","),
})
LUA
  fi
  if [[ " $* " == *" rctrl-dictation "* ]]; then
    cat <<'LUA'

-- Right Ctrl (keyd sends F19, XKB key code 197; F20 would type MicMute): hold to dictate with Omarchy's
-- dictation backend. Followed through the key event rather than a press/release
-- binding, because Hyprland skips a release binding when another key or a mouse
-- button is released during the hold, which would leave the recording running.
if o.dictation_installed and o.dictation_installed() then
  local held = false
  hl.on("input.keyboard.key", function(code, _, state)
    if code ~= 197 then return end
    if state == 1 and not held then
      held = true
      hl.exec_cmd("omarchy-dictation start")
    elseif state == 0 and held then
      held = false
      hl.exec_cmd("omarchy-dictation stop")
    end
  end)
  -- A reload mid-hold would lose the release: stop first.
  hl.on("config.unload", function()
    if held then hl.exec_cmd("omarchy-dictation stop") end
  end)
  -- Keep the key away from apps, and list it in Omarchy's keybindings menu.
  o.bind("code:197", "Push-to-talk dictation (hold Right Ctrl)", function() end)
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
  hypr_live || { say "   Hyprland is not running; the bindings apply at next login."; return 0; }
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
  local t tmp keyd=1
  for t in "$@"; do keys_is_tweak "$t" || die "unknown tweak '$t' (see: chromarchy keys tweaks)"; done
  local -a ordered=()
  for t in "${KEY_TWEAKS[@]}"; do [[ " $* " == *" $t "* ]] && ordered+=("$t"); done

  say "-- Keyboard: top-row bindings, F-keys${ordered[*]:+, tweaks: ${ordered[*]}}"
  if ! keys_keyd_ensure; then
    (( ${#ordered[@]} )) && die "the tweaks need keyd; nothing changed"
    say "   Without keyd: top-row bindings only (no F-keys or console switching)."
    keyd=0
  fi
  if (( keyd )); then keys_keyd_write "${ordered[@]}" || return 1; fi

  KEYS_PREV=""
  if [[ -f $KEYS_LUA ]]; then
    KEYS_PREV=$(mktemp)
    cp -p "$KEYS_LUA" "$KEYS_PREV"
  fi
  tmp=$(mktemp "$KEYS_LUA.XXXXXX")
  keys_generate_lua "$keyd" "${ordered[@]}" >"$tmp"
  mv "$tmp" "$KEYS_LUA"
  if ! grep -qF -- "$KEYS_LOADER_TAG" "$KEYS_MAIN"; then
    backup_file "$KEYS_MAIN"
    printf '\n%s\n' "$KEYS_LOADER" >>"$KEYS_MAIN"
    say "   added one line to the end of $KEYS_MAIN to load $KEYS_LUA"
  fi
  keys_remove_old_block
  local rc=0
  keys_reload keys_rollback || rc=1
  [[ -n $KEYS_PREV ]] && rm -f "$KEYS_PREV"
  (( keyd )) && say "   If the keyboard ever stops responding: Backspace + Escape + Enter stops keyd."
  return $rc
}

# Take out everything chromarchy keys added.
keys_remove() {
  local tmp
  keys_keyd_remove
  rm -f "$KEYS_LUA"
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
  say "-- Removed Chromarchy's keyboard settings; Omarchy's defaults apply."
  keys_reload true
}

# --- Live test ------------------------------------------------------------------------------

# XKB key code -> keysym for the built-in keyboard, as "code<TAB>keysym" lines.
keys_keysym_table() {
  have xkbcli || return 0
  local layout options variant dropped
  layout=$(keys_input_option kb_layout); layout=${layout:-us}
  options=$(keys_input_option kb_options)
  variant=$(keys_input_option kb_variant)
  if keys_keyd_configured; then
    layout=${layout%%+*}
    dropped=$(keys_dropped_options "$options")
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
  # A Hyprland reload starts a fresh Lua state without the listener: put it back.
  keys_test_rehook() {
    [[ $(hyprctl repl 'tostring(chromarchy_keytest)' 2>/dev/null) == *chromarchy-keytest* ]] ||
      hyprctl eval "$lua" >/dev/null 2>&1
  }

  local stty_saved="" tail_pid=""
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
  say "It sees keys typed in every window until you stop it, and keys still do their job,"
  say "so skip Power and Lock."
  if keys_keyd_configured && keys_keyd_running; then
    say "keyd remaps this keyboard, so keys show as what keyd sends (Launcher as Ctrl shows as Left Ctrl)."
  fi
  say ""
  printf '%s%-20s %-22s %s%s\n' "$C_D" "Key" "Types" "Does" "$C_N"
  exec {fd}< <(tail -n0 -F "$log" 2>/dev/null)
  tail_pid=$!
  local idle=0
  declare -A LAST=()
  while :; do
    if read -r -t 0.2 -u "$fd" line; then
      idle=0
      code=${line%% *} state=${line##* }
      # Report each press once, however many events it comes with.
      if [[ $state == 1 && ${LAST[$code]:-0} == 1 ]]; then continue; fi
      LAST[$code]=$state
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
    if (( ++idle % 10 == 0 )); then keys_test_rehook; fi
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
                     Overview and Screenshot bindings, F-keys (Super + top
                     row) and console switching, with every tweak off
  test               listen to the keyboard and show what each key does
  tweaks             list the optional tweaks
  on <tweak>...      turn tweaks on (built-in keyboard only)
  off <tweak>...     turn tweaks off
  remove             take out everything chromarchy keys added

Key swaps, F-keys and console switching use keyd (installed after you agree);
what keys do is set in Hyprland. Tweaks:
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
    keys_show || return 1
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
        if [[ " ${on[*]} " == *" $t "* ]]; then keys_set off "$t"; else keys_set on "$t"; fi ;;
      *) return 0 ;;
    esac
  done
}

cmd_keys() {
  local sub=${1:-}
  [[ $# -gt 0 ]] && shift
  case $sub in
    "")
      if tty_ok; then keys_menu; else keys_show; fi ;;
    show)
      if [[ ${1:-} == --json ]]; then keys_map_json; else keys_show; fi ;;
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
