# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Stand-in macOS SDK folders for the tests of the lakefile's SDK choice (tests/build/sdk_choice.sh,
# sdk_linker.sh, sdk_configure.sh), which source this file from the top folder of the checkout. It
# sets:
#   sdk_defs    the text of the lakefile's definitions of the choice: from the heading "The macOS
#               SDK of the GUI link" to the heading of the part that Lake evaluates
#   sdk_section the same and that part too (to the heading "C and Objective-C objects")
#   sdk_stubs   the paths of the stubs that the choice reads in an SDK (`macSdkStubs`), one a line
# and defines:
#   stub TARGETS         the text of a stub whose target lists name TARGETS
#   sdk DIR VERSION TARGETS   a stand-in SDK folder DIR: SDKSettings.json with VERSION, and each
#                        stub of sdk_stubs with TARGETS
# It returns 2, with a line that says why, when the lakefile does not have the definitions.
# Shell, not Lean: the definitions live in lakefile.lean, which no Lean module can import; the
# tests copy their text into scratch files.
sdk_defs="$(awk '/^\/-! ## The macOS SDK of the GUI link/{on=1} /^\/-! ### The choice when Lake configures/{exit} on' lakefile.lean)"
sdk_section="$(awk '/^\/-! ## The macOS SDK of the GUI link/{on=1} /^\/-! ## C and Objective-C objects/{exit} on' lakefile.lean)"
[ -n "$sdk_defs" ] && [ "$sdk_section" != "$sdk_defs" ] || { echo "sdk_standin: the SDK section not found in lakefile.lean"; return 2; }
sdk_stubs="$(printf '%s\n' "$sdk_defs" | awk '/^def macSdkStubs/{on=1; next} on && /^$/{exit} on' | grep -o '"[^"]*\.tbd"' | tr -d '"')"
[ "$(printf '%s\n' "$sdk_stubs" | grep -c .)" -ge 14 ] || { echo "sdk_standin: the table of stubs not found in lakefile.lean"; return 2; }

# stub TARGETS: the text of a stub whose two target lists name TARGETS.
stub() {
  printf -- '--- !tapi-tbd\ntbd-version:     4\ntargets:         [ %s ]\ninstall-name:    /x\nexports:\n  - targets:         [ %s ]\n    symbols:         [ _x ]\n...\n' "$1" "$1"
}

# sdk DIR VERSION TARGETS: a stand-in SDK folder DIR with SDKSettings.json of VERSION and, for each
# stub that the choice reads, a stub that names TARGETS.
sdk() {
  local f
  mkdir -p "$1"
  printf '{"CanonicalName": "macosx%s", "Version": "%s"}\n' "$2" "$2" >"$1/SDKSettings.json"
  while IFS= read -r f; do
    mkdir -p "$1/$(dirname "$f")"
    stub "$3" >"$1/$f"
  done <<<"$sdk_stubs"
}
