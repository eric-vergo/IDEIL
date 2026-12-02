/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Url
import Ideil.UI.Scratch

/-!
# Open in Scratchpad links for the bundled books

The books that IDEiL bundles (Theorem Proving in Lean, the Lean Language Reference) are Verso
sites built by `scripts/books-build.sh`. After a book is generated, `addScratchLinks` rewrites
each page. Each Lean example gets a small link `lean:scratch/<its code, percent-encoded>`,
labeled "Open in Scratchpad", immediately after it. A Lean example is one of these:

* `<code class="hl lean block" …>`, the highlighted block of Verso;
* a run of such blocks, with only white space, outputs and hidden setup lines between them (see
  `addScratchLinks`).

In the web tab of IDEiL, a press on the link puts the code into the input of the Scratchpad
(`RunWebJump.parse?`, `Jump.scratch`). Nothing runs until Enter. The links are hidden outside
IDEiL. The style of the page shows them only under `<html data-lean-links>`, and the web view of
IDEiL sets this on each page that it shows.

The code of a block is its text after these changes:

* the tags are dropped;
* Verso puts some parts that are not code inside a block. These are not included
  (`hiddenClasses`: the hover boxes with the messages of an example, the tactic states);
* the character references are decoded.

A block whose code is empty or longer than `Scratch.linkMaxBytes` gets no link. If a page is
rewritten two times, the second time changes nothing (a page that already has the style is
returned as it is).

The scan works on the UTF-8 bytes of the page. Each delimiter that it looks for is ASCII, so a
match never splits a character. The scan is pure. The executable `ideil-book-links`
(`manual/BookLinks.lean`) walks a site and applies the scan to each page.
-/

namespace Ideil.Project.BookLinks

open Ideil.Core Ideil.UI

/-- The start of a Verso Lean code block, up to its class. -/
def blockOpen : String := "<code class=\"hl lean block\""

/-- The class of the element that holds a link (and marks a page as rewritten). -/
def linkClass : String := "ideil-scratch-link"

/-- The link's label. -/
def linkLabel : String := "Open in Scratchpad"

/-- The style element added to the head of a page. The links show only in the web view of IDEiL,
which sets `data-lean-links` on the root element of the page. They are right-aligned and small
under their block. -/
def style : String :=
  s!"<style>.{linkClass}\{display:none}html[data-lean-links] .{linkClass}\{display:block;" ++
  "text-align:right;font-size:0.8em;margin:0.15em 0 0.6em}</style>"

/-- The element after a block whose code is `code`. -/
def linkHtml (code : String) : String :=
  s!"<div class=\"{linkClass}\"><a href=\"{Scratch.linkPrefix}{Url.percentEncode code}\" " ++
  s!"title=\"Put this code into IDEiL's Scratchpad\">{linkLabel}</a></div>"

/-- True if `b` holds the ASCII text `pat` at byte `i`. -/
def bytesAt (b : ByteArray) (i : Nat) (pat : String) : Bool := Id.run do
  let p := pat.toUTF8
  if i + p.size > b.size then return false
  for j in [0:p.size] do
    if b[i + j]! != p[j]! then return false
  return true

/-- The first byte index `≥ i` where `pat` starts, if any. -/
def findFrom (b : ByteArray) (i : Nat) (pat : String) : Option Nat := Id.run do
  let first := pat.toUTF8[0]!
  let mut k := i
  while k < b.size do
    if b[k]! == first && bytesAt b k pat then return some k
    k := k + 1
  return none

/-- The index immediately after the `>` that ends the tag that starts at `i` (the end of `b` if
there is none). An attribute value in quotes can hold `>`. -/
def tagEnd (b : ByteArray) (i : Nat) : Nat := Id.run do
  let mut k := i
  let mut quote : Option UInt8 := none
  while k < b.size do
    let c := b[k]!
    match quote with
    | some q => if c == q then quote := none
    | none =>
      if c == 34 || c == 39 then quote := some c  -- `"` or `'`
      else if c == 62 then return k + 1  -- `>`
    k := k + 1
  return b.size

/-- True if the tag that starts at `i` is an opening tag of element `name` (`<name` followed by a
space, `>` or `/`). -/
def opens (b : ByteArray) (i : Nat) (name : String) : Bool :=
  bytesAt b i ("<" ++ name) &&
    match b[i + 1 + name.utf8ByteSize]? with
    | some c => c == 32 || c == 62 || c == 47 || c == 9 || c == 10
    | none => false

/-- The index immediately after the end tag `</name>` that closes the element whose opening tag ends
at `i`. It counts nested elements of the same name. The result is the end of `b` if the element is
not closed. -/
def closeOf (b : ByteArray) (i : Nat) (name : String) : Nat := Id.run do
  let mut k := i
  let mut depth := 1
  let close := "</" ++ name
  while k < b.size do
    if b[k]! == 60 then  -- `<`
      if bytesAt b k close then
        depth := depth - 1
        let e := tagEnd b k
        if depth == 0 then return e
        k := e
      else if opens b k name then
        depth := depth + 1
        k := tagEnd b k
      else k := tagEnd b k
    else k := k + 1
  return b.size

/-- The character that a reference names (`lt`, `#60`, `#x3C`, …). The result is `none` when the
reference is unknown. -/
def entity (name : String) : Option Char :=
  match name with
  | "lt" => some '<' | "gt" => some '>' | "amp" => some '&' | "quot" => some '"'
  | "apos" => some '\'' | "nbsp" => some ' '
  | _ =>
    if name.startsWith "#x" || name.startsWith "#X" then
      ((name.drop 2).toString.toList.foldlM (fun acc c => (Hex.hexVal? c).map (acc * 16 + ·)) 0
        |>.filter (fun _ => name.length > 2)).bind fun n =>
        if n.isValidChar then some (Char.ofNat n) else none
    else if name.startsWith "#" then
      ((name.drop 1).toString.toNat?).bind fun n =>
        if n.isValidChar then some (Char.ofNat n) else none
    else none

/-- `s` with its character references decoded (an unknown or unterminated one is kept as it
is). -/
def decodeEntities (s : String) : String := Id.run do
  let parts := s.splitOn "&"
  let mut out := parts.headD ""
  for p in parts.drop 1 do
    match p.splitOn ";" with
    | name :: rest@(_ :: _) =>
      match (if name.length ≤ 10 then entity name else none) with
      | some c => out := out.push c ++ ";".intercalate rest
      | none => out := out ++ "&" ++ p
    | _ => out := out ++ "&" ++ p
  return out

/-- The classes of the elements that Verso puts inside a code block that are not code. These are
the hover boxes with the messages of an example, and the tactic states shown when a user clicks a
tactic. -/
def hiddenClasses : List String := ["hover-container", "hover-info", "tactic-state"]

/-- The classes in the `class` attribute of the tag `tag` (its whole text, `<` to `>`). -/
def classes (tag : String) : List String :=
  match tag.splitOn " class=\"" with
  | _ :: rest :: _ => (((rest.splitOn "\"").headD "").splitOn " ").filter (!·.isEmpty)
  | _ => []

/-- The code of a block: the text of the bytes `[i, j)` of `b` (the content of the block) after
these changes. The tags are dropped, the `span`s of a class in `hiddenClasses` are not included, and
the references are decoded. -/
def blockCode (b : ByteArray) (i j : Nat) : String := Id.run do
  let mut out : ByteArray := .empty
  let mut k := i
  while k < j do
    if b[k]! == 60 then  -- `<`
      let e := tagEnd b k
      let tag := String.fromUTF8? (b.extract k e) |>.getD ""
      if opens b k "span" && (classes tag).any hiddenClasses.contains then
        k := closeOf b e "span"
      else k := e
    else
      out := out.push b[k]!
      k := k + 1
  return decodeEntities ((String.fromUTF8? out).getD "")

/-- The first index `≥ i` of `b` that is not ASCII white space. -/
def skipSpace (b : ByteArray) (i : Nat) : Nat := Id.run do
  let mut k := i
  while k < b.size && (b[k]! == 32 || b[k]! == 10 || b[k]! == 13 || b[k]! == 9) do k := k + 1
  return k

/-- The start of the block in which Verso shows the output of a command, after the code block of
the command. -/
def outputOpen : String := "<pre class=\"hl lean lean-output"

/-- The start of a division that a book hides (the setup lines of an example, such as `namespace`).
-/
def hiddenOpen : String := "<div class=\"hidden\">"

/-- True if `c` is ASCII white space. -/
def isSpace (c : UInt8) : Bool := c == 32 || c == 10 || c == 13 || c == 9

/-- True if the code block that starts at `i` is the first thing in a hidden division (`hiddenOpen`
and white space immediately before it). -/
def inHidden (b : ByteArray) (i : Nat) : Bool := Id.run do
  let mut j := i
  while j > 0 && isSpace b[j - 1]! do j := j - 1
  let n := hiddenOpen.utf8ByteSize
  return j ≥ n && bytesAt b (j - n) hiddenOpen

/-- Starts at `i`, immediately after a code block of an example with `depth` hidden divisions open.
It skips white space, output blocks (`outputOpen`) and closing tags of the open hidden divisions.
When `enter` is true, it also skips the starts of new hidden divisions. The result is the index
that the skip reached, and the hidden divisions that are still open. -/
def skipBetween (b : ByteArray) (i depth : Nat) (enter : Bool) : Nat × Nat := Id.run do
  let mut k := skipSpace b i
  let mut d := depth
  repeat
    if bytesAt b k outputOpen then k := skipSpace b (closeOf b (tagEnd b k) "pre")
    else if enter && bytesAt b k hiddenOpen then
      d := d + 1
      k := skipSpace b (tagEnd b k)
    else if d > 0 && bytesAt b k "</div>" then
      d := d - 1
      k := skipSpace b (k + 6)
    else break
  return (k, d)

/-- Page `html` with an "Open in Scratchpad" link after each Lean example, and the style of the
links before `</head>`. The result also has the number of links added.

An example is a run of Lean code blocks with only these things between them:

* white space;
* the blocks with their output (`outputOpen`);
* the edges of hidden divisions (`hiddenOpen`, the setup lines of an example).

This is because a book can write each command as its own block. The link of an example carries
the code of all its blocks, hidden blocks included, joined by newlines. The link comes after the
last block, its outputs and the hidden divisions that it closes. A page without code blocks, or a
page that is already rewritten, comes back unchanged with `0`. -/
def addScratchLinks (html : String) : String × Nat := Id.run do
  if (html.splitOn linkClass).length > 1 then return (html, 0)
  let b := html.toUTF8
  let mut out : ByteArray := .empty
  let mut k := 0
  let mut n := 0
  let mut run : Array String := #[]  -- the code of the blocks of the current example
  let mut depth := 0  -- hidden divisions open in the current example
  repeat
    match findFrom b k blockOpen with
    | none => break
    | some i =>
      if run.isEmpty && depth == 0 && inHidden b i then depth := 1
      let openEnd := tagEnd b i
      let e := closeOf b openEnd "code"
      out := out ++ b.extract k e
      k := e
      -- the content ends where the block's own end tag starts
      let contentEnd := if e ≥ openEnd + 7 then e - 7 else openEnd
      let code := (blockCode b openEnd contentEnd).trimAsciiEnd.toString
      if !code.trimAscii.isEmpty then run := run.push code
      -- another block next: the same example, the link comes after it
      let (next, d) := skipBetween b e depth true
      if bytesAt b next blockOpen then
        depth := d
        continue
      let (stop, _) := skipBetween b e depth false
      out := out ++ b.extract k stop
      k := stop
      let all := "\n".intercalate run.toList
      run := #[]
      depth := 0
      if !all.trimAscii.isEmpty && all.utf8ByteSize ≤ Scratch.linkMaxBytes then
        out := out ++ (linkHtml all).toUTF8
        n := n + 1
  out := out ++ b.extract k b.size
  if n == 0 then return (html, 0)
  let page := (String.fromUTF8? out).getD html
  match page.splitOn "</head>" with
  | head :: rest@(_ :: _) => return (head ++ style ++ "</head>" ++ "</head>".intercalate rest, n)
  | _ => return (style ++ page, n)

end Ideil.Project.BookLinks
