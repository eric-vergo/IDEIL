#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Build dist/IDEiL.app (macOS, Apple Silicon): the raylib editor as a double-clickable app.
#
#   bash scripts/bundle-app.sh [--test] [--dmg] [--install] [--no-docs] [--out DIR]
#
# Contents/MacOS/IDEiL      lake build ideil-gui, renamed: the only executable (CFBundleExecutable).
#                           c/ideil_gui_cocoa.m takes the Finder document (Apple Event: a file or
#                           a folder; none: the Welcome tab) before the Lean thread starts
#                           (docs/MAC-APP.md). Raylib is linked statically; an older build linked
#                           to the dylib is relinked to a bundled copy.
# Contents/MacOS/ideil-engine  the supervised engine's worker (`ideil-engine --serve`)
# Contents/Frameworks/      libraylib only when ideil-gui links the dylib (everything else is a
#                           system framework)
# Contents/Resources/       IDEiL.icns (mac/IDEiL.icns) and logo.png (mac/logo.png, the Welcome
#                           page's mark, found by IdeilGui.Raylib.logoPath); both drawn by
#                           scripts/mac-icon.py, regenerated when missing;
#                           codicon.ttf (vendor/codicons, CC BY 4.0; the pixel chrome's icons,
#                           found by IdeilGui.Raylib.codiconPath) and Credits.html (mac/, the About
#                           panel's credits with the Codicons attribution);
#                           katex/ (vendor/katex: KaTeX 0.19.1, MIT, and IDEiL's page.html; the
#                           math renderer's page, found by IdeilGui.Raylib.katexDir);
#                           docs/html-multi (the IDEiL manual, manual/ built by
#                           scripts/docs-build.sh, which skips the build when manual/_out is
#                           fresh; Help ▸ Documentation serves it, found by
#                           Ideil.Project.Docs.locate)
# The Lean toolchain is NOT bundled: the app needs elan with Lean 4.35.0 at ~/.elan, as the
# terminal `ideil` does (the app explains this if elan is missing).
# --test   opens the app on a copy of tests/fixtures/ok.lean twice (document event, argv),
#          each run closing itself after IDEIL_GUI_QUIT_MS and leaving a canvas PNG; round 6 X3: the
#          assembly runs without the GUI lock, the two launches (they activate the app) under it
#          (scripts/gui-lock.sh, re-entrant when the caller holds it)
# --test-only  the --test checks on the existing bundle in --out (no assembly; scripts/accept.sh
#          assembles in its lock-free phase and tests in its locked tail)
# --dmg    also writes dist/IDEiL-<version>-arm64.dmg
# --install copies the app to /Applications (or ~/Applications when that is not writable)
# --no-docs leaves the manual out (Help ▸ Documentation then says it is not built)
# Environment: CODESIGN_IDENTITY (or IDEIL_SIGN_IDENTITY) overrides the ad-hoc signature ("-"), see
# docs/MAC-APP.md; RAYLIB_PREFIX as in the lakefile.
# Exit status: 0 on success, 1 on a failed step, 2 on a bad option or off macOS.
# Shell, not Lean: it orchestrates lake, install_name_tool, codesign, hdiutil, open and cp to
# assemble a bundle, and must work before any IDEiL binary exists.
set -eu
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1: no crash dumps from test children
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
# shellcheck disable=SC1091
source scripts/env.sh
out=dist; test=0; dmg=0; install=0; docs=1; only=0
while [ $# -gt 0 ]; do
  case "$1" in
    --test) test=1 ;; --dmg) dmg=1 ;; --install) install=1 ;; --no-docs) docs=0 ;;
    --test-only) test=1; only=1 ;;
    --out) out="$2"; shift ;;
    *) echo "usage: $0 [--test] [--test-only] [--dmg] [--install] [--no-docs] [--out DIR]" >&2; exit 2 ;;
  esac; shift
done
[ "$(uname -s)" = Darwin ] || { echo "bundle-app: macOS only" >&2; exit 2; }
version="$(sed -n 's/^def version : String := "\(.*\)"/\1/p' Ideil/Core/Version.lean)"
out="$(mkdir -p "$out" && cd "$out" && pwd)"
app="$out/IDEiL.app"; macos="$app/Contents/MacOS"; fw="$app/Contents/Frameworks"
sign="${CODESIGN_IDENTITY:-${IDEIL_SIGN_IDENTITY:--}}"  # F-1 (QA6-102): a stable identity keeps the privacy grants

if [ "$only" = 0 ]; then
echo "== lake build ideil-gui"
lake build ideil-gui
dylib="$(otool -L .lake/build/bin/ideil-gui | awk '/libraylib/ { print $1 }')"
base=""
if [ -n "$dylib" ]; then
  [ -f "$dylib" ] || { echo "bundle-app: raylib dylib '$dylib' not found" >&2; exit 1; }
  base="$(basename "$dylib")"
fi

echo "== assemble $app (IDEiL $version)"
rm -rf "$app"
mkdir -p "$macos" "$fw" "$app/Contents/Resources"
cp .lake/build/bin/ideil-gui "$macos/IDEiL"
if [ -n "$dylib" ]; then
  cp "$dylib" "$fw/$base"; chmod u+w "$fw/$base"
  install_name_tool -id "@rpath/$base" "$fw/$base" 2>/dev/null
  install_name_tool -change "$dylib" "@executable_path/../Frameworks/$base" "$macos/IDEiL" 2>/dev/null
  install_name_tool -delete_rpath "$(dirname "$dylib")" "$macos/IDEiL" 2>/dev/null || true
else
  rmdir "$fw"
fi
sed "s/@VERSION@/$version/g" mac/Info.plist >"$app/Contents/Info.plist"
printf 'APPL????' >"$app/Contents/PkgInfo"
[ -f mac/IDEiL.icns ] || python3 scripts/mac-icon.py mac/IDEiL.icns
cp mac/IDEiL.icns "$app/Contents/Resources/IDEiL.icns"
[ -f mac/logo.png ] || python3 scripts/mac-icon.py --logo mac/logo.png  # round 6 A1b
cp mac/logo.png "$app/Contents/Resources/logo.png"
cp vendor/codicons/codicon.ttf "$app/Contents/Resources/codicon.ttf"  # round 5 V1
cp mac/Credits.html "$app/Contents/Resources/Credits.html"
rm -rf "$app/Contents/Resources/katex"; cp -R vendor/katex "$app/Contents/Resources/katex"  # round 6 M2
if [ "$docs" = 1 ]; then  # round 6 D1: the manual (built only when its inputs changed)
  echo "== docs (scripts/docs-build.sh)"
  bash scripts/docs-build.sh 2>&1 | sed 's/^/   /'
  [ "${PIPESTATUS[0]}" = 0 ] || { echo "bundle-app: the docs gate failed (--no-docs to bundle without the manual)" >&2; exit 1; }
  mkdir -p "$app/Contents/Resources/docs"
  cp -R manual/_out/html-multi "$app/Contents/Resources/docs/html-multi"
fi
bins=("$macos/IDEiL"); [ -n "$dylib" ] && bins+=("$fw/$base")
if otool -L "${bins[@]}" | grep -q /opt/homebrew; then
  echo "bundle-app: a Homebrew path is still referenced:" >&2; otool -L "${bins[@]}" | grep /opt/homebrew >&2; exit 1
fi

# --- E4b: the supervised engine's worker. `Engine.Supervised.findWorker` looks next to the
# running program first (Contents/MacOS); without it the editor falls back to the embedded
# engine with a message.
echo "== lake build ideil-engine (worker)"
lake build ideil-engine
cp .lake/build/bin/ideil-engine "$macos/ideil-engine"
if otool -L "$macos/ideil-engine" | grep -q /opt/homebrew; then
  echo "bundle-app: ideil-engine references Homebrew:" >&2; otool -L "$macos/ideil-engine" | grep /opt/homebrew >&2; exit 1
fi
codesign --force --sign "$sign" "$macos/ideil-engine"
# --- end E4b

echo "== codesign ($sign)"
if [ -n "$dylib" ]; then codesign --force --sign "$sign" "$fw/$base"; fi
codesign --force --sign "$sign" "$macos/IDEiL"
codesign --force --sign "$sign" "$app"
codesign --verify --deep --strict "$app"
echo "   $(du -sh "$app" | cut -f1) $app"
fi  # only
[ -x "$macos/IDEiL" ] || { echo "bundle-app: no $app to test (run without --test-only first)" >&2; exit 1; }
if [ "$test" = 1 ] && [ "$only" = 0 ]; then  # round 6 X3: the checks (launches) under the GUI lock
  nd=(); [ "$docs" = 0 ] && nd=(--no-docs)
  bash scripts/gui-lock.sh run --why "bundle-app --test ($root)" bash "$0" --test-only --out "$out" ${nd[@]+"${nd[@]}"}
  test=0
fi

if [ "$test" = 1 ]; then
  # round 5 V1: the icon font and its attribution ship in the bundle
  for f in codicon.ttf Credits.html IDEiL.icns logo.png; do  # round 6 A1b: the icon and the Welcome mark
    [ -s "$app/Contents/Resources/$f" ] || { echo "   FAIL: Contents/Resources/$f missing"; exit 1; }
  done
  grep -q "Codicons © Microsoft Corporation, CC BY 4.0" "$app/Contents/Resources/Credits.html" || grep -q "Codicons &copy; Microsoft Corporation, CC BY 4.0" "$app/Contents/Resources/Credits.html" \
    || { echo "   FAIL: Credits.html lacks the Codicons attribution"; exit 1; }
  icon="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$app/Contents/Info.plist")"
  [ "$icon" = IDEiL.icns ] || { echo "   FAIL: CFBundleIconFile is '$icon', not IDEiL.icns"; exit 1; }
  echo "   resources: PASS (codicon.ttf, Credits.html with the Codicons attribution, IDEiL.icns = CFBundleIconFile, logo.png)"
  # round 6 M2: KaTeX, its licence and its attribution
  for f in katex/page.html katex/katex.min.js katex/katex.min.css katex/LICENSE katex/fonts/KaTeX_Main-Regular.woff2; do
    [ -s "$app/Contents/Resources/$f" ] || { echo "   FAIL: Contents/Resources/$f missing"; exit 1; }
  done
  grep -q "KaTeX" "$app/Contents/Resources/Credits.html" || { echo "   FAIL: Credits.html lacks KaTeX"; exit 1; }
  echo "   resources: PASS (katex/ with its MIT licence, Credits.html names KaTeX)"
  if [ "$docs" = 1 ]; then  # round 6 D1
    for f in index.html User-Guide/index.html API-Reference/index.html -verso-data/ideil-logo.png; do
      [ -s "$app/Contents/Resources/docs/html-multi/$f" ] || { echo "   FAIL: Contents/Resources/docs/html-multi/$f missing"; exit 1; }
    done
    echo "   resources: PASS (docs/html-multi: the manual, $(du -sh "$app/Contents/Resources/docs" | cut -f1))"
  fi
  echo "== test: open the app on ok.lean (document event, then argv)"
  work="$(mktemp -d /tmp/ideil-app.XXXXXX)"
  cp tests/fixtures/ok.lean "$work/ok.lean"
  fail=0
  for mode in document argv; do
    shot="$work/$mode.png"; rm -f "$shot"
    envs=(--env IDEIL_RECOVERY=off --env IDEIL_CONFIG=off --env IDEIL_SESSION=off --env IDEIL_RECENT=off --env IDEIL_GUI_QUIT_MS="${GUI_SMOKE_QUIT_MS:-8000}" \
          --env IDEIL_GUI_SHOT="$shot" --env IDEIL_GUI_SHOT_MS="${GUI_SMOKE_SHOT_MS:-5000}")
    if [ "$mode" = document ]; then open -W -n "${envs[@]}" -a "$app" "$work/ok.lean"
    else open -W -n "${envs[@]}" "$app" --args "$work/ok.lean"; fi
    if [ -s "$shot" ]; then echo "   $mode: PASS (canvas $shot)"
    else echo "   $mode: FAIL (no canvas PNG; stderr logs in \$TMPDIR/ideil-gui-stderr-*.log)"; fail=1; fi
  done
  [ "$fail" = 0 ] || exit 1
fi

# E4b: the bundled worker answers for the supervised engine (found next to itself, no PATH)
[ "$test" = 1 ] && stamp="$(bash scripts/tree-stamp.sh key bundle-test)"  # round 6 X3: a pass is stamped (mac-smoke reuses it)
if [ "$test" = 1 ]; then
  echo "== test: bundled ideil-engine (supervised worker)"
  [ -x "$macos/ideil-engine" ] || { echo "   FAIL: $macos/ideil-engine missing"; exit 1; }
  if env -u IDEIL_WORKER_EXE "$macos/ideil-engine" --engine supervised --timeout 60000 \
       --goals 3:5 "$work/ok.lean" >"$work/worker.out" 2>&1 && grep -q '⊢' "$work/worker.out"; then
    echo "   worker: PASS (ideil-engine --engine supervised from $macos)"
    [ "$out" = "$root/dist" ] && IDEIL_STAMP_KEY="$stamp" bash scripts/tree-stamp.sh write bundle-test "$app"
  else echo "   worker: FAIL"; sed 's/^/     /' "$work/worker.out"; exit 1; fi
fi

if [ "$dmg" = 1 ]; then
  img="$out/IDEiL-$version-arm64.dmg"; rm -f "$img"
  echo "== hdiutil $img"
  # QA9-113: the app beside an `Applications` link (drag to install); no Finder window layout (it
  # needs Finder scripting or a .DS_Store writer: not used). The staging copy is an APFS clone.
  stage="$(mktemp -d /tmp/ideil-dmg.XXXXXX)"
  cp -c -R "$app" "$stage/IDEiL.app" 2>/dev/null || cp -R "$app" "$stage/IDEiL.app"
  ln -s /Applications "$stage/Applications"
  hdiutil create -quiet -volname IDEiL -srcfolder "$stage" -ov -format UDZO "$img"
  rm -rf "$stage"
  # check the image: exactly IDEiL.app and the Applications link
  mnt="$(mktemp -d /tmp/ideil-dmgmnt.XXXXXX)"
  if hdiutil attach -quiet -nobrowse -readonly -noautoopen -mountpoint "$mnt" "$img"; then
    items="$(ls -A "$mnt" | grep -v '^\.' | paste -sd' ' -)"; link="$(readlink "$mnt/Applications")"
    hdiutil detach -quiet "$mnt" || hdiutil detach -quiet -force "$mnt"
    if [ "$items" = "Applications IDEiL.app" ] && [ "$link" = /Applications ]; then echo "   dmg: IDEiL.app + Applications link"
    else echo "   dmg: FAIL (items: $items; link: $link)"; rmdir "$mnt" 2>/dev/null; exit 1; fi
  else echo "   dmg: FAIL (could not attach $img)"; rmdir "$mnt" 2>/dev/null; exit 1; fi
  rmdir "$mnt" 2>/dev/null
  echo "   $(du -sh "$img" | cut -f1) $img"
fi

if [ "$install" = 1 ]; then
  dest=/Applications; [ -w "$dest" ] || { dest="$HOME/Applications"; mkdir -p "$dest"; }
  rm -rf "$dest/IDEiL.app"; cp -R "$app" "$dest/IDEiL.app"
  echo "== installed $dest/IDEiL.app"
fi
echo "bundle-app: OK $app"
