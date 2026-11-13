/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BookLinks

/-!
# `ideil-book-links`: Open in Scratchpad links in a built book

`lake exe ideil-book-links <site>` (run in `manual/` by `scripts/books-build.sh`) rewrites every
`.html` file under `<site>` with `Ideil.Project.BookLinks.addScratchLinks`: a link after each Lean
code block that puts the block's code into IDEiL's Scratchpad. It prints the number of pages and
links; a page already rewritten is left alone, so a second run adds nothing. Exit status 0, or 1
when `<site>` is not a directory or a page cannot be written.
-/

open Ideil.Project.BookLinks

/-- Rewrite the pages under `args[0]`. -/
def main (args : List String) : IO UInt32 := do
  let [dir] := args
    | IO.eprintln "usage: ideil-book-links <site directory>"; return 1
  let site : System.FilePath := dir
  unless ← site.isDir do
    IO.eprintln s!"ideil-book-links: {dir} is not a directory"; return 1
  let files ← site.walkDir
  let mut pages := 0
  let mut links := 0
  for f in files do
    if f.extension != some "html" then continue
    let (page, n) := addScratchLinks (← IO.FS.readFile f)
    if n > 0 then
      try IO.FS.writeFile f page
      catch e => IO.eprintln s!"ideil-book-links: {f}: {e}"; return 1
      pages := pages + 1
      links := links + n
  IO.println s!"ideil-book-links: {links} links on {pages} pages"
  return 0
