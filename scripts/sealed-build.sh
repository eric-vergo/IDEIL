#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The sealed build: the proofs check and the product's build in one fresh, private directory, so
# that the build the check reads and the build that ships are the same bytes
# (docs/design/proofs-package.md, "The sealed build").
#
#   bash scripts/sealed-build.sh build [--root DIR] [--commit REV] [--packages-from DIR]
#   bash scripts/sealed-build.sh verify SEALED --commit SHA [--digest SHA256] [--allow-modified] [FILE...]
#   bash scripts/sealed-build.sh selftest SEALED
#   bash scripts/sealed-build.sh recheck SEALED NAME MODULE...
#   bash scripts/sealed-build.sh packages MANIFEST PACKAGES-DIR FROM-DIR
#
# build: makes a new directory `<root>/seal.XXXXXX` (default root /tmp/ideil-sealed; a root inside
# this checkout is refused, and the directory is never one that exists already) holding only:
#   src/  the tracked files of the walked libraries and of the check (the root's lakefile, manifest,
#         toolchain and LICENSE, the root modules, Ideil/, IdeilGui/, c/, generator/lake-manifest.json,
#         proofs/, scripts/c-symbols.txt, scripts/dependency-pins.txt): with --commit, `git archive`
#         of that commit; without it, the files `git ls-files` lists, as they are on disk, and an
#         untracked .lean file of this checkout (outside every .lake folder) is a fault;
#   src/.lake/packages/<p>  each git package of the root's manifest at its manifest revision, from
#         the git objects of FROM's .lake/packages/<p> (default: this checkout's): the object files
#         are copied (never the working copy, never an alternates file), checked by `git fsck` (each
#         object's hash) and the revision checked out; no network, no build products;
#   plants/  the tracked tests/fixtures/proofs (the self-test's plants, built only in a copy later);
#   home/, tmp/  the HOME and TMPDIR of every program run in it.
# Then, every program with a clean environment (`env -i`: PATH /usr/bin:/bin:/usr/sbin:/sbin, so the
# C compiler is /usr/bin/cc and the SDK is xcrun's; HOME and TMPDIR inside the directory; git limited
# to local transports, no global or system git configuration; Lake's caches off) and the toolchain
# named by absolute path from the pinned lean-toolchain:
#   1. the dependencies' lakefiles and manifests against scripts/dependency-pins.txt (the exported
#      copy), before any `lake` run;
#   2. the checker (`lake -R build --wfail ideil-proofs-check` in proofs/; it imports only Lean),
#      copied to bin/ (mode 500) and its SHA-256 recorded;
#   3. the source files Lake builds each walked module from (`lake query`: the transitive imports of
#      the program roots and the theorems, and each module's source file; then every .lean file of a
#      source root whose top name is a walked one), and the source scan (`--scan --lake-files`);
#   4. the build: the theorems (`IdeilProofs`, warnings as errors), the program roots, and the product
#      executables ideil-gui-product, ideil-product, ideil-engine, ideil-engine-lib, ideil-engine-rt
#      (dependencies and C objects compiled from source here); then the link inputs of each product
#      executable: every path is under src/, the toolchain or the SDK;
#   5. the verdict (`--out out/`) on the built .olean files;
#   6. the seal manifest SEAL: the commit, the exported tree's digest, the toolchain, the C compiler,
#      the checker's digest, the scan's and the verdict's lines, the result (PASS or FAIL), and the
#      SHA-256 of every .olean, .ilean, .ir, .c, .o, archive and library under the build folders and
#      of each product executable; then the whole directory is made read-only.
# The last line is `sealed-build: SEALED <dir> <SHA-256 of SEAL>` (PASS) or `sealed-build: FAIL ...`.
# verify: SEALED's manifest has the given digest (if given), says PASS for commit SHA, was exported
# from that commit's files (or, --allow-modified, from modified tracked files on top of it), and
# each FILE (a path under src/) has the digest the manifest lists; each executable's link inputs
# (the files its .rsp names under src/) too.
# selftest: the check's self-test in a copy of SEALED (see `selftest` below).
# recheck: the second checker on the theorems of SEALED (see `recheck` below).
# packages: puts the git packages of MANIFEST into PACKAGES-DIR from FROM-DIR's git objects, as
# above (the release checkout's package folders: sources only).
# Exit status: 0 PASS, 1 a fault or a failed step, 2 usage.
# Shell, not Lean: it makes the directory and runs git, Lake and the checker before any IDEiL
# program exists.
set -u
# The script itself runs with a clean environment: it starts again under `env -i` with the system's
# bash (whose start-up the dynamic loader's variables do not reach), keeping only the thread count.
# The toolchain is found under the account's home as the user database gives it (never HOME,
# ELAN_HOME or another variable of the caller): `<home>/.elan/toolchains/<lean-toolchain>`.
if [ -z "${IDEIL_SEALED_CLEAN:-}" ]; then
  _home="$(/usr/bin/dscl . -read "/Users/$(/usr/bin/id -un)" NFSHomeDirectory | /usr/bin/awk '{ print $2 }')"
  exec /usr/bin/env -i IDEIL_SEALED_CLEAN=1 IDEIL_SEALED_HOME="$_home" \
    LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-8}" PATH=/usr/bin:/bin:/usr/sbin:/sbin LANG=C LC_ALL=C \
    /bin/bash "$0" "$@"
fi
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; checkout="$(cd "$here/.." && pwd -P)"

# usage: the header's usage lines on stderr, exit 2.
usage() { sed -n '8,12p' "$0" >&2; exit 2; }
# say <text...>: one line of progress.
say() { echo "sealed-build: $*"; }
# die <text...>: the failure line, exit 1.
die() { echo "sealed-build: FAIL ($*)"; exit 1; }
# cleangit <args...>: git with no global or system configuration, no hooks, local transports only.
cleangit() {
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 GIT_NO_LAZY_FETCH=1 \
    /usr/bin/git -c core.hooksPath=/dev/null -c core.fsmonitor=false -c advice.detachedHead=false "$@"
}
# sha <file>: its SHA-256.
sha() { /usr/bin/shasum -a 256 "$1" | cut -d' ' -f1; }
# toolchain_dir FILE: the folder of the toolchain the lean-toolchain FILE names, in elan's folder of
# the account's home (IDEIL_SEALED_HOME, from the user database), printed; fails when it is not
# installed.
toolchain_dir() {
  local t d
  t="$(tr -d '[:space:]' <"$1")"
  case "$t" in leanprover/lean4:v[0-9]*) ;; *) return 1 ;; esac
  d="$IDEIL_SEALED_HOME/.elan/toolchains/$(printf '%s' "$t" | sed 's|/|--|g; s|:|---|g')"
  [ -x "$d/bin/lake" ] && [ -x "$d/bin/lean" ] || return 1
  (cd "$d" && pwd -P)
}

# materialize MANIFEST PKGDIR FROM: each git package of MANIFEST at its revision in PKGDIR/<dir>,
# from the object files of FROM/<dir>/.git (see the header). Fails on a package that is not a plain
# clone (a .git file, an alternates file), whose objects do not hold the revision or fail fsck.
materialize() {
  local manifest="$1" pkgdir="$2" from="$3" name rev url sub src dst
  mkdir -p "$pkgdir" || return 1
  while IFS="$(printf '\t')" read -r name rev url sub; do
    [ -n "$name" ] || continue
    src="$from/$name"; dst="$pkgdir/$name"
    [ -d "$src/.git" ] && [ ! -L "$src" ] && [ ! -L "$src/.git" ] \
      || { echo "sealed-build: $src is not a plain git clone of the package $name"; return 1; }
    [ ! -e "$src/.git/objects/info/alternates" ] && [ ! -e "$src/.git/objects/info/http-alternates" ] \
      || { echo "sealed-build: $src borrows objects from another repository (alternates)"; return 1; }
    [ ! -e "$dst" ] || { echo "sealed-build: $dst exists already"; return 1; }
    mkdir -p "$dst" && cleangit init -q --template= "$dst" || return 1
    # the object files only: packs and loose objects, never info/ (alternates), never the working copy
    (cd "$src/.git/objects" && find . \( -path ./info -prune \) -o -type f \( -path './pack/*' -o \
      -path './[0-9a-f][0-9a-f]/*' \) -print | cpio -pdm "$dst/.git/objects" 2>/dev/null) || return 1
    cleangit -C "$dst" fsck --no-progress --strict --no-dangling "$rev" >/dev/null 2>"$dst.fsck" \
      || { echo "sealed-build: the objects of $src fail git fsck at $rev: $(head -3 "$dst.fsck")"; return 1; }
    rm -f "$dst.fsck"
    [ "$(cleangit -C "$dst" cat-file -t "$rev" 2>/dev/null)" = commit ] \
      || { echo "sealed-build: $src does not hold the pinned revision $rev of $name"; return 1; }
    cleangit -C "$dst" checkout -q --detach "$rev" && cleangit -C "$dst" remote add origin "$url" \
      || return 1
    [ "$(cleangit -C "$dst" rev-parse HEAD)" = "$rev" ] && [ -z "$(cleangit -C "$dst" status --porcelain)" ] \
      || { echo "sealed-build: $dst is not clean at $rev"; return 1; }
    [ -z "$sub" ] || [ -d "$dst/$sub" ] || { echo "sealed-build: $name has no folder $sub at $rev"; return 1; }
    echo "  $name $rev"
  done < <(/usr/bin/python3 -I -c 'import json, sys
for p in json.load(open(sys.argv[1]))["packages"]:
    if p.get("type") == "git":
        print("\t".join([p["name"].strip("«»"), p["rev"], p["url"], p.get("subDir") or ""]))' "$manifest")
}

# sealed_env <args...>: runs a program with the sealed build's clean environment (see the header).
sealed_env() {
  env -i HOME="$S/home" TMPDIR="$S/tmp/" PATH=/usr/bin:/bin:/usr/sbin:/sbin LANG=C LC_ALL=C \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 \
    GIT_NO_LAZY_FETCH=1 LAKE_NO_CACHE=true LAKE_ARTIFACT_CACHE=false \
    LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-8}" "$@"
}
# run <name> <dir> <args...>: runs ARGS in DIR (under src/) with the clean environment, its output
# in logs/NAME.log, the last lines printed; returns its status.
run() {
  local name="$1" dir="$2" rc; shift 2
  echo "-- $name"
  (cd "$S/src/$dir" && sealed_env "$@") >"$S/logs/$name.log" 2>&1; rc=$?
  if [ $rc = 0 ]; then tail -n 4 "$S/logs/$name.log"; else tail -n 40 "$S/logs/$name.log"; fi
  return $rc
}
# checker_ok: fails unless the checker's copy has the digest recorded when it was built.
checker_ok() { [ "$(sha "$S/bin/ideil-proofs-check")" = "$checker_sum" ]; }
# check <args...>: the checker's copy in src/proofs with the package's search path.
check() {
  checker_ok || { echo "sealed-build: the checker's copy changed after it was built"; return 1; }
  (cd "$S/src/proofs" && sealed_env LEAN_SYSROOT="$tc" LEAN_PATH="$lp" LEAN_SRC_PATH="$lsp" \
    "$S/bin/ideil-proofs-check" --runtime-symbols "$S/scan/runtime-symbols.txt" "$@")
}

# The exported paths (see the header).
export_paths=(lakefile.lean lake-manifest.json lean-toolchain LICENSE ':(glob)*.lean' Ideil/ IdeilGui/ c/
  generator/lake-manifest.json proofs scripts/c-symbols.txt scripts/dependency-pins.txt)
# The product executables, as Lake names them, and the files they are, under src/.
product_targets=(ideil-gui-product ideil-product ideil-engine ideil-engine-lib ideil-engine-rt)
product_files=(.lake/build/bin/ideil-gui-product .lake/build/bin/ideil-product .lake/build/bin/ideil-engine
  .lake/build/lib/libideil_engine.dylib .lake/build/bin/ideil-engine-rt)
# The program roots whose imports are walked (with every module of proofs/IdeilProofs).
program_roots=(ProductMain Main EngineProductMain EngineTestMain IdeilGui.ProductMain IdeilGui.Main)

# export_tree COMMIT: the tracked files of export_paths into src/ and the plants into plants/.
export_tree() {
  local commit="$1" untracked
  mkdir -p "$S/src" "$S/plants" || return 1
  if [ -n "$commit" ]; then
    cleangit -C "$checkout" ls-tree -r --name-only "$commit" | grep '\.lean$' >"$S/scan/tracked-lean.txt"
    cleangit -C "$checkout" archive --format=tar "$commit" -- "${export_paths[@]}" | tar -x -C "$S/src" \
      || return 1
    cleangit -C "$checkout" archive --format=tar "$commit" -- tests/fixtures/proofs | tar -x -C "$S/plants" \
      || return 1
  else
    # untracked .lean files (ignored ones too), judged once Lake has named the walked names
    cleangit -C "$checkout" ls-files -o -- '*.lean' | grep -v -e '^\.lake/' -e '/\.lake/' \
      >"$S/scan/untracked-lean.txt" || true
    cleangit -C "$checkout" ls-files -- '*.lean' >"$S/scan/tracked-lean.txt"
    (cd "$checkout" && cleangit ls-files -z -- "${export_paths[@]}" | cpio -0pdm "$S/src" 2>"$S/logs/export.err") \
      || { cat "$S/logs/export.err"; return 1; }
    (cd "$checkout" && cleangit ls-files -z -- tests/fixtures/proofs | cpio -0pdm "$S/plants" 2>>"$S/logs/export.err") \
      || { cat "$S/logs/export.err"; return 1; }
  fi
}

# tree_digest: the SHA-256 of the sorted lines `<sha256>  <path>` of every exported file (src/ and
# plants/, before any build), printed.
tree_digest() {
  (cd "$S" && find src plants -type f -not -path '*/.lake/*' -print0 | sort -z | xargs -0 /usr/bin/shasum -a 256) \
    | /usr/bin/shasum -a 256 | cut -d' ' -f1
}

# pins_checked: the exported packages' lakefiles and manifests against the exported
# scripts/dependency-pins.txt: every listed file has its digest and every such file is listed.
pins_checked() {
  local pins="$S/src/scripts/dependency-pins.txt" want f bad=0
  while read -r want f; do
    case "$want" in ''|'#'*) continue ;; esac
    [ "$(cd "$S/src" && sha "$f" 2>/dev/null)" = "$want" ] || { echo "sealed-build: $f is not the file pinned in scripts/dependency-pins.txt"; bad=1; }
  done <"$pins"
  for f in "$S"/src/.lake/packages/*/lakefile.lean "$S"/src/.lake/packages/*/lakefile.toml \
      "$S"/src/.lake/packages/*/lake-manifest.json; do
    [ -e "$f" ] || continue
    f="${f#"$S/src/"}"
    grep -q "  $f\$" "$pins" || { echo "sealed-build: $f is not pinned in scripts/dependency-pins.txt"; bad=1; }
  done
  [ $bad = 0 ]
}

# resolve: Lake's answer for which file each walked module is built from, into scan/map.tsv
# (`module<TAB>path`, `-` when Lake names none), and the source roots into scan/roots.txt.
resolve() {
  local roots=("${program_roots[@]}") m q
  while read -r m; do roots+=("$m"); done < <(cd "$S/src/proofs" && find IdeilProofs -name '*.lean' \
    | sed 's/\.lean$//; s|/|.|g' | sort)
  q=(); for m in "${roots[@]}"; do q+=("+$m:transImports"); done
  (cd "$S/src/proofs" && sealed_env "$lake" query --json "${q[@]}") >"$S/scan/trans.json" 2>"$S/logs/query.log" \
    || { tail -20 "$S/logs/query.log"; return 1; }
  printf '%s\n' "$lsp" | tr ':' '\n' | while read -r r; do
    [ -n "$r" ] || continue
    case "$r/" in "$tc"/*) continue ;; esac
    (cd "$S/src/proofs" && cd "$r" 2>/dev/null && pwd -P)
  done | sort -u >"$S/scan/roots.txt"
  # the walked modules, then each one's file
  /usr/bin/python3 -I -c 'import json, sys
mods = set(sys.argv[2:])
for line in open(sys.argv[1]):
    if line.strip():
        mods.update(json.loads(line))
print("\n".join(sorted(mods)))' "$S/scan/trans.json" "${roots[@]}" >"$S/scan/modules.txt" || return 1
  q=(); while read -r m; do q+=("+$m:lean"); done <"$S/scan/modules.txt"
  (cd "$S/src/proofs" && sealed_env "$lake" query "${q[@]}") >"$S/scan/files.txt" 2>>"$S/logs/query.log" \
    || { tail -20 "$S/logs/query.log"; return 1; }
  paste "$S/scan/modules.txt" "$S/scan/files.txt" >"$S/scan/map.tsv"
  # every other .lean file under a walked top-level name, in the source root Lake builds that name
  # from: Lake's answer for it too (`-` when it names none)
  /usr/bin/python3 -I - "$S/scan/map.tsv" "$S/scan/roots.txt" >"$S/scan/more.txt" <<'PY' || return 1
import os, sys
walked = dict(l.rstrip("\n").split("\t") for l in open(sys.argv[1]) if l.strip())
roots = [r.strip() for r in open(sys.argv[2]) if r.strip()]
owners = set()
for m, f in walked.items():
    rs = [r for r in roots if f.startswith(r + "/")]
    if rs:
        owners.add((max(rs, key=len), m.split(".")[0]))
more = set()
for r, top in owners:
    if os.path.isfile(os.path.join(r, top + ".lean")):
        more.add(top)
    for d, dirs, files in os.walk(os.path.join(r, top)):
        dirs[:] = [x for x in dirs if not x.startswith(".") and os.path.join(d, x) not in roots]
        for f in files:
            if f.endswith(".lean"):
                rel = os.path.relpath(os.path.join(d, f), r)[:-5].split(os.sep)
                if all(rel):
                    more.add(".".join(rel))
print("\n".join(sorted(more - set(walked))))
PY
  if [ -s "$S/scan/more.txt" ]; then
    q=(); while read -r m; do q+=("+$m:lean"); done <"$S/scan/more.txt"
    if (cd "$S/src/proofs" && sealed_env "$lake" query "${q[@]}") >"$S/scan/files2.txt" 2>>"$S/logs/query.log"; then
      paste "$S/scan/more.txt" "$S/scan/files2.txt" >>"$S/scan/map.tsv"
    else  # a module Lake does not know: ask for each one
      while read -r m; do
        f="$(cd "$S/src/proofs" && sealed_env "$lake" query "+$m:lean" 2>/dev/null)" || f=-
        printf '%s\t%s\n' "$m" "${f:--}" >>"$S/scan/map.tsv"
      done <"$S/scan/more.txt"
    fi
  fi
  cat "$S/scan/modules.txt" "$S/scan/more.txt" >"$S/scan/all.txt"
  # a tracked .lean file of the checkout under a walked top-level name (in any letter case) that the
  # sealed build does not copy (a root-level IdeilProofs/ beside proofs/IdeilProofs/): another
  # search path over the checkout would find it
  # and an untracked .lean file of the checkout at its top level, or under a walked top-level name
  # at its top level or in proofs/ (the source roots a search path over the checkout would take)
  touch "$S/scan/untracked-lean.txt"
  /usr/bin/python3 -I - "$S/scan/modules.txt" "$S/scan/tracked-lean.txt" "$S/src" \
      "$S/scan/untracked-lean.txt" <<'PY' || return 1
import os, sys
tops = {m.split(".")[0].lower() for m in open(sys.argv[1]).read().split()}
top = lambda p: p.split("/")[0].removesuffix(".lean").lower()
bad = [f"{p}: a tracked file under a walked name, outside the files the sealed build copies"
       for p in open(sys.argv[2]).read().splitlines()
       if top(p) in tops and not os.path.isfile(os.path.join(sys.argv[3], p))]
for p in open(sys.argv[4]).read().splitlines():
    rel = p.removeprefix("proofs/")
    if "/" not in p or top(p) in tops or top(rel) in tops:
        bad.append(f"{p}: an untracked file where a search path over the checkout finds it "
                   "(the sealed build reads tracked files only)")
for b in bad:
    print("sealed-build: " + b)
sys.exit(1 if bad else 0)
PY
  [ "$(grep -c . "$S/scan/map.tsv")" = "$(grep -c . "$S/scan/all.txt")" ] || return 1
  echo "  $(wc -l <"$S/scan/map.tsv" | tr -d ' ') modules resolved by Lake, $(wc -l <"$S/scan/roots.txt" | tr -d ' ') source roots"
}

# link_check: every path among the link inputs of each product executable (its .rsp) is under src/,
# the toolchain or the SDK; the inputs listed in logs/link-inputs.txt.
link_check() {
  local rsp a p bad=0 sdk
  sdk="$(sealed_env /usr/bin/xcrun --show-sdk-path 2>/dev/null)"; sdk="$(dirname "$sdk")"
  : >"$S/logs/link-inputs.txt"
  for rsp in "$S"/src/.lake/build/bin/ideil-gui-product.rsp "$S"/src/.lake/build/bin/ideil-product.rsp \
      "$S"/src/.lake/build/bin/ideil-engine.rsp "$S"/src/.lake/build/bin/ideil-engine-rt.rsp; do
    [ -f "$rsp" ] || { echo "sealed-build: no link response file $rsp"; bad=1; continue; }
    while IFS= read -r a; do
      a="${a#\"}"; a="${a%\"}"
      case "$a" in -L*|-F*) p="${a#-?}" ;; /*) p="$a" ;; *) continue ;; esac
      [ -n "$p" ] || continue
      echo "$(basename "$rsp" .rsp) $p" >>"$S/logs/link-inputs.txt"
      case "$p" in "$S/src/"*|"$tc"|"$tc/"*|"$sdk/"*) ;;
        *) echo "sealed-build: $(basename "$rsp" .rsp) links $p, outside the sealed directory, the toolchain and the SDK"; bad=1 ;;
      esac
    done < <(tr ' ' '\n' <"$rsp")
  done
  [ $bad = 0 ]
}

# write_seal RESULT: the seal manifest (see the header), its digest printed.
write_seal() {
  local result="$1" f
  {
    echo "ideil-seal 1"
    echo "commit $commit_sha"
    echo "exported $export_kind"
    echo "tree $tree_sum"
    echo "toolchain $(tr -d '[:space:]' <"$S/src/lean-toolchain") $tc $(sha "$tc/bin/lean")"
    echo "cc $(sealed_env /usr/bin/xcrun -f cc 2>/dev/null) $(sealed_env /usr/bin/cc --version 2>/dev/null | head -1)"
    echo "sdk $(sealed_env /usr/bin/xcrun --show-sdk-path 2>/dev/null)"
    echo "checker $checker_sum"
    echo "scan $(grep '^proofs scan:' "$S/logs/scan.log" 2>/dev/null | tail -1)"
    echo "verdict $(grep '^proofs:' "$S/logs/check.log" 2>/dev/null | tail -1)"
    echo "result $result"
    (cd "$S/src" && find .lake/build proofs/.lake/build .lake/packages/*/.lake/build -type f \( -name '*.olean' \
        -o -name '*.olean.*' -o -name '*.ilean' -o -name '*.ir' -o -name '*.c' -o -name '*.o' -o -name '*.o.export' \
        -o -name '*.o.noexport' -o -name '*.a' -o -name '*.dylib' \) -print0 2>/dev/null; \
      printf '%s\0' "${product_files[@]}") | sort -zu | (cd "$S/src" && xargs -0 /usr/bin/shasum -a 256 2>/dev/null) \
      | sed 's/^/file /'
  } >"$S/SEAL"
  sha "$S/SEAL"
}

# build ARGS...: the `build` command (see the header).
build() {
  local root="/tmp/ideil-sealed" commit="" from="" rc t0 t1
  while [ $# -gt 0 ]; do
    case "$1" in
      --root) root="${2:?}"; shift 2 ;; --commit) commit="${2:?}"; shift 2 ;;
      --packages-from) from="${2:?}"; shift 2 ;; *) usage ;;
    esac
  done
  [ -n "$from" ] || from="$checkout"
  mkdir -p "$root" || die "cannot make $root"
  root="$(cd "$root" && pwd -P)"
  case "$root/" in "$checkout"/*) die "the root $root is inside this checkout" ;; esac
  S="$(mktemp -d "$root/seal.XXXXXX")" || die "mktemp"
  S="$(cd "$S" && pwd -P)"
  mkdir -p "$S/home" "$S/tmp" "$S/logs" "$S/scan" "$S/bin" "$S/out" || die "mkdir"
  say "directory $S"
  t0=$(date +%s)
  if [ -n "$commit" ]; then
    commit_sha="$(cleangit -C "$checkout" rev-parse --verify "$commit^{commit}")" || die "no commit $commit"
    export_kind="commit"
  else
    commit_sha="$(cleangit -C "$checkout" rev-parse HEAD)" || die "no HEAD"
    export_kind="worktree"
    [ -z "$(cleangit -C "$checkout" status --porcelain -- "${export_paths[@]}" tests/fixtures/proofs)" ] \
      || export_kind="worktree-modified"
  fi
  export_tree "$commit" || die "the export"
  tree_sum="$(tree_digest)"
  say "exported $export_kind at $commit_sha (tree $tree_sum)"
  tc="$(toolchain_dir "$S/src/lean-toolchain")" || die "the toolchain $(cat "$S/src/lean-toolchain") is not installed"
  [ "$(tr -d '[:space:]' <"$S/src/proofs/lean-toolchain")" = "$(tr -d '[:space:]' <"$S/src/lean-toolchain")" ] \
    || die "proofs/lean-toolchain differs from lean-toolchain"
  lake="$tc/bin/lake"
  say "toolchain $tc"
  materialize "$S/src/lake-manifest.json" "$S/src/.lake/packages" "$from/.lake/packages" \
    || die "the packages"
  pins_checked || die "dependencies"
  say "dependencies: their lakefiles and manifests as pinned"
  # 2. the checker, before anything of IDEiL is built
  run checker proofs "$lake" -R build --wfail ideil-proofs-check || die "checker"
  cp "$S/src/proofs/.lake/build/bin/ideil-proofs-check" "$S/bin/ideil-proofs-check" && chmod 500 "$S/bin/ideil-proofs-check" \
    || die "checker copy"
  checker_sum="$(sha "$S/bin/ideil-proofs-check")"
  /usr/bin/nm -gjU "$tc/lib/lean/libleanshared.dylib" >"$S/scan/runtime-symbols.txt" || die "the runtime's symbols"
  lp="$(cd "$S/src/proofs" && sealed_env "$lake" env printenv LEAN_PATH)" || die "LEAN_PATH"
  lsp="$(cd "$S/src/proofs" && sealed_env "$lake" env printenv LEAN_SRC_PATH)" || die "LEAN_SRC_PATH"
  # 3. Lake's source files, and the scan, before anything of IDEiL is built
  echo "-- resolve"
  resolve || die "Lake's source files"
  echo "-- scan"
  t1=$(date +%s)
  check --scan --lake-files "$S/scan/map.tsv" --source-roots "$S/scan/roots.txt" "${program_roots[@]}" \
    $(cd "$S/src/proofs" && find IdeilProofs -name '*.lean' | sed 's/\.lean$//; s|/|.|g' | sort) \
    >"$S/logs/scan.log" 2>&1; rc=$?
  tail -n 4 "$S/logs/scan.log"
  echo "   ($(( $(date +%s) - t1 )) s)"
  if [ $rc != 0 ]; then write_seal FAIL >/dev/null; chmod -R a-w "$S"; die "scan; see $S/logs/scan.log"; fi
  # 4. the build
  t1=$(date +%s)
  run build proofs "$lake" build --wfail IdeilProofs || die "build"
  run programs proofs "$lake" build --wfail +IdeilGui.ProductMain +IdeilGui.Main +ProductMain +Main \
    +EngineProductMain +EngineTestMain || die "programs"
  run product . "$lake" build --wfail "${product_targets[@]}" || die "product"
  echo "   (build $(( $(date +%s) - t1 )) s)"
  link_check || die "link inputs"
  say "link inputs: every path under the sealed directory, the toolchain or the SDK"
  # 5. the verdict
  echo "-- check"
  t1=$(date +%s)
  check --out "$S/out" >"$S/logs/check.log" 2>&1; rc=$?
  tail -n 4 "$S/logs/check.log"
  echo "   ($(( $(date +%s) - t1 )) s)"
  local result=PASS; [ $rc = 0 ] || result=FAIL
  # 6. the seal
  local digest; digest="$(write_seal "$result")"
  chmod -R a-w "$S"
  say "seal: $(grep -c '^file ' "$S/SEAL") files; $(( $(date +%s) - t0 )) s in all"
  [ "$result" = PASS ] || die "verdict; see $S/logs/check.log; directory $S"
  say "SEALED $S $digest"
}

# sealed_ok SEALED FILE: fails, saying why, unless FILE (under SEALED/src) has the digest that
# SEALED's manifest lists for it.
sealed_ok() {
  local want
  want="$(awk -v f="$2" '$1 == "file" && $3 == f { print $2 }' "$1/SEAL")"
  [ -n "$want" ] || { echo "sealed-build: $2 is not in the seal manifest"; return 1; }
  [ "$(sha "$1/src/$2" 2>/dev/null)" = "$want" ] \
    || { echo "sealed-build: $2 does not have the digest the seal manifest lists"; return 1; }
}

# verify SEALED --commit SHA [--digest D] [FILE...]: see the header.
verify() {
  local s="${1:-}" want="" digest="" f bad=0 modified=0; shift || usage
  [ -d "$s" ] && [ -f "$s/SEAL" ] || { echo "sealed-build: no seal manifest in '$s'"; return 1; }
  local files=()
  while [ $# -gt 0 ]; do
    case "$1" in --commit) want="${2:?}"; shift 2 ;; --digest) digest="${2:?}"; shift 2 ;;
      --allow-modified) modified=1; shift ;; *) files+=("$1"); shift ;; esac
  done
  [ -n "$want" ] || usage
  if [ -n "$digest" ] && [ "$(sha "$s/SEAL")" != "$digest" ]; then
    echo "sealed-build: the seal manifest of $s is not the one the sealed build wrote"; return 1
  fi
  grep -qx 'ideil-seal 1' "$s/SEAL" && grep -qx 'result PASS' "$s/SEAL" \
    || { echo "sealed-build: the seal manifest of $s does not say PASS"; return 1; }
  grep -qx "commit $want" "$s/SEAL" || { echo "sealed-build: $s was not sealed at the commit $want"; return 1; }
  grep -qx 'exported commit' "$s/SEAL" || grep -qx 'exported worktree' "$s/SEAL" || [ $modified = 1 ] \
    || { echo "sealed-build: $s was sealed from modified files, not from the commit"; return 1; }
  for f in ${files[@]+"${files[@]}"}; do
    if ! sealed_ok "$s" "$f"; then bad=1; continue; fi
    case "$f" in .lake/build/bin/*)
      local a
      [ -f "$s/src/$f.rsp" ] || { echo "sealed-build: no link response file for $f"; bad=1; continue; }
      while IFS= read -r a; do
        a="${a#\"}"; a="${a%\"}"
        case "$a" in "$s/src/"*) sealed_ok "$s" "${a#"$s/src/"}" || bad=1 ;; esac
      done < <(tr ' ' '\n' <"$s/src/$f.rsp")
      ;;
    esac
  done
  [ $bad = 0 ] || return 1
  echo "sealed-build: VERIFIED $s (commit $want, ${#files[@]} files and their link inputs)"
}

# adopt SEALED: sets S, tc, lake, lp, lsp and checker_sum from a sealed directory (its manifest).
adopt() {
  S="$(cd "${1:?}" && pwd -P)" || return 1
  [ -f "$S/SEAL" ] || { echo "sealed-build: no seal manifest in $S"; return 1; }
  tc="$(awk '$1 == "toolchain" { print $3 }' "$S/SEAL")"; lake="$tc/bin/lake"
  checker_sum="$(awk '$1 == "checker" { print $2 }' "$S/SEAL")"
}

# selftest SEALED: the check's self-test in a copy of SEALED (`plants.XXXXXX` beside it, removed at
# the end): the tracked plants copied in, `ProofsPlanted` built there (its metaprograms run in the
# copy, never in SEALED), and the checker's copy (its sealed digest checked) run with --selftest.
selftest() {
  adopt "$1" || return 1
  local P rc
  P="$(mktemp -d "$(dirname "$S")/plants.XXXXXX")" || return 1
  cp -c -R "$S/src" "$P/src" && chmod -R u+w "$P/src" && cp -R "$S/plants/tests" "$P/src/" || return 1
  mkdir -p "$P/home" "$P/tmp" "$P/logs"
  sed "s|$S/src/|$P/src/|" "$S/scan/map.tsv" >"$P/map.tsv"
  local S_sealed="$S"; S="$P"; checker_sum="$(awk '$1 == "checker" { print $2 }' "$S_sealed/SEAL")"
  lp="$(cd "$S/src/proofs" && sealed_env "$lake" env printenv LEAN_PATH)" || return 1
  lsp="$(cd "$S/src/proofs" && sealed_env "$lake" env printenv LEAN_SRC_PATH)" || return 1
  # the planted faults carry a `sorry` on purpose: built without --wfail
  run planted proofs "$lake" build ProofsPlanted || { S="$S_sealed"; return 1; }
  # the toolchain's compiler panics (and goes on: a panic does not stop `lean`) when it writes
  # ProofsPlanted.UnsafeRec and ProofsPlanted.UnsafeRecForms, whose metaprograms add a
  # `_unsafe_rec` past the elaborator, so the compiler's tables lack its entries (an assertion of
  # the compiler's export, `getImpureDeclIndices`, when `lean` writes the module); a panic in any
  # other plant fails the self-test
  local panics
  panics="$(awk '/Built ProofsPlanted/ { m = $4 } /^PANIC/ { print m }' "$S/logs/planted.log" | sort | uniq -c)"
  if [ -n "$panics" ]; then
    echo "   the compiler's panics while the plants were written: $(echo $panics)"
    if echo "$panics" | grep -qvE ' ProofsPlanted\.UnsafeRec(Forms)?$'; then
      echo "sealed-build: a plant other than ProofsPlanted.UnsafeRec and UnsafeRecForms made the compiler panic"
      S="$S_sealed"; return 1
    fi
  fi
  mkdir -p "$S/bin" "$S/scan" && cp "$S_sealed/bin/ideil-proofs-check" "$S/bin/" && cp "$S_sealed/scan/runtime-symbols.txt" "$S/scan/"
  echo "-- selftest"
  check --selftest --lake-files "$P/map.tsv" >"$S/logs/selftest.log" 2>&1; rc=$?
  if [ $rc = 0 ]; then tail -n 8 "$S/logs/selftest.log"; else grep -v '^ok  ' "$S/logs/selftest.log" | tail -n 40; fi
  # the second checker on the plants: Clean accepted, SkipKernel rejected (the copy's engine is
  # the sealed one: its digest checked)
  if [ $rc = 0 ]; then
    [ "$(sha "$S/src/.lake/build/bin/ideil-engine")" = "$(awk '$1 == "file" && $3 == ".lake/build/bin/ideil-engine" { print $2 }' "$S_sealed/SEAL")" ] \
      || { echo "sealed-build: the copy's ideil-engine is not the sealed one"; rc=1; }
  fi
  if [ $rc = 0 ]; then
    echo "-- recheck-clean"
    recheck_here recheck-clean ProofsPlanted.Clean || rc=1
  fi
  if [ $rc = 0 ]; then
    echo "-- recheck-refuses"
    local out; out="$(recheck_here recheck-refuses ProofsPlanted.SkipKernel)"; local r=$?
    echo "$out"
    case "$out" in *"con-leche: rejected: "*) [ $r = 1 ] || rc=1 ;; *) rc=1 ;; esac
    [ $rc = 0 ] || echo "sealed-build: ProofsPlanted.SkipKernel was not rejected (exit $r)"
  fi
  S="$S_sealed"
  [ $rc = 0 ] && chmod -R u+w "$P" && rm -rf "$P"
  return $rc
}

# recheck SEALED NAME MODULE...: the constants MODULE... declare (the checker's --names), exported
# with the toolchain's leanexport from SEALED's .olean files and judged by SEALED's ideil-engine
# (`--check-export`, con-leche under the editor's rule), with a scratch HOME; the verdict line
# printed; the engine's status returned (0 accepted, 1 rejected; 9 no export).
recheck() { adopt "$1" || return 1; shift; recheck_here "$@"; }
# recheck_here NAME MODULE...: `recheck` in the directory S already set.
recheck_here() {
  local name="$1" W rc; shift
  W="$(mktemp -d "$(dirname "$S")/recheck.XXXXXX")" || return 9
  lp="$(cd "$S/src/proofs" && env -i HOME="$W" PATH=/usr/bin:/bin "$lake" env printenv LEAN_PATH)" || return 9
  checker_ok || { echo "sealed-build: the checker's copy is not the sealed one"; return 9; }
  (cd "$S/src/proofs" && env -i HOME="$W" TMPDIR="$W/" PATH=/usr/bin:/bin LEAN_SYSROOT="$tc" \
    LEAN_PATH="$lp" "$S/bin/ideil-proofs-check" --names "$@") >"$W/names" 2>"$W/names.err" \
    || { cat "$W/names.err"; rm -rf "$W"; return 9; }
  # shellcheck disable=SC2046
  (cd "$S/src/proofs" && env -i HOME="$W" TMPDIR="$W/" PATH=/usr/bin:/bin LEAN_SYSROOT="$tc" LEAN_PATH="$lp" \
    "$tc/bin/leanexport" "$@" -- $(cat "$W/names")) >"$W/export.ndjson" 2>"$W/export.err" \
    || { tail -n 20 "$W/export.err"; rm -rf "$W"; return 9; }
  if grep -q PANIC "$W/export.err"; then head -n 5 "$W/export.err"; rm -rf "$W"; return 9; fi
  # the engine finds con-leche in the toolchain that its own lean-toolchain names, on PATH
  env -i HOME="$W" TMPDIR="$W/" PATH="$tc/bin:/usr/bin:/bin" IDEIL_CONFIG=off \
    "$S/src/.lake/build/bin/ideil-engine" --check-export "$W/export.ndjson" "$W/names" >"$W/verdict" 2>&1
  rc=$?
  echo "$name: $(head -1 "$W/verdict")"
  rm -rf "$W"
  return $rc
}

# main ARGS...: the command (see the header). The script is one function called at its end, so
# bash has read all of it before any step runs.
main() {
  case "${1:-}" in
    build) shift; build "$@" ;;
    selftest) shift; [ $# = 1 ] || usage; selftest "$1" ;;
    recheck) shift; [ $# -ge 3 ] || usage; recheck "$@" ;;
    verify) shift; verify "$@" ;;
    packages) shift; [ $# = 3 ] || usage; materialize "$1" "$2" "$3" ;;
    *) usage ;;
  esac
}

main "$@"
exit
