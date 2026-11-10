#!/usr/bin/env bash
# QA-0: drive the real IDEIL app with real input (docs/QA-GUI.md). bash + osascript (AppleScript
# for System Events, JXA scripts/mac-drive.js for Quartz windows and mouse events); no C.
# Needs the terminal to have Accessibility (System Events, CGEventPost) and Screen Recording
# (screencapture of another app's window).
#
#   activate                  bring IDEIL to the front
#   window                    "id x y w h" of the IDEIL window (screen points, title bar included)
#   webwindow                 the same for the web window (round 4 B3: titled Web View, Blueprint
#                             or Documentation; else the smallest other IDEIL window)
#   webshot <png>             screencapture of the web window only
#   cell <col> <row>          "x y": screen point of a cell centre (from the app's geometry file;
#                             round 5 V3: through the tile showing that cell, from the targets file)
#   target <name>             "x y": screen point of a named chrome target's centre (round 5 V3,
#                             Ideil/UI/PxTargets.lean: status:gotoLine, tab:ok.lean, ...)
#   clicktarget <name> [n]    click a named target (target + click)
#   targets                   the named targets of the current frame, one per line
#   click <x> <y> [n]         left click (n = 2/3: double/triple) at a screen point
#   tap <x> <y> [ms]          left press of `ms` milliseconds (default 8; 1 ms = a trackpad tap), no
#                             pointer motion before it (round 5 F-3, QA8-302)
#   rightclick <x> <y>        right click
#   clickcell <col> <row> [n] click a cell centre (cell + click)
#   drag <x1> <y1> <x2> <y2>  left drag
#   move <x> <y>              pointer motion (hover)
#   wheel <x> <y> <n> [shift] n wheel notches at a screen point (positive: down; WP4-W5)
#   key <key> [cmd] [shift] [alt] [ctrl]
#                             a named key (Enter Esc Tab Space BS Del Up Down Left Right Home End
#                             PgUp PgDn F1..F12 Grave) by key code, harness names with C-/S-/A-
#                             prefixes (C-s, S-F10, A-Grave), else a keystroke (text is typed)
#   type <text>               keystroke the text
#   menu <Menu> <Item>        click a menu-bar item of the IDEIL process
#   menus                     the IDEIL process's menu bar item names, one per line
#   shot <png>                screencapture of the IDEIL window only (-l <window id>)
#   fullshot <png>            screencapture of the whole screen
#   pid                       the IDEIL process id
# IDEIL_PID=<pid> picks the process when several run (default: the newest).
set -u
here="$(cd "$(dirname "$0")" && pwd)"
bundle_id="io.github.eric-vergo.ideil"

die() { echo "mac-drive: $*" >&2; exit 1; }
jxa() { osascript -l JavaScript "$here/mac-drive.js" "$@"; }

ideil_pid() {
  if [ -n "${IDEIL_PID:-}" ]; then echo "$IDEIL_PID"; return; fi
  # `ps` (pgrep is unreliable in sandboxed shells); the bundle runs Contents/MacOS/IDEIL (the GUI; WP3-U3b)
  # newest = smallest elapsed time (not the highest pid: pids wrap around 99999)
  ps -axo pid=,etime=,comm= | awk '$3 ~ /(\/ideil-gui|IDEIL\.app\/Contents\/MacOS\/IDEIL)$/ {
      t = $2; d = 0; if (t ~ /-/) { split(t, a, "-"); d = a[1]; t = a[2] }
      n = split(t, f, ":"); s = 0; for (i = 1; i <= n; i++) s = s * 60 + f[i]; s += d * 86400
      print s, $1 }' | sort -n | head -1 | awk '{ print $2 }'
}
need_pid() { pid="$(ideil_pid)"; [ -n "$pid" ] || die "no IDEIL process (start the app first)"; }

window() {
  need_pid
  local w; w="$(jxa window "$pid")"
  [ "$w" != none ] && [ -n "$w" ] || die "no on-screen window for pid $pid"
  echo "$w"
}

geometry_file() {
  local d
  for d in "${TMPDIR:-}" "$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)" /tmp/; do
    [ -n "$d" ] || continue
    d="${d%/}"
    [ -f "$d/ideil-gui-geometry-$pid.txt" ] && { echo "$d/ideil-gui-geometry-$pid.txt"; return; }
  done
  die "no geometry file ideil-gui-geometry-$pid.txt (is the app new enough? QA-0)"
}

# Round 5 V3: the targets file (`name x y w h` in window points, `#tile col row cols rows x y`,
# `#cell cw ch cols rows` with the cell in hundredths of a point) next to the geometry file.
targets_file() {
  local g; g="$(geometry_file)"; local t="${g/ideil-gui-geometry-/ideil-gui-targets-}"
  [ -f "$t" ] || die "no targets file $(basename "$t") (pixel chrome off?)"
  echo "$t"
}
# the content's top-left on screen: window bounds + the render height (geometry fields 5, 7)
content_origin() {
  local w g; w="$(window)"; g="$(cat "$(geometry_file)")"
  awk -v w="$w" -v g="$g" 'BEGIN { split(w, W, " "); split(g, G, " "); k = G[5] / 100
    printf "%d %d\n", W[2], W[3] + W[5] - G[7] / k }'
}
target() {
  need_pid
  local o t; o="$(content_origin)"; t="$(targets_file)"
  awk -v o="$o" -v n="$1" 'BEGIN { split(o, O, " ") } $1 == n { x = O[1] + $2 + $4 / 2; y = O[2] + $3 + $5 / 2; f = 1 }
    END { if (!f) exit 1; printf "%d %d\n", x, y }' "$t" || die "no target $1"
}
# cell centre through its tile (the last tile holding it), else the old uniform rule
cell_tiles() {
  local o t; o="$(content_origin)"; t="$(targets_file 2>/dev/null)" || return 1
  awk -v o="$o" -v c="$1" -v r="$2" 'BEGIN { split(o, O, " ") }
    $1 == "#cell" { cw = $2 / 100; ch = $3 / 100 }
    $1 == "#tile" && c >= $2 && c < $2 + $4 && r >= $3 && r < $3 + $5 { x = $6 + (c - $2 + 0.5) * cw; y = $7 + (r - $3 + 0.5) * ch; f = 1 }
    END { if (!f) exit 1; printf "%d %d\n", O[1] + x, O[2] + y }' "$t"
}

# cell centre: window bounds (points, title bar included) + geometry (pixels, dpi%); the content
# area is the bottom renderH/scale points of the window. Round 5 V1: geometry field 8 is the pixel
# status band's height in points (0/absent: none); the last row (the status row) is its centre.
cell() {
  need_pid
  cell_tiles "$1" "$2" && return 0
  local w g; w="$(window)"; g="$(cat "$(geometry_file)")"
  awk -v w="$w" -v g="$g" -v c="$1" -v r="$2" 'BEGIN {
    split(w, W, " "); split(g, G, " "); k = G[5] / 100
    top = W[3] + W[5] - G[7] / k
    y = top + (r + 0.5) * G[2] / k
    if (G[8] > 0 && r + 1 >= G[4]) y = top + G[7] / k - G[8] / 2
    printf "%d %d\n", W[2] + (c + 0.5) * G[1] / k, y }'
}

keycode() {
  case "$1" in
    Enter|Return|CR) echo 36 ;; Tab) echo 48 ;; Space) echo 49 ;; BS|Backspace) echo 51 ;;
    Esc|Escape) echo 53 ;; Del|Delete) echo 117 ;; Left) echo 123 ;; Right) echo 124 ;;
    Down) echo 125 ;; Up) echo 126 ;; Home) echo 115 ;; End) echo 119 ;; PgUp) echo 116 ;;
    PgDn) echo 121 ;; Grave) echo 50 ;; F1) echo 122 ;; F2) echo 120 ;; F3) echo 99 ;;
    F4) echo 118 ;; F5) echo 96 ;; F6) echo 97 ;; F7) echo 98 ;; F8) echo 100 ;; F9) echo 101 ;;
    F10) echo 109 ;; F11) echo 103 ;; F12) echo 111 ;; Slash) echo 44 ;; Minus) echo 27 ;;
    Equal|Plus) echo 24 ;; Backslash) echo 42 ;; *) lettercode "$1" ;;
  esac
}

# US-layout key code of one character (chords need a key code: see key())
lettercode() {
  [ ${#1} -eq 1 ] || return 1
  local c; c="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
  case "$c" in
    a) echo 0 ;; s) echo 1 ;; d) echo 2 ;; f) echo 3 ;; h) echo 4 ;; g) echo 5 ;; z) echo 6 ;;
    x) echo 7 ;; c) echo 8 ;; v) echo 9 ;; b) echo 11 ;; q) echo 12 ;; w) echo 13 ;; e) echo 14 ;;
    r) echo 15 ;; y) echo 16 ;; t) echo 17 ;; 1) echo 18 ;; 2) echo 19 ;; 3) echo 20 ;; 4) echo 21 ;;
    6) echo 22 ;; 5) echo 23 ;; =) echo 24 ;; 9) echo 25 ;; 7) echo 26 ;; -) echo 27 ;; 8) echo 28 ;;
    0) echo 29 ;; ']') echo 30 ;; o) echo 31 ;; u) echo 32 ;; '[') echo 33 ;; i) echo 34 ;;
    p) echo 35 ;; l) echo 37 ;; j) echo 38 ;; k) echo 40 ;; ';') echo 41 ;; ',') echo 43 ;;
    /) echo 44 ;; n) echo 45 ;; m) echo 46 ;; .) echo 47 ;; '`') echo 50 ;; ' ') echo 49 ;;
    *) return 1 ;;
  esac
}

# Named keys and chords go through Quartz (mac-drive.js key), which holds the modifiers for
# 60 ms: raylib reads Ctrl/Shift/Alt as key state at frame time, and System Events'
# `keystroke "b" using {control down}` is over before the next frame, so the app sees a bare B.
# Plain text goes through System Events keystroke.
key() {
  local k="${1#<}"; k="${k%>}"; shift
  local mods=()
  while [ ${#k} -gt 2 ] && [ "${k:1:1}" = - ]; do
    case "${k:0:1}" in
      C) mods+=(ctrl) ;; S) mods+=(shift) ;; A|M) mods+=(alt) ;; D) mods+=(cmd) ;; *) break ;;
    esac
    k="${k:2}"
  done
  for m in "$@"; do
    case "$m" in
      cmd) mods+=(cmd) ;; shift) mods+=(shift) ;; alt|option) mods+=(alt) ;;
      ctrl|control) mods+=(ctrl) ;; *) die "unknown modifier $m" ;;
    esac
  done
  local code
  if code="$(keycode "$k")" && { [ ${#mods[@]} -gt 0 ] || [ ${#k} -gt 1 ]; }; then
    jxa key "$code" ${mods[@]+"${mods[@]}"}
  elif [ ${#mods[@]} -gt 0 ]; then
    die "no key code for '$k' with modifiers"
  else
    local esc="${k//\\/\\\\}"; esc="${esc//\"/\\\"}"
    osascript -e "tell application \"System Events\" to keystroke \"$esc\""
  fi
}

cmd="${1:-}"; [ -n "$cmd" ] || { sed -n '2,30p' "$0"; exit 2; }
shift
case "$cmd" in
  pid) need_pid; echo "$pid" ;;
  activate)
    need_pid
    if osascript -e "tell application id \"$bundle_id\" to activate" >/dev/null 2>&1 &&
       [ "$(osascript -e 'tell application "System Events" to get unix id of first process whose frontmost is true')" = "$pid" ]; then
      :
    else
      osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $pid) to true" \
        >/dev/null || die "cannot activate pid $pid"
    fi
    sleep 0.3 ;;
  window) window ;;
  webwindow)  # round 4 B3
    need_pid; w="$(jxa webwindow "$pid")"
    [ "$w" != none ] && [ -n "$w" ] || die "no web window for pid $pid"; echo "$w" ;;
  webshot)
    [ $# -eq 1 ] || die "usage: webshot <png>"; need_pid
    read -r id _ < <(jxa webwindow "$pid"); [ "$id" != none ] || die "no web window for pid $pid"
    screencapture -x -o -l "$id" "$1" || die "screencapture failed"; echo "$1" ;;
  cell) [ $# -eq 2 ] || die "usage: cell <col> <row>"; cell "$1" "$2" ;;
  target) [ $# -eq 1 ] || die "usage: target <name>"; target "$1" ;;  # round 5 V3
  clicktarget)
    [ $# -ge 1 ] || die "usage: clicktarget <name> [n]"
    read -r x y < <(target "$1"); jxa click "$x" "$y" left "${2:-1}" >/dev/null; echo "$x $y" ;;
  targets) need_pid; grep -v '^#' "$(targets_file)" ;;
  click) [ $# -ge 2 ] || die "usage: click <x> <y> [n]"; jxa click "$1" "$2" left "${3:-1}" >/dev/null ;;
  tap) [ $# -ge 2 ] || die "usage: tap <x> <y> [ms]"; jxa tap "$1" "$2" "${3:-8}" >/dev/null ;;  # F-3 (QA8-302)
  rightclick) [ $# -eq 2 ] || die "usage: rightclick <x> <y>"; jxa click "$1" "$2" right 1 >/dev/null ;;
  clickcell)
    [ $# -ge 2 ] || die "usage: clickcell <col> <row> [n]"
    read -r x y < <(cell "$1" "$2"); jxa click "$x" "$y" left "${3:-1}" >/dev/null; echo "$x $y" ;;
  drag) [ $# -eq 4 ] || die "usage: drag <x1> <y1> <x2> <y2>"; jxa drag "$@" >/dev/null ;;
  move) [ $# -eq 2 ] || die "usage: move <x> <y>"; jxa move "$1" "$2" >/dev/null ;;
  wheel) [ $# -ge 3 ] || die "usage: wheel <x> <y> <notches> [shift]"; jxa wheel "$@" >/dev/null ;;  # WP4-W5
  key) [ $# -ge 1 ] || die "usage: key <key> [cmd] [shift] [alt] [ctrl]"; key "$@" >/dev/null ;;
  type)
    t="$*"; t="${t//\\/\\\\}"; t="${t//\"/\\\"}"
    osascript -e "tell application \"System Events\" to keystroke \"$t\"" >/dev/null ;;
  menu)
    [ $# -eq 2 ] || die "usage: menu <Menu> <Item>"; need_pid
    osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid) to click menu item \"$2\" of menu \"$1\" of menu bar item \"$1\" of menu bar 1" >/dev/null ;;
  menus)
    need_pid
    # before U3 the bundled app (launcher exec'ing ideil-gui) had no menu bar at all
    nbars="$(osascript -e "tell application \"System Events\" to get count of menu bars of (first process whose unix id is $pid)")"
    if [ "${nbars:-0}" = 0 ]; then echo "mac-drive: pid $pid has no menu bar" >&2; exit 0; fi
    osascript -e "tell application \"System Events\" to get name of every menu bar item of menu bar 1 of (first process whose unix id is $pid)" \
      | tr ',' '\n' | sed 's/^ *//' ;;
  shot)
    [ $# -eq 1 ] || die "usage: shot <png>"
    read -r id _ < <(window)
    screencapture -x -o -l "$id" "$1" || die "screencapture failed (Screen Recording permission?)"
    [ -s "$1" ] || die "no PNG written (Screen Recording permission?)"
    echo "$1" ;;
  fullshot)
    [ $# -eq 1 ] || die "usage: fullshot <png>"
    screencapture -x "$1" || die "screencapture failed"; echo "$1" ;;
  *) die "unknown command $cmd (run without arguments for help)" ;;
esac
