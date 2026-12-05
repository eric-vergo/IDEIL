#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build and check IDEiL's disk image: the designed window (the Blueprint drafting sheet, two large
# icons) around an app bundle, without Finder.
#
#   bash scripts/dmg-build.sh build APP IMG [--version V] [--arch A] [--background TIFF]
#   bash scripts/dmg-build.sh check IMG [--tiff FILE]
#
# build: draws the background for this version and architecture (ideil-art dmg, drawn by PILean;
#   the 1x and 2x PNGs joined into one Retina TIFF by `tiffutil -cathidpicheck`), stages APP as IDEiL.app beside an
#   `Applications` link, the picture as .background/background.tiff and APP's own icon
#   (Contents/Resources/IDEiL.icns) as .VolumeIcon.icns, creates a blank read-write HFS+ image of
#   volume IDEiL of the stage's size (`hdiutil create -size`, which attaches nothing; `-srcfolder`
#   would attach the new volume under /Volumes while it copies), attaches it under a scratch folder in
#   /tmp, copies the stage in (ditto), hides the two dotted items (chflags), sets the volume's
#   custom-icon bit in the root folder's com.apple.FinderInfo (xattr), writes the window layout
#   (scripts/dmg-layout.py), flushes the volume (sync), detaches it without force and waits until the
#   image is no longer attached (`detach_rw`: a forced detach of a busy volume may drop what was
#   written last, the layout), converts to the compressed read-only image that ships (UDZO, zlib
#   level 9) at IMG, runs
#   `check` on IMG, and writes IMG.sha256 (`shasum -a 256` form, checked with `shasum -a 256 -c` in
#   IMG's folder). APP is used as it is: build it, stamp it and sign it first. --background TIFF
#   takes that picture (the release draws it in its sandboxed phase and joins it with tiffutil) and
#   runs no ideil-art: the release runs no repository program in its assembly.
# check: on IMG as shipped: UDZO with an HFS+ volume named IDEiL; attached read-only (its checksums
#   verified) it holds exactly IDEiL.app, the Applications link to /Applications, .background,
#   .VolumeIcon.icns and .DS_Store; IDEiL.app's signature verifies (codesign --deep --strict); the
#   picture is a hidden two-image TIFF (640 x 400 and 1280 x 800; with --tiff, those bytes); the
#   volume icon is hidden, equal to IDEiL.app's own icon, with the
#   custom-icon bit set; the layout reads back with the design's arguments (dmg-layout-read.py exit
#   0, the alias's CNIDs against the mounted files). Every problem found is printed as `FAIL: ...`.
#
# The design's geometry (LAYOUT) is the contract shared with IdeilArt.Dmg: window 640 x 400 points,
# icons 128, labels 14, IDEiL.app centred at (170,168), Applications at (470,168); the volume name,
# the item names and the picture's path are recorded in the layout's alias and must not change alone.
# Finder is never scripted and the image is never opened: no osascript, no `open`; every attach uses
# -nobrowse -noautoopen and a mount point under the scratch folder (/tmp, or IDEIL_DMG_SCRATCH, which
# must lie under /tmp), so nothing is mounted under /Volumes; a trap detaches whatever is attached and
# removes the scratch on every exit, a failed step included. Not byte-reproducible: the image's HFS+
# dates (the volume header's and every file's creation and change times are the build's clock) and
# what follows from them in the catalogue and the compressed chunks; the layout file and the picture
# are the same for the same sources and folder ids (dmg_layout_test.py, ideil-art check).
# Exit status: 0 success, 1 a failed step or check, 2 bad usage or off macOS.
# Shell, not Lean: it orchestrates hdiutil, tiffutil, chflags, xattr and the two Python tools, and
# runs in the bundle step before any IDEiL binary is involved.
set -eu
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LAYOUT=(--window 640x400 --icon-size 128 --text-size 14 --item IDEiL.app=170,168
  --item Applications=470,168 --background .background/background.tiff)
ITEMS=".DS_Store .VolumeIcon.icns .background Applications IDEiL.app"
mounted=""; work=""

cleanup() {  # the EXIT trap: detach what is attached, then remove the scratch (never while mounted)
  if [ -n "$mounted" ]; then
    if hdiutil detach -quiet "$mounted" 2>/dev/null || hdiutil detach -quiet -force "$mounted"; then mounted=""
    else echo "dmg-build: could not detach $mounted; left in place" >&2; fi
  fi
  if [ -n "$work" ] && [ -z "$mounted" ]; then rm -rf "$work"; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
die() { echo "dmg-build: $*" >&2; exit 1; }  # a failed step: message, status 1 (the trap cleans up)
# usage: the usage line on stderr, status 2
usage() { echo "usage: $0 build APP IMG [--version V] [--arch A] [--background TIFF] | check IMG [--tiff FILE]" >&2; exit 2; }

scratch() {  # scratch: a new folder for this run under /tmp (or IDEIL_DMG_SCRATCH), into $work
  local parent="${IDEIL_DMG_SCRATCH:-/tmp}"
  case "$(cd "$parent" && pwd -P)/" in /tmp/*|/private/tmp/*) ;; *) die "IDEIL_DMG_SCRATCH must lie under /tmp" ;; esac
  work="$(mktemp -d "$parent/ideil-dmg.XXXXXX")"
}

attach() {  # attach IMG MNT [hdiutil options...]: attach IMG at MNT, never browsed or opened
  local img="$1" mnt="$2"; shift 2
  mkdir -p "$mnt"
  hdiutil attach -quiet -nobrowse -noautoopen "$@" -mountpoint "$mnt" "$img" || die "could not attach $img"
  mounted="$mnt"
}

detach() {  # detach: detach the attached image ($mounted)
  hdiutil detach -quiet "$mounted" || hdiutil detach -quiet -force "$mounted" || die "could not detach $mounted"
  mounted=""
}

attached() {  # attached IMG: status 0 while `hdiutil info` lists IMG (its real path) as attached
  local real; real="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"
  hdiutil info | grep -qxF "image-path      : $real"
}

detach_rw() {  # detach_rw IMG: flush and detach the read-write volume of IMG ($mounted) without force
  # (a forced detach of a volume something still holds may drop the writes not yet on the image),
  # retrying while it is busy, then wait until IMG is no longer attached; fail rather than force
  local img="$1" i
  sync
  for i in $(seq 1 60); do
    hdiutil detach -quiet "$mounted" 2>/dev/null && break
    [ "$i" = 60 ] && die "could not detach $mounted (busy); the image is not converted"
    sleep 1
  done
  mounted=""
  for i in $(seq 1 120); do attached "$img" || return 0; sleep 0.5; done
  die "$img is still attached after its detach"
}

hidden() { [ $(( $(stat -f %f "$1") & 0x8000 )) != 0 ]; }  # hidden PATH: the UF_HIDDEN flag is set

custom_icon_bit() {  # custom_icon_bit DIR: status 0 when DIR's FinderInfo has kHasCustomIcon (0x0400)
  local hex
  hex="$(xattr -px com.apple.FinderInfo "$1" 2>/dev/null | tr -d ' \n')" || return 1
  [ "${#hex}" = 64 ] && [ $(( 0x${hex:16:2} & 4 )) != 0 ]
}

set_custom_icon_bit() {  # set_custom_icon_bit DIR: set kHasCustomIcon in DIR's FinderInfo, other bytes kept
  local hex
  hex="$(xattr -px com.apple.FinderInfo "$1" 2>/dev/null | tr -d ' \n')" || hex=""
  [ "${#hex}" = 64 ] || hex="$(printf '0%.0s' $(seq 1 64))"
  hex="${hex:0:16}$(printf '%02x' $(( 0x${hex:16:2} | 4 )))${hex:18}"
  xattr -wx com.apple.FinderInfo "$hex" "$1"
}

volume_problems() {  # volume_problems MNT [TIFF]: the mounted image's problems, one `FAIL:` line each
  local m="$1" tiff="${2:-}" items info out
  items="$(ls -A "$m" | sort | paste -sd' ' -)"
  [ "$items" = "$ITEMS" ] || echo "FAIL: the volume holds '$items', not '$ITEMS'"
  [ "$(readlink "$m/Applications")" = /Applications ] || echo "FAIL: Applications is not a link to /Applications"
  if [ ! -d "$m/IDEiL.app/Contents" ]; then echo "FAIL: IDEiL.app is not an app bundle"
  elif ! out="$(codesign --verify --deep --strict "$m/IDEiL.app" 2>&1)"; then
    echo "FAIL: IDEiL.app's signature does not verify: $(head -1 <<<"$out")"
  fi
  if [ ! -f "$m/.background/background.tiff" ]; then echo "FAIL: the picture .background/background.tiff is missing"
  else
    hidden "$m/.background" || echo "FAIL: .background is not hidden"
    info="$(tiffutil -info "$m/.background/background.tiff" 2>&1)"
    [ "$(grep -c 'Image Width:' <<<"$info")" = 2 ] && grep -q 'Image Width: 640 Image Length: 400' <<<"$info" \
      && grep -q 'Image Width: 1280 Image Length: 800' <<<"$info" \
      || echo "FAIL: the picture is not one 640 x 400 and one 1280 x 800 image"
    if [ -n "$tiff" ]; then cmp -s "$tiff" "$m/.background/background.tiff" || echo "FAIL: the picture differs from $tiff"; fi
  fi
  if [ ! -f "$m/.VolumeIcon.icns" ]; then echo "FAIL: the volume icon .VolumeIcon.icns is missing"
  else
    hidden "$m/.VolumeIcon.icns" || echo "FAIL: .VolumeIcon.icns is not hidden"
    cmp -s "$m/.VolumeIcon.icns" "$m/IDEiL.app/Contents/Resources/IDEiL.icns" \
      || echo "FAIL: the volume icon is not IDEiL.app's icon"
  fi
  custom_icon_bit "$m" || echo "FAIL: the volume's custom-icon bit is not set"
  if [ ! -f "$m/.DS_Store" ]; then echo "FAIL: the window layout .DS_Store is missing"
  elif ! out="$(python3 -I -B "$root/scripts/dmg-layout-read.py" "$m/.DS_Store" --volume "$m" "${LAYOUT[@]}" 2>&1)"; then
    sed 's/^/FAIL: layout: /' <<<"$out"
  fi
}

check_image() {  # check_image IMG [TIFF]: check the shipped image (see the header); status 1 on a problem
  local img="$1" tiff="${2:-}" info vol p
  [ -f "$img" ] || die "no image $img"
  info="$(hdiutil imageinfo "$img" 2>&1)" || die "hdiutil imageinfo $img: $info"
  grep -q '^Format: UDZO$' <<<"$info" || { echo "FAIL: $img is not a compressed read-only (UDZO) image"; return 1; }
  grep -qE '^[[:space:]]+HFS\+:' <<<"$info" || { echo "FAIL: $img has no HFS+ volume"; return 1; }
  [ -n "$work" ] || scratch
  attach "$img" "$work/check" -readonly
  vol="$(diskutil info "$mounted" 2>/dev/null | sed -n 's/^ *Volume Name: *//p')"
  p="$(volume_problems "$mounted" "$tiff")"
  [ "$vol" = IDEiL ] || p="${p:+$p
}FAIL: the volume is named '$vol', not IDEiL"
  detach
  if [ -n "$p" ]; then echo "$p"; return 1; fi
  echo "   check: PASS (UDZO, HFS+ volume IDEiL: IDEiL.app, the Applications link, the hidden picture (2 images) and volume icon (the app's, custom-icon bit set), the layout read back)"
}

build_image() {  # build_image APP IMG VERSION ARCH [TIFF]: build the image (see the header)
  local app="$1" img="$2" version="$3" arch="$4" tiff="${5:-}" s kb out
  [ -d "$app/Contents" ] || die "$app is not an app bundle"
  [ -s "$app/Contents/Resources/IDEiL.icns" ] || die "$app has no Contents/Resources/IDEiL.icns"
  mkdir -p "$(dirname "$img")"; img="$(cd "$(dirname "$img")" && pwd)/$(basename "$img")"
  scratch; s="$work/stage"; mkdir -p "$s/.background" "$work/art"
  if [ -n "$tiff" ]; then
    cp "$tiff" "$work/background.tiff" || die "no picture $tiff"
  else
    echo "   art: ideil-art dmg --version $version --arch $arch (drawn by PILean)"
    [ -x "$root/.lake/build/bin/ideil-art" ] || die "no .lake/build/bin/ideil-art (lake build ideil-art)"
    "$root/.lake/build/bin/ideil-art" dmg "$work/art" --version "$version" --arch "$arch" | sed 's/^/     /'
    [ "${PIPESTATUS[0]}" = 0 ] || die "ideil-art dmg failed"
    out="$(tiffutil -cathidpicheck "$work/art/dmg-background.png" "$work/art/dmg-background@2x.png" \
      -out "$work/background.tiff" 2>&1)" || die "tiffutil -cathidpicheck failed: $out"
  fi
  cp -c -R "$app" "$s/IDEiL.app" 2>/dev/null || { rm -rf "$s/IDEiL.app"; cp -R "$app" "$s/IDEiL.app"; }
  ln -s /Applications "$s/Applications"
  cp "$work/background.tiff" "$s/.background/background.tiff"
  cp "$app/Contents/Resources/IDEiL.icns" "$s/.VolumeIcon.icns"
  kb="$(du -sk "$s" | cut -f1)"
  echo "   read-write HFS+ image ($(( kb / 1024 )) MiB staged)"
  # a blank image (nothing is attached while it is made), attached under the scratch folder only
  hdiutil create -quiet -type UDIF -fs HFS+ -volname IDEiL -size "$(( kb + kb / 10 + 16384 ))k" \
    "$work/rw.dmg" || die "hdiutil create failed"
  attach "$work/rw.dmg" "$work/rw" -noverify
  ditto "$s" "$mounted" || die "could not copy the stage onto the image"
  rm -rf "$s"
  chflags hidden "$mounted/.background" "$mounted/.VolumeIcon.icns" || die "chflags hidden failed"
  set_custom_icon_bit "$mounted" || die "could not set the volume's custom-icon bit"
  python3 -I -B "$root/scripts/dmg-layout.py" --volume "$mounted" "${LAYOUT[@]}" | sed 's/^/   /'
  [ "${PIPESTATUS[0]}" = 0 ] || die "dmg-layout.py failed"
  rm -rf "$mounted/.fseventsd" "$mounted/.Trashes" "$mounted/.Spotlight-V100"
  [ -f "$mounted/.DS_Store" ] || die "dmg-layout.py wrote no .DS_Store"
  detach_rw "$work/rw.dmg"
  rm -f "$img" "$img.sha256"
  hdiutil convert -quiet "$work/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$img" || die "hdiutil convert failed"
  rm -f "$work/rw.dmg"
  check_image "$img" "$work/background.tiff" || { rm -f "$img"; die "the built image failed its check (removed)"; }
  (cd "$(dirname "$img")" && shasum -a 256 "$(basename "$img")" >"$(basename "$img").sha256")
  echo "   sha256 $(cut -d' ' -f1 "$img.sha256") ($(basename "$img").sha256)"
}

[ "$(uname -s)" = Darwin ] || { echo "dmg-build: macOS only" >&2; exit 2; }
cmd="${1:-}"; [ $# -gt 0 ] && shift
case "$cmd" in
  build)
    [ $# -ge 2 ] || usage
    a="$1"; i="$2"; shift 2
    v="$(sed -n 's/^def version : String := "\(.*\)"/\1/p' "$root/Ideil/Core/Version.lean")"; arch=arm64; bg=""
    while [ $# -gt 0 ]; do
      case "$1" in --version) v="${2:-}"; shift ;; --arch) arch="${2:-}"; shift ;; --background) bg="${2:-}"; shift ;;
        *) usage ;; esac; shift
    done
    build_image "$a" "$i" "$v" "$arch" "$bg" ;;
  check)
    [ $# -ge 1 ] || usage
    i="$1"; shift; t=""
    while [ $# -gt 0 ]; do case "$1" in --tiff) t="${2:-}"; shift ;; *) usage ;; esac; shift; done
    check_image "$i" "$t" ;;
  *) usage ;;
esac
