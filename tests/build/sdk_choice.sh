#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The lakefile's choice of the macOS SDK that the GUI links against (`macSdkChoice`, `stubReadable`;
# docs/design/mac-bundle.md, "The SDK") on stand-in SDK folders in a scratch folder: a Mac with the
# Command Line Tools only, with Xcode only, with both in either order of the folders, with no
# usable SDK (the error names each folder and each SDK one time, and why), two usable SDKs of one
# version (the earlier folder wins), usable SDKs of two major versions (the newer one, also when
# its minor version is the lower one), an SDK with several names (one candidate, named by its
# resolved path), an SDK that lacks one stub of the table, and the override (`IDEIL_MACOS_SDK`):
# usable (taken, by its resolved path, also when a newer SDK is installed), not usable and not
# there (an error that names the variable; the SDKs beside it are not searched). Then the stub
# rule on texts: a known list, the target of the macOS 27 stubs, an unknown platform, a list over
# two lines, a list in block form, a second list, a `target:` key of `uuids`, quotation marks, no
# list, no Apple silicon macOS target. Last, what a stale configuration says (`macSdkProblem`).
# It reads no installed SDK and runs no linker (tests/build/sdk_linker.sh does).
#   bash tests/build/sdk_choice.sh
# Exit status: 0 when every case gives the expected line, 1 otherwise (both sets printed), 2 when
# the definitions cannot be read out of lakefile.lean.
# Shell, not Lean: the definitions live in lakefile.lean, which no Lean module can import; the script
# copies their text (and only that) into a scratch file and runs it with the toolchain's `lean`.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
source scripts/env.sh
source tests/build/sdk_standin.sh || exit 2
tmp="$(mktemp -d /tmp/ideil-sdk.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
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
# usable SDKs of two major versions: the newer major version has the lower minor version
maj="$tmp/majors/SDKs"; sdk "$maj/MacOSX26.9.sdk" 26.9 "$old"; sdk "$maj/MacOSX27.1.sdk" 27.1 "$old"
# an SDK without one stub of the table (the system library's)
part="$tmp/partial/SDKs"; sdk "$part/MacOSX26.8.sdk" 26.8 "$old"; rm "$part/MacOSX26.8.sdk/usr/lib/libSystem.tbd"
# an SDK in a folder that is not searched, for the override, with a usable SDK beside it
sdk "$tmp/own/Mine.sdk" 26.1 "$old"; ln -s Mine.sdk "$tmp/own/Link.sdk"; sdk "$tmp/own/MacOSX26.7.sdk" 26.7 "$old"
none="$tmp/none"
need="It must be an SDK of macOS 26.0 or later whose library stubs the linker of the Lean toolchain reads."

{ printf 'import Lean.Data.Json\n%s\n\n' "$sdk_defs"
  cat <<LEAN
def show' (name : String) (folders : Array String) (override : Option String) : IO Unit := do
  match ← macSdkChoice folders override with
  | .ok sdk => IO.println s!"{name}: {sdk.path} {sdk.version.1}.{sdk.version.2}"
  | .error why => IO.println s!"{name}: error {why}"

def stubText (list : String) : String := s!"tbd-version: 4\ntargets: {list}\ninstall-name: /x\n"

#eval show IO Unit from do
  let clt := "$clt"; let xc := "$xc"; let xr := "$xr"; let xs := "$xs"; let none' := "$none"
  show' "tools only" #[clt, none'] none
  show' "xcode only, readable" #[none', xr] none
  show' "both" #[clt, xc] none
  show' "both, other order" #[xc, clt] none
  show' "both, a folder twice" #[clt, xc, clt] none
  show' "none usable" #[none', xc, xc] none
  show' "nothing installed" #[none'] none
  show' "one version twice" #[clt, xs] none
  show' "one version twice, other order" #[xs, clt] none
  show' "a newer minor version in the later folder" #[xr, clt] none
  show' "two major versions" #["$maj"] none
  show' "two major versions, and an older one first" #[clt, "$maj"] none
  show' "a stub of the table is missing" #["$part"] none
  show' "override usable" #[clt, xc] (some "$tmp/own/Mine.sdk")
  show' "override by another name" #[clt, xc] (some "$tmp/own/Link.sdk")
  show' "override not usable" #[clt, xc] (some (xc ++ "/MacOSX.sdk"))
  show' "override not there" #[clt, xc] (some "$tmp/own/Gone.sdk")
  for (name, text) in [
      ("known", stubText "[ x86_64-macos, arm64e-macos, arm64-maccatalyst, arm64-ios-simulator ]"),
      ("new architecture", stubText "[ x86_64-macos, arm64e-macos, arm64e.x1-macos ]"),
      ("new platform", stubText "[ arm64-macos, arm64-newos ]"),
      ("two lines", stubText "[ x86_64-macos, arm64-macos,\n    arm64e-macos ]"),
      ("two lines, new", stubText "[ x86_64-macos, arm64-macos,\n    arm64e.x1-macos ]"),
      ("second list new", stubText "[ arm64-macos ]\nexports:\n  - targets: [ arm64.x1-macos ]"),
      ("quotation marks", stubText "[ 'x86_64-macos', \"arm64-macos\" ]"),
      ("block form", stubText "\n  - x86_64-macos\n  - arm64-macos"),
      ("block form, new", stubText "\n  - arm64-macos\n  - arm64e.x1-macos"),
      ("uuids", stubText "[ arm64-macos ]\nuuids:\n  - target: arm64-macos\n    value: 0-0"),
      ("uuids, new", stubText "[ arm64-macos ]\nuuids:\n  - target: arm64e.x1-macos\n    value: 0-0"),
      ("uuids, one line, new", stubText "[ arm64-macos ]\nuuids: [ { target: arm64e.x1-macos, value: 0 } ]"),
      ("no list", "tbd-version: 4\ninstall-name: /x\n"),
      ("a key and no entry", stubText ""),
      ("no arm64 macos", stubText "[ x86_64-macos, arm64-ios ]"),
      ("empty", "")] do
    IO.println s!"stub {name}: {stubReadable text}"
  let usable : Except String MacSdk := .ok { path := "/sdks/New.sdk", version := (26, 5), rank := 0 }
  for (name, configured, now) in [
      ("the configured SDK is there", some "$clt/MacOSX26.5.sdk", usable),
      ("the configured SDK is gone", some "$tmp/own/Gone.sdk", usable),
      ("configured without an SDK, none now", none, .error "no macOS SDK."),
      ("configured without an SDK, one now", none, usable)] do
    IO.println s!"stale, {name}: {(← macSdkProblem configured now).getD "no problem"}"
LEAN
} >"$tmp/T.lean"
got="$(lean "$tmp/T.lean" 2>&1)"
again='Configure the package again: give Lake the option -R one time (`lake -R build <target>`).'
want="tools only: $clt/MacOSX26.5.sdk 26.5
xcode only, readable: $xr/MacOSX.sdk 26.4
both: $clt/MacOSX26.5.sdk 26.5
both, other order: $clt/MacOSX26.5.sdk 26.5
both, a folder twice: $clt/MacOSX26.5.sdk 26.5
none usable: error no macOS SDK that the GUI can link against. $need Folders searched: $none, $xc. SDKs found: $xc/MacOSX.sdk: the linker of the toolchain cannot read System/Library/Frameworks/AppKit.framework/Versions/C/AppKit.tbd (targets that it does not know: arm64e.x1-macos). To use an SDK in another folder, set IDEIL_MACOS_SDK to its path.
nothing installed: error no macOS SDK that the GUI can link against. $need Folders searched: $none. No SDK is there. To use an SDK in another folder, set IDEIL_MACOS_SDK to its path.
one version twice: $clt/MacOSX26.5.sdk 26.5
one version twice, other order: $xs/MacOSX.sdk 26.5
a newer minor version in the later folder: $clt/MacOSX26.5.sdk 26.5
two major versions: $maj/MacOSX27.1.sdk 27.1
two major versions, and an older one first: $maj/MacOSX27.1.sdk 27.1
a stub of the table is missing: error no macOS SDK that the GUI can link against. $need Folders searched: $part. SDKs found: $part/MacOSX26.8.sdk: no usr/lib/libSystem.tbd. To use an SDK in another folder, set IDEIL_MACOS_SDK to its path.
override usable: $tmp/own/Mine.sdk 26.1
override by another name: $tmp/own/Mine.sdk 26.1
override not usable: error IDEIL_MACOS_SDK names $xc/MacOSX.sdk, which the GUI cannot link against: the linker of the toolchain cannot read System/Library/Frameworks/AppKit.framework/Versions/C/AppKit.tbd (targets that it does not know: arm64e.x1-macos). $need Without the variable, the build chooses an installed SDK.
override not there: error IDEIL_MACOS_SDK names $tmp/own/Gone.sdk, which the GUI cannot link against: no SDKSettings.json. $need Without the variable, the build chooses an installed SDK.
stub known: true
stub new architecture: false
stub new platform: false
stub two lines: true
stub two lines, new: false
stub second list new: false
stub quotation marks: true
stub block form: true
stub block form, new: false
stub uuids: true
stub uuids, new: false
stub uuids, one line, new: false
stub no list: false
stub a key and no entry: false
stub no arm64 macos: false
stub empty: false
stale, the configured SDK is there: no problem
stale, the configured SDK is gone: the macOS SDK that this package was configured with is not there: $tmp/own/Gone.sdk. $again
stale, configured without an SDK, none now: no macOS SDK. After a usable SDK is installed: $again
stale, configured without an SDK, one now: this package was configured when no macOS SDK was usable for the GUI link. /sdks/New.sdk is usable now. $again"
if [ "$got" = "$want" ]; then
  # the error of the real layout's kind names each SDK tried: the old one, the empty one, the new one
  why="$(printf 'import Lean.Data.Json\n%s\n\n#eval show IO Unit from do\n  match ← macSdkChoice #["%s"] none with\n  | .ok sdk => IO.println sdk.path\n  | .error why => IO.println why\n' "$sdk_defs" "$tmp/onlybad" >"$tmp/U.lean"
    mkdir -p "$tmp/onlybad"; cp -R "$clt/MacOSX13.1.sdk" "$clt/MacOSX13.3.sdk" "$clt/MacOSX27.0.sdk" "$tmp/onlybad/"
    lean "$tmp/U.lean" 2>&1)"
  for part in "MacOSX13.1.sdk: version 13.1 is before macOS 26.0" "MacOSX13.3.sdk: no SDKSettings.json" \
      "MacOSX27.0.sdk: the linker of the toolchain cannot read"; do
    case "$why" in *"$part"*) ;; *) echo "sdk_choice: FAIL the error does not say '$part':"; echo "$why"; exit 1 ;; esac
  done
  # the definitions read one variable of the environment, IDEiL's own, and start no program
  envs="$(printf '%s\n' "$sdk_section" | grep -o 'IO.getEnv "[^"]*"' | sort -u | tr '\n' ' ')"
  [ "$envs" = 'IO.getEnv "IDEIL_MACOS_SDK" ' ] || { echo "sdk_choice: FAIL the SDK section reads the environment: $envs"; exit 1; }
  if printf '%s\n' "$sdk_section" | grep -q 'IO.Process\|SDKROOT"\|xcrun"'; then
    echo "sdk_choice: FAIL the SDK section starts a program or reads SDKROOT"; exit 1
  fi
  echo "sdk_choice: PASS"; exit 0
fi
echo "sdk_choice: FAIL"; echo "want:"; echo "$want"; echo "got:"; echo "$got"; exit 1
