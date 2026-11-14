/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Library
import Ideil.UI.App.Commands
import LeanTests.TrustPrompt

/-!
# The Library: the catalogue, the page, Get, Update and Remove

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`):

1. **The catalogue** (`mac/library/catalogue.txt`, `Catalogue.parse`): it reads without a
   problem; Mathematics in Lean is the one item with Get; the bundled Language Reference is
   `included`, Theorem Proving in Lean a link until it is bundled (decision 86); Functional
   Programming in Lean waits for its author; the games are links. No row but a `get`
   one offers **Get** in any state of the page (and `Library.actions_get_only` proves it). The
   parser's rules: a `get` row without a licence or with a source that is not `https://` is a
   link, bad and repeated ids are dropped, unknown settings reported; Update's tag.
2. **Git's progress lines** (`Progress.parse`) and the fetch's arguments (`fetchGuards`,
   `fetchCmd`): only the source's protocol, no hooks, no submodules, links as plain files, the
   source and the ref after `--end-of-options`.
3. **The folder** (`Project.Library.dirFor`): `IDEIL_LIBRARY=<dir>|off`, `IDEIL_HOME`,
   `IDEIL_CONFIG`, the macOS cache folder; the test executables have none (`disabled`).
4. **The page** (the reducer): Help: Library opens the tab and asks for the scan; Get opens the
   licence dialog and sends nothing; **Cancel** there fetches nothing; **Accept and Get** asks for
   the download; its progress on the row; the end asks for the new folder's trust and the answer
   opens the trust prompt for exactly that folder, whose **Trust** records it and reads the
   Library again; Update and Remove ask first; Cancel; a link opens the browser; one download at
   a time; the keys and the mouse.
5. **The shell** on a local `file://` repository (nothing from the network): Get at a tag, the
   record and the size; a pinned commit that does not match keeps nothing; a ref git does not
   know keeps nothing; a cancelled fetch keeps nothing; Update to the toolchain's tag replaces
   the folder, the old copy in the Trash and its trust record dropped; Remove; a `runGit` ended by
   Cancel ends what it started; `runJob` with the Library off refuses at once.
-/

namespace LeanTests.Library

open LeanTests.Support (Check withTempDir evs cmd hasJob keys)
open LeanTests.Support.Mouse (press)
open LeanTests.WorkspaceTrust (withMode)
open LeanTests.TrustPrompt (pressButton)
open Ideil.Core Ideil.Term Ideil.UI

/-- The shipped catalogue's items and problems. -/
def shipped : IO (Array LibraryItem × Array String) := do
  return Catalogue.parse (← IO.FS.readFile "mac/library/catalogue.txt")

/-- Views of every state an item can be in: not read, nothing downloaded, downloads off,
`it` downloaded, a download of `it` running, another download running. -/
def views (it : LibraryItem) (items : Array LibraryItem) : Array LibraryView :=
  let sc : LibraryScan := { items, dir := "/lib", lean := "4.35.0" }
  let inst : LibraryInstalled := { id := it.id, path := s!"/lib/{it.id}" }
  #[{}, { loaded := true, scan := sc }, { loaded := true, scan := { sc with dir := "" } },
    { loaded := true, scan := { sc with installed := #[inst] } },
    { loaded := true, scan := sc, busy? := some { id := it.id, op := .get } },
    { loaded := true, scan := sc, busy? := some { id := "other", op := .get } }]

/-- 1. The catalogue and the parser. -/
def catalogue (check : Check) : IO Unit := do
  let (items, errs) ← shipped
  check "LB3 catalogue: the shipped file reads without a problem" errs.isEmpty s!"{errs}"
  let kind (id : String) := (items.find? (·.id == id)).map (·.kind)
  check "LB3 catalogue: Mathematics in Lean is the one item with Get"
    ((items.filter (·.kind == .get)).map (·.id) == #["mil"]) s!"{items.map (·.id)}"
  check "LB3 catalogue: the Reference is included, TPIL a link, FPIL waits, the games are links"
    (kind "tpil" == some .link && kind "reference" == some .included &&
      kind "fpil" == some .waiting &&
      (items.filter (·.group == "Games")).all (·.kind == .link) &&
      (items.filter (·.group == "Games")).size ≥ 1) s!"{items.map fun i => (i.id, repr i.kind)}"
  check "LB3 catalogue: every item has a title, authors, a licence and a page"
    (items.all fun i => !i.title.isEmpty && !i.authors.isEmpty && !i.licence.isEmpty &&
      !i.page.isEmpty) ""
  check "LB3 catalogue: nothing says official" (items.all fun i =>
    !(i.title ++ i.note ++ i.licenceNote).toLower.contains "official") ""
  -- no row but a get row offers Get, in any state of the page
  let offenders := items.filter fun it =>
    it.kind != .get && (views it items).any fun v => (Library.actions v it).contains .get
  check "LB3 catalogue: no link-only, waiting or included row offers Get, in any state"
    offenders.isEmpty s!"{offenders.map (·.id)}"
  -- the same for every kind, whatever its other fields say
  let full : LibraryItem :=
    { id := "x", title := "X", licence := "MIT", page := "https://x.org",
      source := "https://x.org/x.git", updateTag := "v{lean}" }
  check "LB3 actions: only a get item has Get (every kind, every state)"
    ([LibraryKind.included, .link, .waiting].all fun k =>
      (views { full with kind := k } #[{ full with kind := k }]).all fun v =>
        !(Library.actions v { full with kind := k }).contains .get) ""
  let mil := (items.find? (·.id == "mil")).getD default
  let vs := views mil items
  check "LB3 actions: Mathematics in Lean: Get; then Open Folder, Update, Remove; Cancel while busy"
    (Library.actions vs[1]! mil == #[.get, .openPage] &&
      Library.actions vs[2]! mil == #[.openPage] &&
      Library.actions vs[3]! mil == #[.openFolder, .update, .remove, .openPage] &&
      Library.actions vs[4]! mil == #[.cancel] && Library.actions vs[5]! mil == #[.get, .openPage])
    s!"{vs.map fun v => repr (Library.actions v mil)}"
  -- the parser's rules
  let (p, e) := Catalogue.parse
    "# c\n[a]\ntitle = A\nkind = get\nsource = https://x/a.git\n\n[b]\ntitle = B\nkind = get\n\
      licence = MIT\nsource = http://x/b.git\n[c]\ntitle = C\nkind = get\nlicence = MIT\n\
      source = https://x/c.git\nref = --upload-pack=x\n[Bad id]\ntitle = Z\n[d]\ntitle = D\n\
      colour = blue\nkind = sometimes\n[d]\ntitle = D2\n[e]\ntitle = E\nkind = get\n\
      licence = MIT\nsource = https://x/e.git\nupdate-tag = v{lean}\n"
  check "LB3 parse: a get row without a licence, with an http source or a bad ref is a link"
    ((p.find? (·.id == "a")).map (·.kind) == some .link &&
      (p.find? (·.id == "b")).map (·.kind) == some .link &&
      (p.find? (·.id == "c")).map (·.kind) == some .link &&
      (p.find? (·.id == "e")).map (·.kind) == some .get) s!"{p.map fun i => (i.id, repr i.kind)}"
  check "LB3 parse: a bad id and a repeated id are dropped; unknown settings are reported"
    (p.map (·.id) == #["a", "b", "c", "d", "e"] &&
      ((p.find? (·.id == "d")).map (·.title)) == some "D" && e.size == 7) s!"{e}"
  let eItem := (p.find? (·.id == "e")).getD default
  check "LB3 update tag: {lean} is IDEiL's version; none without a tag"
    (Catalogue.updateRef? eItem "4.35.0" == some "v4.35.0" &&
      Catalogue.updateRef? { eItem with updateTag := "" } "4.35.0" == none &&
      Catalogue.updateRef? { eItem with updateTag := "-x{lean}" } "4.35.0" == none) ""

/-- 2. Git's progress lines and the fetch's arguments. -/
def gitSide (check : Check) : IO Unit := do
  check "LB3 progress: the last phase and percentage of a chunk"
    (Progress.parse "remote: Counting objects: 100% (3/3)\rReceiving objects:  45% (9/20)\r" ==
        some ("Receiving objects", 45) &&
      Progress.parse "Resolving deltas: 100% (2/2), done.\n" == some ("Resolving deltas", 100) &&
      Progress.parse "From file:///x\n * tag v1 -> FETCH_HEAD\n" == none &&
      Progress.parse "fatal: 50% sure: no" == none) ""
  let g := Ideil.Project.Library.fetchGuards "https://github.com/a/b.git"
  let gf := Ideil.Project.Library.fetchGuards "file:///tmp/x"
  check "LB3 fetch guards: only the source's protocol, no hooks, no submodules, links as files"
    (g.contains "protocol.allow=never" && g.contains "protocol.https.allow=always" &&
      !g.contains "protocol.file.allow=always" && gf.contains "protocol.file.allow=always" &&
      !gf.contains "protocol.https.allow=always" && g.contains "core.hooksPath=/dev/null" &&
      g.contains "core.symlinks=false" && g.contains "submodule.recurse=false") s!"{g}"
  let f := Ideil.Project.Library.fetchCmd "https://x/a.git" ""
  check "LB3 fetch: shallow, the source and the ref after --end-of-options (HEAD when empty)"
    (f.extract (f.size - 3) f.size == #["--end-of-options", "https://x/a.git", "HEAD"] &&
      f.contains "--depth" && f.contains "--no-recurse-submodules" &&
      (Ideil.Project.Library.fetchCmd "https://x/a.git" "v1").back? == some "v1") s!"{f}"

/-- 3. Where the Library's folder is. -/
def folder (check : Check) : IO Unit := do
  let d := Ideil.Project.Library.dirFor
  check "LB3 dirFor: IDEIL_LIBRARY=<dir> / off"
    (d (some "/x/lib") none (some "/h") none true == some "/x/lib" &&
      d (some "off") none (some "/h") none true == none) ""
  check "LB3 dirFor: IDEIL_HOME, IDEIL_CONFIG, the macOS cache folder"
    (Ideil.Project.Library.dirFor none none (some "/h") none true (some "/ih") ==
        some "/ih/library" &&
      d none (some "/c/config") (some "/h") none true == some "/c/library" &&
      d none (some "off") (some "/h") none true == none &&
      d none none (some "/h") none true == some "/h/Library/Caches/ideil/library") ""
  check "LB3 dir: the test executables have no Library folder"
    ((← Ideil.Project.Library.dir).isNone) ""

/-- A loaded Library state with `items` (`dir`: the Library folder, empty: downloads off). -/
def page (items : Array LibraryItem) (dir : String := "/lib")
    (installed : Array LibraryInstalled := #[]) : State × Array Cmd :=
  let s : State := { docs := #[{}], cols := 140, rows := 60 }
  let (s, c1) := cmd s .libraryOpen
  let (s, c2) := evs s [.app (.libraryScanned
    { items, dir, lean := "4.35.0", installed, books := #["reference"] })]
  (s, c1 ++ c2)

/-- 4. The page in the reducer. -/
def reducer (check : Check) : IO Unit := do
  let (items, _) ← shipped
  let mil := (items.find? (·.id == "mil")).getD default
  let milIdx := (items.findIdx? (·.id == "mil")).getD 0
  let (s, cs) := page items
  check "LB3 open: the Library tab, active, and the scan asked for"
    (s.cur.kind == .library && s.cur.tabName == "Library" && hasJob cs (· == .libraryScan) &&
      s.library.loaded) s!"{repr cs}"
  let scr := LeanTests.Support.frame s
  let text := (List.range s.rows).map scr.rowText
  check "LB3 page: the heading, Mathematics in Lean with Get, the included books, the games"
    (text.any (·.contains Library.heading) && text.any (·.contains "Mathematics in Lean") &&
      text.any (·.contains " Get ") && text.any (·.contains "Included with IDEiL") &&
      text.any (·.contains "Natural Number Game")) s!"{text}"
  -- Get: the licence dialog, nothing sent
  let s := s.librarySelect milIdx 0
  let (g, cs) := keys s [.enter]
  check "LB3 Get: the licence dialog with the licence, the source, the size; nothing sent"
    (g.dialog?.any (fun d => d.title == "Get Mathematics in Lean?" &&
        d.body.any (·.contains "Licence: Apache-2.0") && d.sel == 1 &&
        d.body.any (·.contains "github.com/leanprover-community/mathematics_in_lean")) &&
      !hasJob cs (· matches .libraryFetch ..)) s!"{repr g.dialog?}"
  -- a refused licence fetches nothing
  let (r, cs) := pressButton g "Cancel"
  let (r2, cs2) := keys g [.esc]
  check "LB3 Get, Cancel (mouse or Esc): no download, nothing running"
    (r.overlay.isNone && !hasJob cs (· matches .libraryFetch ..) && r.library.busy?.isNone &&
      r2.overlay.isNone && !hasJob cs2 (· matches .libraryFetch ..)) s!"{repr cs}"
  let (a, cs) := pressButton g "Accept and Get"
  check "LB3 Get, Accept and Get: the download of the pinned revision, running"
    (hasJob cs (· == .libraryFetch mil mil.ref false) &&
      (a.library.busy?.map (·.id)) == some "mil") s!"{repr cs}"
  -- one at a time
  let (a2, cs2) := keys a [.enter]
  check "LB3 busy: the row's button is Cancel, which asks the shell to cancel"
    (hasJob cs2 (· == .libraryCancel "mil") && a2.overlay.isNone) s!"{repr cs2}"
  let (p, _) := evs a [.app (.libraryProgress "mil" "Receiving objects" 45)]
  let ptext := (List.range p.rows).map (LeanTests.Support.frame p).rowText
  check "LB3 progress: on the item's row"
    (ptext.any (·.contains "Getting: Receiving objects 45%")) s!"{ptext}"
  -- the end: the trust of the new folder, then the prompt for exactly it
  let inst : LibraryInstalled :=
    { id := "mil", path := "/lib/mil", commit := "abcdef0123", bytes := 64000000,
      trust := .restricted }
  let (d, cs) := evs a [.app (.libraryDone "mil" .get true "Got Mathematics in Lean" inst)]
  check "LB3 done: the row shows the download; its trust is asked for"
    (d.library.busy?.isNone && (d.library.installed? "mil").isSome &&
      hasJob cs (· == .checkTrust "/lib/mil" false) && d.library.trustAsk == "/lib/mil")
    s!"{repr cs}"
  let subj := LeanTests.TrustPrompt.lakeSubject "/lib/mil"
  let (t, _) := evs d [.app (.trustChecked { path := "/lib/mil", subjects := #[subj] })]
  check "LB3 trust: the prompt for the new folder, its subject named, Stay restricted selected"
    (t.dialog?.any (fun dl => dl.title == TrustPrompt.title && dl.sel == 1 &&
        dl.body.any (·.contains "/lib/mil") &&
        dl.body.any (·.contains "Mathematics in Lean is in the Library")) &&
      t.trust.prompting.map (·.path) == #["/lib/mil"] && t.library.trustAsk.isEmpty)
    s!"{repr t.dialog?}"
  let (st, cs) := pressButton t "Stay restricted"
  check "LB3 trust, Stay restricted: nothing recorded" (st.overlay.isNone &&
    !hasJob cs (· matches .grantTrust ..)) s!"{repr cs}"
  let (tr, cs) := pressButton t "Trust"
  let (tg, cs2) := evs tr [.app (.trustGranted #["/lib/mil"] true)]
  check "LB3 trust, Trust: exactly the new folder recorded; the Library read again"
    (hasJob cs (· == .grantTrust #["/lib/mil"]) && hasJob cs2 (· == .libraryScan) &&
      tg.overlay.isNone) s!"{repr cs} {repr cs2}"
  let (o, _) := evs d [.app (.trustChecked { path := "/elsewhere", subjects := #[subj] })]
  check "LB3 trust: another check's answer is not the Library's" o.dialog?.isNone ""
  -- downloaded: Open Folder, Update, Remove
  let (i, _) := page items (installed := #[{ inst with trust := .trusted }])
  let i := i.librarySelect milIdx 0
  let (w, cs) := keys i [.enter]
  check "LB3 Open Folder: the download becomes the workspace"
    (w.tree.root.toString == "/lib/mil") s!"{w.tree.root} {repr cs}"
  let (u, _) := keys i [.right, .enter]
  let (u2, cs) := pressButton u "Update"
  check "LB3 Update: asks first; then the toolchain's tag into a fresh copy"
    (u.dialog?.any (·.title == "Update Mathematics in Lean?") &&
      hasJob cs (· == .libraryFetch mil "v4.35.0" true) &&
      (u2.library.busy?.map (·.op)) == some .update) s!"{repr cs}"
  let (rm, _) := keys i [.right, .right, .enter]
  let (rm2, cs) := pressButton rm "Remove"
  let (rm3, _) := evs rm2 [.app (.libraryDone "mil" .remove true "moved to the Trash")]
  check "LB3 Remove: asks first; the folder to the Trash; the row is Get again"
    (rm.dialog?.any (·.title == "Remove Mathematics in Lean?") &&
      hasJob cs (· == .libraryRemove "mil" "/lib/mil") && (rm3.library.installed? "mil").isNone &&
      rm3.message == "Removed Mathematics in Lean from the Library (moved to the Trash)")
    s!"{repr cs} {rm3.message}"
  -- a link opens the browser; a bundled book is Help: Documentation
  let nng := (items.findIdx? (·.id == "nng")).getD 0
  let (l, cs) := keys (s.librarySelect nng 0) [.enter]
  check "LB3 link: Open in Browser opens the page, nothing is fetched"
    (cs.any (· matches .openUrl _) && !hasJob cs (· matches .libraryFetch ..) &&
      l.overlay.isNone) s!"{repr cs}"
  let refIdx := (items.findIdx? (·.id == "reference")).getD 0
  let (_, cs) := keys (s.librarySelect refIdx 0) [.enter]
  check "LB3 included: Open is Help: Documentation" (hasJob cs (· == .serveDocs)) s!"{repr cs}"
  -- downloads off: no Get, the note says why
  let (off, _) := page items ""
  let otext := (List.range off.rows).map (LeanTests.Support.frame off).rowText
  check "LB3 off: no Get; the page says downloads are off"
    (!(Library.actions off.library mil).contains .get &&
      otext.any (·.contains "Downloads are off (IDEIL_LIBRARY=off)")) ""
  -- the mouse: a press on Get opens the licence dialog
  let l0 := layout s
  let a0 := Library.area l0
  let hit := (List.range a0.h).findSome? fun r =>
    match Library.rowAt s l0 (a0.y + r) with
    | some (.item j) =>
      if j == milIdx then
        (Library.buttonCells s.library mil a0)[0]?.map fun (_, x, _) => (x + 1, a0.y + r)
      else none
    | _ => none
  match hit with
  | some (x, y) =>
    let (mp, cs) := evs s [press x y]
    check "LB3 mouse: a press on Get opens the licence dialog, nothing sent"
      (mp.dialog?.any (·.title == "Get Mathematics in Lean?") &&
        !hasJob cs (· matches .libraryFetch ..)) s!"{repr cs}"
  | none => check "LB3 mouse: Mathematics in Lean's Get is on screen" false ""

/-- Run `git args` in `dir` (the fixture's own repository, no user configuration). -/
def git (dir : System.FilePath) (args : Array String) : IO String := do
  let pre := #["-c", "user.name=t", "-c", "user.email=t@example.invalid",
    "-c", "init.defaultBranch=main"]
  let o ← IO.Process.output
    { cmd := "git", args := pre ++ args, cwd := dir,
      env := #[("GIT_CONFIG_GLOBAL", some "/dev/null"), ("GIT_CONFIG_NOSYSTEM", some "1")] }
  if o.exitCode != 0 then throw (IO.userError s!"git {args}: {o.stderr}")
  return o.stdout.trimAscii.toString

/-- A local repository at `dir` shaped like a book: a lakefile, a toolchain, a chapter; the
first commit tagged `start`, the second `v<lean>`. The two commits. -/
def fixture (dir : System.FilePath) (lean : String) : IO (String × String) := do
  IO.FS.createDirAll dir
  discard <| git dir #["init", "-q"]
  IO.FS.writeFile (dir / "lakefile.lean") "import Lake\nopen Lake DSL\npackage book\n"
  IO.FS.writeFile (dir / "lean-toolchain") s!"leanprover/lean4:v{lean}\n"
  IO.FS.writeFile (dir / "C01.lean") "example : 1 + 1 = 2 := rfl\n"
  discard <| git dir #["add", "."]
  discard <| git dir #["commit", "-qm", "one"]
  discard <| git dir #["tag", "start"]
  let c1 ← git dir #["rev-parse", "HEAD"]
  IO.FS.writeFile (dir / "C02.lean") "example : 2 + 2 = 4 := rfl\n"
  discard <| git dir #["add", "."]
  discard <| git dir #["commit", "-qm", "two"]
  discard <| git dir #["tag", s!"v{lean}"]
  return (c1, ← git dir #["rev-parse", "HEAD"])

/-- Start the git call of item `id` (an alias running `sleep 30.<n>`, `n` this run's own number) in
`tmp`; with `started`, wait until its child runs (at most 60 s); cancel it. The call's result, the
milliseconds from the cancel to its return, and the processes left that carry the child's command
line 500 ms after (killed then, by pid: they are this run's own). -/
def cancelRun (tmp : System.FilePath) (id : String) (started : Bool) :
    IO (Except IO.Error Ideil.Project.Library.Ran × Nat × Array String) := do
  let marker := s!"sleep 30.{(← IO.monoNanosNow) % 1000000007}"
  let children : IO (Array String) := do
    let o ← IO.Process.output { cmd := "pgrep", args := #["-f", marker] }
    return ((o.stdout.splitOn "\n").filter (!·.isEmpty)).toArray
  let t ← IO.asTask do
    Ideil.Project.Library.runGit tmp #["-c", s!"alias.lb3wait=!{marker}", "lb3wait"] id
  if started then
    let deadline := (← IO.monoMsNow) + 60000
    while (← children).isEmpty && (← IO.monoMsNow) < deadline do IO.sleep 20
  let t0 ← IO.monoMsNow
  Ideil.Project.Library.cancel id
  let r ← IO.wait t
  let dt := (← IO.monoMsNow) - t0
  Ideil.Project.Library.cancelled.set #[]
  IO.sleep 500
  let left ← children
  for p in left do discard <| IO.Process.output { cmd := "kill", args := #["-9", p] }
  return (r, dt, left)

/-- 5. The shell on a local repository. -/
def shell (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let lean := Lean.versionStringCore
  let (c1, c2) ← fixture (tmp / "src") lean
  let lib := tmp / "lib"
  let trash := tmp / "trash"
  IO.FS.createDirAll trash
  let item : LibraryItem :=
    { id := "book", title := "The Book", kind := .get, licence := "MIT",
      source := s!"file://{tmp / "src"}", ref := "start", commit := c1, updateTag := "v{lean}" }
  let empty := tmp / "trust-empty"
  IO.FS.writeFile empty ""
  let progress ← IO.mkRef (#[] : Array (String × Nat))
  let emit (ph : String) (p : Nat) : IO Unit := progress.modify (·.push (ph, p))
  let leftovers : IO (Array String) := do
    return (← lib.readDir).filter (·.fileName.startsWith ".") |>.map (·.fileName)
  -- Get, in restricted mode (an empty trust file)
  let (ok, msg, inst?) ← withMode (.store (some empty)) do
    Ideil.Project.Library.fetchInto lib item "start" false (some trash.toString) emit
  let dest := lib / "book"
  check "LB3 shell Get: the pinned tag from the local repository, its record, restricted"
    (ok && (inst?.map (·.commit)) == some c1 && (← (dest / "C01.lean").pathExists) &&
      !(← (dest / "C02.lean").pathExists) && (inst?.map (·.trust)) == some .restricted &&
      (inst?.map (·.toolchain)) == some s!"leanprover/lean4:v{lean}" &&
      (inst?.map (·.bytes)).getD 0 > 0 && (← leftovers).isEmpty) s!"{ok} {msg} {repr inst?}"
  let found ← withMode (.store (some empty)) (Ideil.Project.Library.installedIn lib #[item])
  check "LB3 shell scan: the download read back from its record"
    ((found.map (·.commit)) == #[c1] && (found.map (·.ref)) == #["start"]) s!"{repr found}"
  check "LB3 shell Get: git's progress was reported"
    ((← progress.get).size ≥ 1) s!"{(← progress.get).size} progress lines"
  let (again, _, _) ← Ideil.Project.Library.fetchInto lib item "start" false (some trash.toString)
  check "LB3 shell Get twice: refused, the folder kept" (!again && (← dest.pathExists)) ""
  -- a pin that does not match, a ref the source does not have, a cancel: nothing kept
  let other := { item with id := "other", commit := c2 }
  let (bad, m1, _) ← Ideil.Project.Library.fetchInto lib other "start" false none
  let (nope, m2, _) ← Ideil.Project.Library.fetchInto lib { other with commit := "" } "nope" false
    none
  Ideil.Project.Library.cancel "other"
  let (can, m3, _) ← Ideil.Project.Library.fetchInto lib { other with commit := "" } "start" false
    none
  Ideil.Project.Library.cancelled.set #[]
  check "LB3 shell: a pin that does not match, an unknown ref, a cancel: nothing kept"
    (!bad && !nope && !can && !(← (lib / "other").pathExists) && (← leftovers).isEmpty &&
      (m1.splitOn "the catalogue pins").length == 2 && m3 == "Cancelled") s!"{m1} | {m2} | {m3}"
  -- Update: the toolchain's tag into a fresh copy; the old one in the Trash, its trust dropped
  let tf := tmp / "trust"
  IO.FS.writeFile tf s!"{dest}\n"
  IO.FS.writeFile (dest / "mine.lean") "-- the user's own work\n"
  let (uok, umsg, uinst?) ← withMode (.store (some tf)) do
    Ideil.Project.Library.fetchInto lib item s!"v{lean}" true (some trash.toString)
  check "LB3 shell Update: the new tag in place, the old copy with the user's file in the Trash"
    (uok && (uinst?.map (·.commit)) == some c2 && (← (dest / "C02.lean").pathExists) &&
      !(← (dest / "mine.lean").pathExists) && (← (trash / "book" / "mine.lean").pathExists))
    s!"{umsg}"
  check "LB3 shell Update: the old copy's trust record is dropped (asked again)"
    ((uinst?.map (·.trust)) == some .restricted &&
      ((← IO.FS.readFile tf).splitOn (toString dest)).length == 1) (← IO.FS.readFile tf)
  -- Remove: to the Trash, the trust record dropped; only the item's own folder
  IO.FS.writeFile tf s!"{dest}\n"
  IO.FS.removeDirAll (trash / "book")
  let (rok, rmsg) ← withMode (.store (some tf)) do
    Ideil.Project.Library.removeIn lib (some trash.toString) "book" dest
  let (rbad, _) ← Ideil.Project.Library.removeIn lib (some trash.toString) "book" (tmp / "src")
  check "LB3 shell Remove: the folder in the Trash, its trust record gone; nothing else touched"
    (rok && !(← dest.pathExists) && (← (trash / "book").pathExists) &&
      ((← IO.FS.readFile tf).splitOn (toString dest)).length == 1 && !rbad &&
      (← (tmp / "src" / "C01.lean").pathExists)) rmsg
  -- no Trash: deleted for good, a link out of the folder removed and not followed
  let outside := tmp / "outside"
  IO.FS.createDirAll outside
  IO.FS.writeFile (outside / "precious.txt") "keep\n"
  IO.FS.createDirAll (dest / ".lake" / "packages")
  IO.FS.writeFile (dest / "C01.lean") "x\n"
  let dep := dest / ".lake" / "packages" / "dep"
  discard <| IO.Process.output { cmd := "ln", args := #["-s", outside.toString, dep.toString] }
  discard <| IO.Process.output
    { cmd := "ln", args := #["-s", (outside / "precious.txt").toString, (dest / "f").toString] }
  let (dok, dmsg) ← Ideil.Project.Library.removeIn lib (some "off") "book" dest
  check "LB3 shell Remove, no Trash: deleted, a symbolic link out of it removed, not followed"
    (dok && dmsg == "deleted" && !(← dest.pathExists) &&
      (← (outside / "precious.txt").pathExists)) dmsg
  -- Cancel ends git and what it started: once git's child runs, and while git is still starting
  -- (its child may start during the cancel); the call returns (an orphan holding git's pipes kept
  -- it 30 s); its latency is `cancelTiming`'s
  let (r, dt, left) ← cancelRun tmp "slow" true
  check "LB3 shell runGit: Cancel ends git and its child (the call returns, no child left)"
    ((match r with | .ok .cancelled => true | _ => false) && dt < 10000 && left.isEmpty)
    s!"{dt} ms; left {left}"
  let (r2, dt2, left2) ← cancelRun tmp "early" false
  check "LB3 shell runGit: Cancel while git is starting ends it and leaves no child"
    ((match r2 with | .ok .cancelled => true | _ => false) && dt2 < 10000 && left2.isEmpty)
    s!"{dt2} ms; left {left2}"
  -- the job with downloads off answers at once, nothing fetched
  let mut sh : Shell := { st := {} }
  sh ← runJob {} sh (.libraryFetch item "start" false)
  let mut out := #[]
  for t in sh.jobs do if let .ok e ← IO.wait t then out := out.push e
  check "LB3 runJob, downloads off: refused with the reason"
    (match out with
     | #[.app (.libraryDone "book" .get false m none)] =>
       (m.splitOn "IDEIL_LIBRARY=off").length == 2
     | _ => false) s!"{repr out}"

/-- Cancel's latency (a timing unit: the timing stage runs it under the timing lock, where a
failure above the core-count load is reported not comparable): git and its running child ended
within a second of the cancel. -/
def cancelTiming (check : Check) : IO Unit := withTempDir fun tmp => do
  let (r, dt, left) ← cancelRun tmp "timed" true
  check "LB3 shell runGit: Cancel ends git and its child within a second"
    ((match r with | .ok .cancelled => true | _ => false) && dt < 1000 && left.isEmpty)
    s!"{dt} ms; left {left}"

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  catalogue check
  gitSide check
  folder check
  reducer check
  shell check

end LeanTests.Library
