#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The lakefile's choice of the macOS SDK as Lake makes it when it configures a package (`guiSdk`,
# a `run_io` value; docs/design/mac-bundle.md, "The SDK"), in a scratch package whose lakefile is
# the SDK section of lakefile.lean and two scripts that print the configured choice and what
# `macSdkProblem` says of it. The toolchain's own Lake configures the package each time.
#   bash tests/build/sdk_configure.sh
# 1. The choice does not depend on how Lake is started. Lake is started directly, and under a
#    stand-in for a tool of Apple (a program that exports SDKROOT and DEVELOPER_DIR, as
#    /usr/bin/python3 and /usr/bin/git do for the programs that they start), with SDKROOT naming
#    a usable stand-in SDK: the two configurations print the same SDK, and it is not the stand-in.
# 2. The override. Configured with IDEIL_MACOS_SDK naming the stand-in SDK, the package has that
#    SDK (by its resolved path), also under the stand-in tool.
# 3. A stale configuration. Configured with the stand-in SDK, which is then removed: the problem
#    text says that the SDK is not there and names `lake -R`. Configured with an SDK that does not
#    exist (no SDK), then run with a usable one and no new configuration: the text says that the
#    package was configured without an SDK and names `lake -R`.
# 4. `CFlags.leanSdk`, the flags of the object that every GUI program links: the scratch package
#    has the lakefile's definition and a C object compiled with it. The object builds when the
#    configured SDK is there; in each stale state of part 3 its build stops with the text and
#    makes no object.
# Part 1 reads the SDK folders of this machine (the result is the same with or without a usable
# SDK there); the other parts use stand-in SDKs in the scratch folder. One small C file is compiled
# (`cc`); nothing is linked.
# Exit status: 0 when every case holds, 1 otherwise, 2 when the definitions cannot be read out of
# lakefile.lean or Lake does not run the scratch package.
# Shell, not Lean: it starts Lake several times with different environments.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
source scripts/env.sh
source tests/build/sdk_standin.sh || exit 2
lake="$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake"
tmp="$(mktemp -d "${TMPDIR:-/tmp}"/ideil-sdk-configure.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
mkdir -p "$tmp/pkg" "$tmp/home" "$tmp/dev"
cp lean-toolchain "$tmp/pkg/lean-toolchain"
{ printf 'import Lake\nopen Lake DSL\n\n%s\n\n' "$sdk_section"
  cat <<'LEAN'
package probe

/-- Prints the SDK that the package was configured with. -/
script choice do
  IO.println (guiSdk.getD "none")
  return 0

/-- Prints what `macSdkProblem` says of the configured SDK and the choice now. -/
script problem do
  IO.println ((← macSdkProblem guiSdk (← macSdk)).getD "no problem")
  return 0

namespace CFlags
LEAN
  # the flags of the GUI's first object, as the lakefile has them (leanInc and leanSdk)
  awk '/^def leanInc /{print} /^def leanSdk /{on=1} on && /^\/--/{exit} on' lakefile.lean
  cat <<'LEAN'
end CFlags

/-- An object compiled with the flags of the GUI's first object. -/
target gui_object pkg : System.FilePath := do
  let src ← inputTextFile (pkg.dir / "main.c")
  buildO (pkg.buildDir / "main.o") src #[] (← CFlags.leanSdk) "cc"
LEAN
} >"$tmp/pkg/lakefile.lean"
printf 'int main(void) { return 0; }\n' >"$tmp/pkg/main.c"
grep -q 'macSdkProblem' "$tmp/pkg/lakefile.lean" && grep -q '^def leanSdk ' "$tmp/pkg/lakefile.lean" \
  || { echo "sdk_configure: CFlags.leanSdk not found in lakefile.lean"; exit 2; }
old="x86_64-macos, arm64e-macos"
sdk "$tmp/sdks/Standin26.9.sdk" 26.9 "$old"; ln -s Standin26.9.sdk "$tmp/sdks/Link.sdk"
sdk "$tmp/sdks/Other26.8.sdk" 26.8 "$old"
# a stand-in for a tool of Apple: it exports the SDK and the developer directory, then starts its arguments
printf '#!/bin/sh\nexport SDKROOT="%s" DEVELOPER_DIR="%s"\nexec "$@"\n' "$tmp/sdks/Standin26.9.sdk" "$tmp/dev" >"$tmp/tool"
chmod +x "$tmp/tool"

# run VARS... -- ARGS...: Lake in the scratch package with ARGS, in an environment of only PATH, a
# scratch HOME, the toolchain's place and VARS; the last line of its output (the script's line,
# after Lake's own notes) and its status.
run() {
  local vars=() out rc
  while [ "$1" != -- ]; do vars+=("$1"); shift; done
  shift
  out="$(cd "$tmp/pkg" && env -i PATH=/usr/bin:/bin HOME="$tmp/home" ELAN_HOME="${ELAN_HOME:-}" LAKE_NO_CACHE=true \
    ${vars[@]+"${vars[@]}"} "$@" 2>&1)"; rc=$?
  printf '%s\n' "$out" | tail -n 1
  return $rc
}
bad=0
direct="$(run -- "$lake" -R script run choice)" || { echo "sdk_configure: Lake does not run the scratch package: $direct"; exit 2; }
under="$(run -- "$tmp/tool" "$lake" -R script run choice)"
set_only="$(run SDKROOT="$tmp/sdks/Standin26.9.sdk" DEVELOPER_DIR="$tmp/dev" -- "$lake" -R script run choice)"
if [ "$direct" = "$under" ] && [ "$direct" = "$set_only" ] && [ "$direct" != "$tmp/sdks/Standin26.9.sdk" ]; then
  echo "sdk_configure: started directly and under a tool that exports SDKROOT, Lake configures the same SDK ($direct)"
else
  echo "sdk_configure: FAIL the configured SDK depends on how Lake is started: directly '$direct', under a tool that exports SDKROOT '$under', with SDKROOT set '$set_only'"; bad=1
fi
over="$(run IDEIL_MACOS_SDK="$tmp/sdks/Link.sdk" -- "$tmp/tool" "$lake" -R script run choice)"
[ "$over" = "$tmp/sdks/Standin26.9.sdk" ] && echo "sdk_configure: IDEIL_MACOS_SDK gives its SDK, by its resolved path" \
  || { echo "sdk_configure: FAIL with IDEIL_MACOS_SDK the configured SDK is '$over'"; bad=1; }
ok="$(run IDEIL_MACOS_SDK="$tmp/sdks/Link.sdk" -- "$lake" script run problem)"
[ "$ok" = "no problem" ] || { echo "sdk_configure: FAIL a configured SDK that is there has the problem '$ok'"; bad=1; }
# built OUT-VARS...: status 0 when the object with the GUI's flags builds; the build's output in $tmp/build.out
built() { (cd "$tmp/pkg" && env -i PATH=/usr/bin:/bin HOME="$tmp/home" LAKE_NO_CACHE=true "$@" "$lake" build gui_object >"$tmp/build.out" 2>&1); }
built IDEIL_MACOS_SDK="$tmp/sdks/Link.sdk" && [ -f "$tmp/pkg/.lake/build/main.o" ] \
  || { echo "sdk_configure: FAIL the object with the GUI's flags does not build with a configured SDK that is there:"; tail -5 "$tmp/build.out"; bad=1; }
mv "$tmp/sdks/Standin26.9.sdk" "$tmp/sdks/Moved.sdk"
gone="$(run IDEIL_MACOS_SDK="$tmp/sdks/Other26.8.sdk" -- "$lake" script run problem)"
case "$gone" in "the macOS SDK that this package was configured with is not there: $tmp/sdks/Standin26.9.sdk."*'`lake -R build <target>`'*)
    echo "sdk_configure: a configured SDK that was removed is said, with lake -R" ;;
  *) echo "sdk_configure: FAIL after the configured SDK was removed: '$gone'"; bad=1 ;; esac
rm -f "$tmp/pkg/.lake/build/main.o"
if built IDEIL_MACOS_SDK="$tmp/sdks/Other26.8.sdk" || [ -f "$tmp/pkg/.lake/build/main.o" ] \
    || ! grep -q "the macOS SDK that this package was configured with is not there: $tmp/sdks/Standin26.9.sdk" "$tmp/build.out"; then
  echo "sdk_configure: FAIL the build of the GUI's object did not stop on a configured SDK that was removed:"; tail -5 "$tmp/build.out"; bad=1
else echo "sdk_configure: the build of the GUI's object stops on a configured SDK that was removed"; fi
none="$(run IDEIL_MACOS_SDK="$tmp/sdks/NoSuch.sdk" -- "$lake" -R script run choice)"
[ "$none" = none ] || { echo "sdk_configure: FAIL configured with an SDK that does not exist: '$none'"; bad=1; }
late="$(run IDEIL_MACOS_SDK="$tmp/sdks/Other26.8.sdk" -- "$lake" script run problem)"
case "$late" in "this package was configured when no macOS SDK was usable for the GUI link. $tmp/sdks/Other26.8.sdk is usable now."*'`lake -R build <target>`'*)
    echo "sdk_configure: a package configured without an SDK says so when one is usable, with lake -R" ;;
  *) echo "sdk_configure: FAIL configured without an SDK, one usable now: '$late'"; bad=1 ;; esac
if built IDEIL_MACOS_SDK="$tmp/sdks/Other26.8.sdk" || [ -f "$tmp/pkg/.lake/build/main.o" ] \
    || ! grep -q "this package was configured when no macOS SDK was usable" "$tmp/build.out"; then
  echo "sdk_configure: FAIL the build of the GUI's object did not stop in a package configured without an SDK:"; tail -5 "$tmp/build.out"; bad=1
else echo "sdk_configure: the build of the GUI's object stops in a package configured without an SDK"; fi
still="$(run IDEIL_MACOS_SDK="$tmp/sdks/NoSuch.sdk" -- "$lake" script run problem)"
case "$still" in "IDEIL_MACOS_SDK names $tmp/sdks/NoSuch.sdk, which the GUI cannot link against: no SDKSettings.json."*'`lake -R build <target>`'*) ;;
  *) echo "sdk_configure: FAIL configured without an SDK, none now: '$still'"; bad=1 ;; esac
# the GUI's process entry is compiled with these flags
grep -q '^c_objects leanSdk$' lakefile.lean || { echo "sdk_configure: FAIL no object is compiled with CFlags.leanSdk"; bad=1; }
[ "$bad" = 0 ] && echo "sdk_configure: PASS" || { echo "sdk_configure: FAIL"; exit 1; }
