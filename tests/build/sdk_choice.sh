#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The lakefile's choice of the macOS SDK that the GUI links against (`macSdkChoice`, `stubReadable`;
# docs/design/mac-bundle.md, "The SDK") on stand-in SDK folders in a scratch folder: a Mac with the
# Command Line Tools only, with Xcode only, with both and either one selected (one answer for both
# selections), with no usable SDK (the error names every SDK tried and why), two usable SDKs of one
# version (the Command Line Tools' folder wins), SDKROOT usable and not usable, a selected developer
# directory in a folder the lakefile does not list, and an SDK with several names (one candidate,
# named by its resolved path). Then the stub rule on texts: a known list, the target of the macOS 27
# stubs, an unknown platform, a list over two lines, no list, a list in block form, no Apple
# silicon macOS target. It reads no installed SDK and runs no linker.
#   bash tests/build/sdk_choice.sh
# Exit status: 0 when every case gives the expected line, 1 otherwise (both sets printed), 2 when
# the definitions cannot be read out of lakefile.lean.
# Shell, not Lean: the definitions live in lakefile.lean, which no Lean module can import; the script
# copies their text (and only that) into a scratch file and runs it with the toolchain's `lean`.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
source scripts/env.sh
tmp="$(mktemp -d /tmp/ideil-sdk.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
# the definitions: from the section's heading to the heading of the part that needs Lake
defs="$(awk '/^\/-! ## The macOS SDK of the GUI link/{on=1} /^\/-! ### The choice when Lake configures/{exit} on' lakefile.lean)"
[ -n "$defs" ] || { echo "sdk_choice: the SDK section not found in lakefile.lean"; exit 2; }
stubs="$(printf '%s\n' "$defs" | sed -n 's/^  #\["Cocoa".*/&/p; /^def guiFrameworks/,/^$/p' | grep -o '"[A-Za-z]*"' | tr -d '"' | sort -u)"
[ "$(printf '%s\n' "$stubs" | wc -l)" -ge 10 ] || { echo "sdk_choice: the frameworks not found in lakefile.lean"; exit 2; }

# sdk DIR VERSION TARGETS: a stand-in SDK folder DIR with SDKSettings.json of VERSION and, for each
# framework the GUI links and for the Objective-C runtime, a stub that names TARGETS.
sdk() {
  local f
  mkdir -p "$1/usr/lib"
  printf '{"CanonicalName": "macosx%s", "Version": "%s"}\n' "$2" "$2" >"$1/SDKSettings.json"
  for f in $stubs; do
    mkdir -p "$1/System/Library/Frameworks/$f.framework"
    stub "$3" >"$1/System/Library/Frameworks/$f.framework/$f.tbd"
  done
  stub "$3" >"$1/usr/lib/libobjc.tbd"
}
# stub TARGETS: the text of a stub whose two target lists name TARGETS.
stub() {
  printf -- '--- !tapi-tbd\ntbd-version:     4\ntargets:         [ %s ]\ninstall-name:    /x\nexports:\n  - targets:         [ %s ]\n    symbols:         [ _x ]\n...\n' "$1" "$1"
}
old="x86_64-macos, arm64e-macos"; new="x86_64-macos, arm64e-macos, arm64e.x1-macos"
# the Command Line Tools: 13.1 (too old), an empty folder, 26.5 under two names, 27.0 under three
clt="$tmp/clt/SDKs"
sdk "$clt/MacOSX13.1.sdk" 13.1 "x86_64-macos, arm64-macos, arm64e-macos"
mkdir -p "$clt/MacOSX13.3.sdk"
sdk "$clt/MacOSX26.5.sdk" 26.5 "$old"; ln -s MacOSX26.5.sdk "$clt/MacOSX26.sdk"
sdk "$clt/MacOSX27.0.sdk" 27.0 "$new"; ln -s MacOSX27.0.sdk "$clt/MacOSX27.sdk"; ln -s MacOSX27.0.sdk "$clt/MacOSX.sdk"
# Xcode with the 27.2 SDK only, as installed
xc="$tmp/xcode/SDKs"
sdk "$xc/MacOSX.sdk" 27.2 "$new"; ln -s MacOSX.sdk "$xc/MacOSX27.2.sdk"
# an Xcode whose one SDK the linker reads; one with the same version as the Command Line Tools'
xr="$tmp/xcode-readable/SDKs"; sdk "$xr/MacOSX.sdk" 26.4 "$old"; ln -s MacOSX.sdk "$xr/MacOSX26.4.sdk"
xs="$tmp/xcode-same/SDKs"; sdk "$xs/MacOSX.sdk" 26.5 "$old"
# a developer directory in another place, with a newer readable SDK; an SDK for SDKROOT
other="$tmp/other/SDKs"; sdk "$other/MacOSX.sdk" 26.6 "$old"
sdk "$tmp/root/Mine.sdk" 26.1 "$old"
none="$tmp/none"

{ printf 'import Lean.Data.Json\n%s\n\n' "$defs"
  cat <<LEAN
def show' (name : String) (folders : Array String) (selected sdkroot : Option String) : IO Unit := do
  match ← macSdkChoice folders selected sdkroot with
  | .ok sdk => IO.println s!"{name}: {sdk.path} {sdk.version.1}.{sdk.version.2}"
  | .error why => IO.println s!"{name}: error {why}"

def stubText (list : String) : String := s!"tbd-version: 4\ntargets: {list}\ninstall-name: /x\n"

#eval show IO Unit from do
  let clt := "$clt"; let xc := "$xc"; let xr := "$xr"; let xs := "$xs"; let none' := "$none"
  show' "tools only" #[clt, none'] (some (clt ++ "/MacOSX.sdk")) none
  show' "xcode only, readable" #[none', xr] (some (xr ++ "/MacOSX.sdk")) none
  show' "both, xcode selected" #[clt, xc] (some (xc ++ "/MacOSX.sdk")) none
  show' "both, tools selected" #[clt, xc] (some (clt ++ "/MacOSX.sdk")) none
  show' "both, nothing selected" #[clt, xc] none none
  show' "none usable" #[none', xc] (some (xc ++ "/MacOSX.sdk")) none
  show' "nothing installed" #[none'] none none
  show' "one version twice" #[clt, xs] (some (xs ++ "/MacOSX.sdk")) none
  show' "one version twice, other order" #[xs, clt] (some (xs ++ "/MacOSX.sdk")) none
  show' "selected elsewhere" #[clt, xc] (some "$other/MacOSX.sdk") none
  show' "sdkroot usable" #[clt, xc] (some "$tmp/root/Mine.sdk") (some "$tmp/root/Mine.sdk")
  show' "sdkroot not usable" #[clt, xc] (some (xc ++ "/MacOSX.sdk")) (some (xc ++ "/MacOSX.sdk"))
  show' "sdkroot by another name" #[clt, xc] none (some (clt ++ "/MacOSX26.sdk"))
  for (name, text) in [
      ("known", stubText "[ x86_64-macos, arm64e-macos, arm64-maccatalyst, arm64-ios-simulator ]"),
      ("new architecture", stubText "[ x86_64-macos, arm64e-macos, arm64e.x1-macos ]"),
      ("new platform", stubText "[ arm64-macos, arm64-newos ]"),
      ("two lines", stubText "[ x86_64-macos, arm64-macos,\n    arm64e-macos ]"),
      ("two lines, new", stubText "[ x86_64-macos, arm64-macos,\n    arm64e.x1-macos ]"),
      ("second list new", stubText "[ arm64-macos ]\nexports:\n  - targets: [ arm64.x1-macos ]"),
      ("no list", "tbd-version: 4\ninstall-name: /x\n"),
      ("block form", stubText "\n  - arm64-macos\n"),
      ("no arm64 macos", stubText "[ x86_64-macos, arm64-ios ]"),
      ("empty", "")] do
    IO.println s!"stub {name}: {stubReadable text}"
LEAN
} >"$tmp/T.lean"
got="$(lean "$tmp/T.lean" 2>&1)"
want="tools only: $clt/MacOSX26.5.sdk 26.5
xcode only, readable: $xr/MacOSX.sdk 26.4
both, xcode selected: $clt/MacOSX26.5.sdk 26.5
both, tools selected: $clt/MacOSX26.5.sdk 26.5
both, nothing selected: $clt/MacOSX26.5.sdk 26.5
none usable: error no macOS SDK that the GUI can link against. It must be an SDK of macOS 26.0 or later whose library stubs the linker of the Lean toolchain reads. Folders searched: $none, $xc, $xc. SDKs found: $xc/MacOSX.sdk: the linker of the toolchain cannot read System/Library/Frameworks/Cocoa.framework/Cocoa.tbd (targets that it does not know: arm64e.x1-macos).
nothing installed: error no macOS SDK that the GUI can link against. It must be an SDK of macOS 26.0 or later whose library stubs the linker of the Lean toolchain reads. Folders searched: $none. No SDK is there.
one version twice: $clt/MacOSX26.5.sdk 26.5
one version twice, other order: $xs/MacOSX.sdk 26.5
selected elsewhere: $other/MacOSX.sdk 26.6
sdkroot usable: $tmp/root/Mine.sdk 26.1
sdkroot not usable: $clt/MacOSX26.5.sdk 26.5
sdkroot by another name: $clt/MacOSX26.5.sdk 26.5
stub known: true
stub new architecture: false
stub new platform: false
stub two lines: true
stub two lines, new: false
stub second list new: false
stub no list: false
stub block form: false
stub no arm64 macos: false
stub empty: false"
if [ "$got" = "$want" ]; then
  # the error of the real layout's kind names each SDK tried: the old one, the empty one, the new one
  why="$(printf 'import Lean.Data.Json\n%s\n\n#eval show IO Unit from do\n  match ← macSdkChoice #["%s"] none none with\n  | .ok sdk => IO.println sdk.path\n  | .error why => IO.println why\n' "$defs" "$tmp/onlybad" >"$tmp/U.lean"
    mkdir -p "$tmp/onlybad"; cp -R "$clt/MacOSX13.1.sdk" "$clt/MacOSX13.3.sdk" "$clt/MacOSX27.0.sdk" "$tmp/onlybad/"
    lean "$tmp/U.lean" 2>&1)"
  for part in "MacOSX13.1.sdk: version 13.1 is before macOS 26.0" "MacOSX13.3.sdk: no SDKSettings.json" \
      "MacOSX27.0.sdk: the linker of the toolchain cannot read"; do
    case "$why" in *"$part"*) ;; *) echo "sdk_choice: FAIL the error does not say '$part':"; echo "$why"; exit 1 ;; esac
  done
  echo "sdk_choice: PASS"; exit 0
fi
echo "sdk_choice: FAIL"; echo "want:"; echo "$want"; echo "got:"; echo "$got"; exit 1
