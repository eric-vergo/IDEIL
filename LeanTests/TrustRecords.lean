/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Trust
import Ideil.Term.Ansi
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Trust records say what the user agreed to; git's trust subject is the folder git reads; titles

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`; `IDEIL_TRUST_RECORDS_ONLY=1` runs these
with the
other modules of the same fixes).

1. **The trust store's line format** (`Ideil.UI.TrustStore`): recording a path either records
   exactly that path or records nothing; it never records another folder. A path with a line
   break, a control character or a blank at an edge is refused (it could not be read back as
   itself); the root `/` is recorded as `/` and read back as the record that covers every path, as
   a hand-written `/` line is. A property over generated paths (line breaks, blanks, `#`,
   slashes, controls) and existing records: every record after an `add` was there before or is the
   added path itself.
2. **Git's trust subject** (`Ideil.Project.Trust.gitSubject`): for a folder reached through a
   symbolic link, the repository git itself finds from the physical folder (its real parents),
   not a lexical parent of the link's path; for a folder 70 levels below the repository's top,
   that top.
3. **The prompt says what a folder's trust covers** (`TrustPrompt.body`): one line that trusting a
   folder trusts every folder inside it, for folders and not for files.
4. **The terminal editor's window title** (`Ideil.Term.Ansi.osc2`): a bidirectional or invisible
   character shows as its marker (`Screen.safeText`, as the GUI's title does), and no control
   character, C0 or C1, reaches the terminal.
-/

namespace LeanTests.TrustRecords

open LeanTests.Support (Check withRtTempDir)
open Ideil.UI

/-- Run `sh -c script` in `cwd` (links are made with `ln -s`: the toolchain has no call for it). -/
def sh (cwd : System.FilePath) (script : String) : IO Unit := do
  let o ← IO.Process.output { cmd := "/bin/sh", args := #["-c", script], cwd := some cwd }
  if o.exitCode != 0 then throw (IO.userError s!"sh: {script}: {o.stderr}")

/-- What `add` may do to the records of `text` for path `p`: every record after it was there before
or is `p` itself (without its trailing slashes). -/
def addSound (text p : String) : Bool :=
  let before := TrustStore.parse text
  let after := TrustStore.parse (TrustStore.add text p)
  after.all fun r => before.contains r || r == TrustStore.dropSlashes p

/-- The paths of the generated property: built from pieces that a line format can trip on. -/
def pieces : Array String :=
  #["/", "a", " ", "\n", "\r", "\t", "#", "//", "/Users", "x y", "\x01", "\u0085", "é", "..",
    "/tmp"]

/-- Path number `i` of the property: up to four pieces chosen by the digits of a mixed `i`. -/
def genPath (i : Nat) : String := Id.run do
  let mut n := i * 2654435761 % 4294967296
  let mut out := "/"
  for _ in [0:4] do
    out := out ++ pieces[n % pieces.size]!
    n := n / pieces.size
  return out

/-- 1. The line format. -/
def store (check : Check) : IO Unit := do
  let add := TrustStore.add
  let parse := TrustStore.parse
  check "trust store: a path with a line break records nothing (not the folder after it)"
    (parse (add "" "/tmp/evil\n/Users") == #[]) s!"{parse (add "" "/tmp/evil\n/Users")}"
  check "trust store: a path with a blank at its end records nothing (not its sibling)"
    (parse (add "" "/tmp/proj ") == #[] && parse (add "" " /tmp/proj") == #[])
    s!"{parse (add "" "/tmp/proj ")}"
  check "trust store: a path with a control character records nothing"
    (parse (add "" "/tmp/a\x07b") == #[] && parse (add "" "/tmp/a\u009bb") == #[]) ""
  check "trust store: the root is recorded as / and read back as the record covering everything"
    (add "" "/" == "/\n" && parse (add "" "/") == #[""] && TrustStore.covers (parse "/\n") "/x")
    (add "" "/").quote
  check "trust store: an ordinary path, with or without a trailing slash, records itself"
    (parse (add "" "/tmp/proj/") == #["/tmp/proj"] && parse (add "" "/a b/c") == #["/a b/c"]) ""
  check "trust store: recordable says which paths read back as themselves"
    (TrustStore.recordable "/tmp/x" && TrustStore.recordable "/" &&
      !TrustStore.recordable "/a\nb" && !TrustStore.recordable "/a " &&
      !TrustStore.recordable "rel") ""
  -- the property: generated paths over generated existing records
  let mut bad : Array String := #[]
  for i in [0:3000] do
    let p := genPath i
    let text := if i % 3 == 0 then "" else s!"/keep\n{genPath (i + 7)}\n"
    unless addSound text p do bad := bad.push p.quote
  check "trust store: over 3000 generated paths, an add records the path itself or nothing"
    bad.isEmpty s!"{bad.extract 0 5}"

/-- 2. Git's trust subject through a link. -/
def gitSubject (check : Check) : IO Unit := withRtTempDir fun tmp => do
  IO.FS.createDirAll (tmp / "src" / "repo" / ".git")
  IO.FS.createDirAll (tmp / "src" / "repo" / "lean-part")
  sh tmp "ln -s src/repo/lean-part proj"
  let s ← Ideil.Project.Trust.gitSubject (tmp / "proj")
  let want ← Ideil.Project.ConfigDir.canonical (tmp / "src" / "repo").toString
  check "git subject: through a link, the repository git finds from the real folder"
    (s.toString == want) s!"{s} (want {want})"
  let top ← Ideil.Project.Trust.gitTop? (tmp / "proj")
  check "git subject: the prompt names that repository" ((top.map (·.toString)) == some want)
    s!"{top}"
  -- a folder deeper below the repository's top than any fixed number of steps up
  let deep := (List.range 70).foldl (fun p _ => p / "d") (tmp / "src" / "repo")
  IO.FS.createDirAll deep
  let s ← Ideil.Project.Trust.gitSubject deep
  check "git subject: 70 folders below the repository's top, that top" (s.toString == want)
    s!"{s} (want {want})"

/-- 3. What the prompt says a folder's trust covers. -/
def scope (check : Check) : IO Unit := do
  let folder : TrustSubject := { path := "/r/proj", kind := .lakeRoot, level := .restricted }
  let file : TrustSubject := { path := "/r/a.lean", kind := .file, level := .restricted }
  let line := "Trusting a folder also trusts every folder inside it."
  check "prompt: a folder's trust covers the folders inside it, and the prompt says so"
    ((TrustPrompt.body #[folder]).contains line && !(TrustPrompt.body #[file]).contains line) ""

/-- 4. The terminal editor's window title. -/
def title (check : Check) : IO Unit := do
  let t := Ideil.Term.Ansi.osc2 "IDEiL - a\u202Eb\u200Bc\u009Cd\x1be.lean"
  let body := (t.drop 4).toString.dropEnd 1 |>.toString
  check "title: no control character (C0, DEL, C1) between the sequence's ends"
    (!body.any fun c => c.toNat < 0x20 || c.toNat == 0x7f || (c.toNat ≥ 0x80 && c.toNat < 0xa0))
    body.quote
  check "title: bidirectional and invisible characters show as their markers"
    (!body.contains '\u202E' && !body.contains '\u200B' &&
      body.contains (Ideil.Term.Screen.safeChar '\u202E')) body.quote

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  store check
  gitSubject check
  scope check
  title check

end LeanTests.TrustRecords
