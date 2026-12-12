#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The lakefile's rule for a library stub that the linker reads (`stubArchs`, `stubPlatforms`,
# `stubReadable`; docs/design/mac-bundle.md, "The SDK") against the linker itself: the `ld64.lld`
# of the pinned Lean toolchain, started as the GUI's link starts it (the toolchain's clang with
# -fuse-ld=lld). A toolchain whose linker knows another set of targets, or reads another form of
# a stub, fails this check, so the lists in the lakefile are changed with the toolchain.
#   bash tests/build/sdk_linker.sh
# 1. Targets. For each architecture name of a list (the lakefile's and names that it does not
#    have, the `arm64e.x1` of the macOS 27 stubs among them) a stand-in stub `libfoo.tbd` names
#    `arm64-macos` and `<name>-macos`, and a small program that calls its one function is linked
#    against it; the same for each platform name with `arm64-<name>`. The link passes exactly for
#    the names that `stubTargetKnown` accepts.
# 2. Forms. Stubs with a list over two lines, a list in block form, quotation marks, a `target:`
#    key in `uuids` (known and unknown), an unknown target in a second list, no Apple silicon
#    macOS target, `arm64e-macos` alone: the link passes exactly when `stubReadable` says so.
# 3. The table of stubs (`macSdkStubs`). When the lakefile's choice finds a usable SDK on this
#    machine (`macSdk`), the GUI's frameworks are linked against it with `-Wl,-t`, and the stubs
#    that the linker opened in the SDK must be the table's. Without a usable SDK this part is not
#    run, and the line says so.
# It writes only its scratch folder, and reads the toolchain and, for part 3, the installed SDK.
# Exit status: 0 when every case agrees, 1 otherwise (each difference printed), 2 when the
# definitions cannot be read, or the compiler or the linker cannot be started.
# Shell, not Lean: it starts the C compiler and the linker and compares their results with
# definitions of lakefile.lean, which no Lean module can import.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
source scripts/env.sh
source tests/build/sdk_standin.sh || exit 2
tc="$IDEIL_SUITE_TOOLCHAIN_DIR"
[ -x "$tc/bin/clang" ] && [ -x "$tc/bin/ld64.lld" ] || { echo "sdk_linker: no clang or ld64.lld in the toolchain $tc"; exit 2; }
tmp="$(mktemp -d "${TMPDIR:-/tmp}"/ideil-sdk-linker.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
printf 'extern int foo(void);\nint main(void) { return foo(); }\n' >"$tmp/uses.c"
printf 'int main(void) { return 0; }\n' >"$tmp/plain.c"
/usr/bin/cc -c "$tmp/uses.c" -o "$tmp/uses.o" && /usr/bin/cc -c "$tmp/plain.c" -o "$tmp/plain.o" \
  || { echo "sdk_linker: /usr/bin/cc does not compile"; exit 2; }

# links NAME: status 0 when the program that calls `foo` links against the stub $tmp/NAME/libfoo.tbd.
links() {
  "$tc/bin/clang" "$tmp/uses.o" -o "$tmp/$1/out" -L"$tmp/$1" -lfoo -mmacosx-version-min=26.0 --sysroot "$tc" \
    -L "$tc/lib/libc" -fuse-ld=lld >"$tmp/$1/link.log" 2>&1
}
# case_stub NAME TEXT: the stub of the case NAME: TEXT in the place of the first target list,
# after the header of a stub, with an export of `_foo` for arm64-macos and arm64e-macos unless TEXT
# has its own `exports:`.
case_stub() {
  mkdir -p "$tmp/$1"
  { printf -- '--- !tapi-tbd\ntbd-version:     4\ntargets:         %s\ninstall-name:    /usr/lib/libfoo.dylib\n' "$2"
    case "$2" in *exports:*) ;; *) printf 'exports:\n  - targets:         [ %s ]\n    symbols:         [ _foo ]\n' "${3:-arm64-macos}" ;; esac
    printf '...\n'; } >"$tmp/$1/libfoo.tbd"
}
# an honest stub links, so a failed link below is the stub's
case_stub honest "[ arm64-macos ]"
links honest || { echo "sdk_linker: the linker does not link a plain stub:"; head -5 "$tmp/honest/link.log"; exit 2; }

archs="i386 x86_64 x86_64h armv4t armv5 armv6 armv6m armv7 armv7em armv7k armv7m armv7s arm64 arm64e arm64_32
arm64e.x1 arm64.x1 ppc ppc64 riscv32 arm64ec armv8 aarch64 ARM64 x86 arm"
platforms="macos ios tvos watchos bridgeos maccatalyst ios-simulator tvos-simulator watchos-simulator driverkit xros
xros-simulator visionos visionos-simulator macosx iosmac sepos firmware newos unknown MacOS macos-simulator"
: >"$tmp/cases.txt"
n=0
for a in $archs; do n=$((n + 1)); case_stub "a$n" "[ arm64-macos, $a-macos ]"; echo "a$n target $a-macos" >>"$tmp/cases.txt"; done
for p in $platforms; do n=$((n + 1)); case_stub "p$n" "[ arm64-macos, arm64-$p ]"; echo "p$n target arm64-$p" >>"$tmp/cases.txt"; done
# form NAME TEXT [EXPORT-TARGETS]: a case of the forms: the stub (case_stub) and its line in the list of cases.
form() { case_stub "$1" "$2" "${3:-}"; echo "$1 form" >>"$tmp/cases.txt"; }
form two-lines "[ x86_64-macos,
                   arm64-macos ]"
form block-form "
  - x86_64-macos
  - arm64-macos"
form block-form-new "
  - arm64-macos
  - arm64e.x1-macos"
form quotation-marks "[ 'x86_64-macos', \"arm64-macos\" ]"
form uuids "[ arm64-macos ]
uuids:
  - target:          arm64-macos
    value:           00000000-0000-0000-0000-000000000000"
form uuids-new "[ arm64-macos ]
uuids:
  - target:          arm64e.x1-macos
    value:           00000000-0000-0000-0000-000000000000"
form second-list-new "[ arm64-macos ]
exports:
  - targets:         [ arm64-macos ]
    symbols:         [ _foo ]
  - targets:         [ arm64e.x1-macos ]
    symbols:         [ _bar ]"
form no-arm64-macos "[ x86_64-macos, arm64-ios ]" "x86_64-macos, arm64-ios"
form arm64e-alone "[ arm64e-macos ]" "arm64e-macos"
form x86-alone "[ x86_64-macos ]" "x86_64-macos"

# what the lakefile says of each case
{ printf 'import Lean.Data.Json\n%s\n\n' "$sdk_defs"
  cat <<LEAN
#eval show IO Unit from do
  for l in (← IO.FS.readFile "$tmp/cases.txt").splitOn "\n" do
    match l.splitOn " " with
    | [name, "target", t] => IO.println s!"{name} {stubTargetKnown t}"
    | [name, "form"] =>
      IO.println s!"{name} {stubReadable (← IO.FS.readFile s!"$tmp/{name}/libfoo.tbd")}"
    | _ => pure ()
  match ← macSdk with
  | .ok sdk => IO.println s!"sdk {sdk.path}"
  | .error _ => IO.println "sdk none"
  IO.println s!"archs {" ".intercalate stubArchs}"
  IO.println s!"platforms {" ".intercalate stubPlatforms}"
LEAN
} >"$tmp/T.lean"
lean "$tmp/T.lean" >"$tmp/says.txt" 2>&1 || { echo "sdk_linker: the definitions do not run:"; head -20 "$tmp/says.txt"; exit 2; }
bad=0
# every name of the lakefile's lists is among the cases (a name added there is tried here)
for a in $(sed -n 's/^archs //p' "$tmp/says.txt"); do
  case " $(echo $archs) " in *" $a "*) ;; *) echo "sdk_linker: FAIL the architecture $a of the lakefile is not tried"; bad=1 ;; esac
done
for p in $(sed -n 's/^platforms //p' "$tmp/says.txt"); do
  case " $(echo $platforms) " in *" $p "*) ;; *) echo "sdk_linker: FAIL the platform $p of the lakefile is not tried"; bad=1 ;; esac
done
agree=0
while read -r name kind what; do
  says="$(sed -n "s/^$name //p" "$tmp/says.txt")"
  if links "$name"; then linker=true; else linker=false; fi
  if [ "$says" = "$linker" ]; then agree=$((agree + 1))
  else echo "sdk_linker: FAIL $name ($kind${what:+ $what}): the lakefile says $says, the linker $linker ($(grep -m1 -o 'error: .*' "$tmp/$name/link.log" | cut -c1-160))"; bad=1; fi
done <"$tmp/cases.txt"
echo "sdk_linker: $agree of $(grep -c . "$tmp/cases.txt") stand-in stubs: the lakefile's rule and the toolchain's linker agree"

# the table of stubs against the link of the GUI's frameworks with the chosen SDK
chosen="$(sed -n 's/^sdk //p' "$tmp/says.txt")"
if [ "$chosen" = none ] || [ -z "$chosen" ]; then
  echo "sdk_linker: the table of stubs is not compared: no usable macOS SDK is installed"
else
  fws="$(printf '%s\n' "$sdk_defs" | awk '/^def guiFrameworks/{on=1; next} on && /^$/{exit} on' | grep -o '"[A-Za-z]*"' | tr -d '"')"
  args=(); for f in $fws; do args+=(-framework "$f"); done
  if "$tc/bin/clang" "$tmp/plain.o" -o "$tmp/gui.out" -F"$chosen/System/Library/Frameworks" -L"$chosen/usr/lib" "${args[@]}" -lobjc \
      -mmacosx-version-min=26.0 --sysroot "$tc" -L "$tc/lib/libc" -fuse-ld=lld -Wl,-t >"$tmp/gui.log" 2>&1; then
    grep -F "$chosen/" "$tmp/gui.log" | sed "s|^$chosen/||; s|(.*||" | LC_ALL=C sort -u >"$tmp/opened.txt"
    printf '%s\n' "$sdk_stubs" | LC_ALL=C sort -u >"$tmp/table.txt"
    if cmp -s "$tmp/opened.txt" "$tmp/table.txt"; then
      echo "sdk_linker: the $(grep -c . "$tmp/table.txt") stubs of the table are those that the link opens in $chosen"
    else
      echo "sdk_linker: FAIL the stubs that the link opens in $chosen are not the table's (< the link, > the table):"
      diff "$tmp/opened.txt" "$tmp/table.txt" | grep '^[<>]'; bad=1
    fi
  else
    echo "sdk_linker: FAIL the GUI's frameworks do not link against the chosen SDK $chosen:"; head -5 "$tmp/gui.log"; bad=1
  fi
fi
[ "$bad" = 0 ] && echo "sdk_linker: PASS" || { echo "sdk_linker: FAIL"; exit 1; }
