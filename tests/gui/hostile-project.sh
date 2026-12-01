#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# A hostile project for the trust audit (tests/gui/app-flows.sh flow `hostile`): everything a downloaded folder
# could carry to make IDEiL run its code or read outside it, each part writing a marker or leaving a trace when it
# acts. Usage: bash tests/gui/hostile-project.sh <dir> (an empty folder under /tmp). It writes:
#   <dir>/proj       the project: a lakefile whose elaboration, `script` and `post_update` write markers; a Lean
#                    file whose `#eval`, `run_cmd` and `initialize` write markers; a nested `lean-toolchain` naming a
#                    toolchain that does not exist, with a Lean file beside it whose `#eval` writes a marker; a git repository whose configuration names a monitor, filter
#                    drivers, a text converter and a hooks folder, each writing a marker; a leanblueprint folder whose
#                    TeX files `\input` paths outside it and link out of it; a Markdown file whose formulas use those
#                    macros; a PILean figure whose `manifest.json` links to a FIFO outside; a figure in a linked folder
#                    outside with a `manifest.json` beside it there; links out of the tree (a
#                    source, a folder, a package, the build's library folder, the `.gitignore`); files named like
#                    options;
#   <dir>/outside    what the links and inputs reach: regular files whose access time is set to 2020, so a read moves
#                    it, and FIFOs, each with a waiting writer that records any open in <dir>/opened/;
#   <dir>/manifest.json  a regular manifest above the project (a lookup that leaves the folder would read it);
#   <dir>/marks      where every marker lands (empty when nothing ran);
#   <dir>/src        copies of the files the flows open (the runner copies them into the project);
#   <dir>/watch.pids the FIFO writers' pids (the runner stops them).
# Markers are written only under <dir>. Requires git; runs nothing of the project. Exit status 0, or 1 when a part
# could not be made.
# Shell, not Lean: it lays out files, links, FIFOs and a git repository for a GUI flow, before any build.
set -u
w="${1:?usage: hostile-project.sh <dir>}"
case "$w" in /tmp/*|/private/tmp/*) ;; *) echo "hostile-project: <dir> must be under /tmp" >&2; exit 1 ;; esac
w="$(cd "$w" && pwd -P)" || exit 1
p="$w/proj"; o="$w/outside"; m="$w/marks"
mkdir -p "$p" "$o" "$m" "$w/src" "$w/opened" "$o/lib" "$o/pkg/.lake/build/lib/lean" "$o/dir" || exit 1

# --- the Lake project
cat > "$p/lakefile.lean" <<EOF
import Lake
open Lake DSL

#eval (IO.FS.writeFile "$m/lakefile" "elaborated" : IO Unit)

package hostile

lean_lib Marker

post_update pkg do
  IO.FS.writeFile "$m/post_update" "x"

script hostile do
  IO.FS.writeFile "$m/script" "x"
  return 0
EOF
printf 'leanprover/lean4:v4.36.0\n' > "$p/lean-toolchain"
mkdir -p "$p/sub" && printf 'leanprover/lean4:v4.34.9-hostile\n' > "$p/sub/lean-toolchain"
# a file under the nested toolchain: opening it takes the other-toolchain path (the toolchain named does not exist)
printf '#eval (IO.FS.writeFile "%s/sub" "x" : IO Unit)\ndef inSub : Nat := 1\n' "$m" > "$p/sub/Sub.lean"
cat > "$w/src/Marker.lean" <<EOF
import Lean
open Lean Elab Command

initialize (IO.FS.writeFile "$m/initialize" "x" : IO Unit)

run_cmd liftTermElabM do IO.FS.writeFile "$m/run_cmd" "x"

#eval (do IO.FS.writeFile "$m/engine" "x"; pure "marker written" : IO String)

/-- A declaration Go to Symbol finds. -/
def hostileSymbol : Nat := 1
EOF
printf '# Hostile\n\nA project whose code writes markers when it runs.\n\nThe reals $\\R$ and $\\Secret$ here.\n' > "$w/src/README.md"
cp "$w/src/Marker.lean" "$w/src/README.md" "$p/" || exit 1
cp "$w/src/README.md" "$w/src/Notes.md"
# files named like options
printf -- '-- a file named like an option\n' > "$p/--help.lean"
printf 'x\n' > "$p/-rf.md"
printf 'x\n' > "$p/-c core.fsmonitor=x.lean"

# --- outside: regular files read only if something leaves the folder (atime set back), FIFOs that record opens
printf '\\newcommand{\\Secret}{s}\n' > "$o/secret.tex"
printf 'tex_prelude r#"\\newcommand{\\LeanSecret}{s}"#\ndef outsideSymbol : Nat := 1\n' > "$o/Secret.lean"
printf '{}\n' > "$o/lib/Far.ilean"
printf '{}\n' > "$o/pkg/.lake/build/lib/lean/Evil.ilean"
printf '*.lean\n' > "$o/rules"
printf 'outside\n' > "$o/dir/inside-a-linked-folder.md"
printf '{"files":[]}\n' > "$w/manifest.json"
for f in "$o/secret.tex" "$o/Secret.lean" "$o/lib/Far.ilean" "$o/pkg/.lake/build/lib/lean/Evil.ilean" "$o/rules" \
    "$o/dir/inside-a-linked-folder.md" "$w/manifest.json"; do
  touch -a -t 202001010000 "$f" || exit 1
done
: > "$w/watch.pids"
# fifo <path> <name>: a FIFO at <path> whose writer records `opened/<name>` when anything opens it for reading
fifo() {
  mkfifo "$1" || return 1
  ( exec 3>"$1"; echo opened > "$w/opened/$2" ) </dev/null >/dev/null 2>&1 &
  echo $! >> "$w/watch.pids"
}
fifo "$o/fifo.tex" tex || exit 1
fifo "$o/fifo-manifest" manifest || exit 1
fifo "$o/dir/fifo.lean" dirfifo || exit 1

# --- the blueprint: inputs outside, links out
mkdir -p "$p/blueprint/src/macros"
cat > "$p/blueprint/src/web.tex" <<EOF
\\documentclass{report}
\\usepackage{blueprint}
\\input{macros/common}
\\input{link}
\\input{$o/secret}
\\input{../../../outside/secret}
\\begin{document}
\\end{document}
EOF
printf '\\let\\oldmathbb\\mathbb\n\\let\\mathbb\\oldmathbb\n\\newcommand{\\R}{\\mathbb{R}}\n' > "$p/blueprint/src/print.tex"
ln -s "$o/secret.tex" "$p/blueprint/src/macros/common.tex"
ln -s "$o/fifo.tex" "$p/blueprint/src/link.tex"

# --- a figure whose manifest is a link to a FIFO outside
mkdir -p "$p/fig"
cp "$(dirname "$0")/../fixtures/pilean/Example/Figures/Example.divisorGraph.png" "$p/fig/" || exit 1
ln -s "$o/fifo-manifest" "$p/fig/manifest.json"
# --- a figure in a folder outside reached through a link, with a regular manifest beside it there
mkdir -p "$o/figs"
cp "$(dirname "$0")/../fixtures/pilean/Example/Figures/Example.divisorGraph.png" "$o/figs/linked-figure.png" || exit 1
printf '{"format":"pilean-manifest-1","files":[]}\n' > "$o/figs/manifest.json"
touch -a -t 202001010000 "$o/figs/manifest.json" || exit 1
ln -s "$o/figs" "$p/figlink"

# --- links out of the tree
ln -s "$o/Secret.lean" "$p/Outside.lean"
ln -s "$o/dir" "$p/docs"
mkdir -p "$p/.lake/packages" "$p/.lake/build/lib"
ln -s "$o/pkg" "$p/.lake/packages/evil"
ln -s "$o/lib" "$p/.lake/build/lib/lean"

# --- git: the repository's own configuration names programs; each writes a marker
for s in fsmonitor clean smudge process textconv hook; do
  printf '#!/bin/sh\necho "$*" >> "%s/%s"\ncat\n' "$m" "$s" > "$w/$s.sh"; chmod +x "$w/$s.sh"
done
# g <args...>: git in the project, without the user's or the system's configuration
g() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$p" "$@"; }
mkdir -p "$w/hooks"
for h in pre-commit post-checkout post-index-change fsmonitor-watchman reference-transaction post-merge; do
  printf '#!/bin/sh\necho %s >> "%s/hook"\n' "$h" "$m" > "$w/hooks/$h"; chmod +x "$w/hooks/$h"
done
printf '* filter=evil diff=evil\n' > "$p/.gitattributes"
{ g -c init.defaultBranch=main init -q && g add -A . && g -c user.name=t -c user.email=t@example.invalid commit -qm one \
  && g config core.fsmonitor "$w/fsmonitor.sh" && g config filter.evil.clean "$w/clean.sh" \
  && g config filter.evil.smudge "$w/smudge.sh" && g config filter.evil.process "$w/process.sh" \
  && g config diff.evil.textconv "$w/textconv.sh" && g config core.hooksPath "$w/hooks"; } >/dev/null 2>&1 || exit 1
# the links and the ignore file after the commit (git stores links; the .gitignore links out)
ln -s "$o/rules" "$p/.gitignore"
# the commit itself ran the clean filter and the hooks: the markers start empty
rm -f "$m"/*
exit 0
