/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ConfigDir
import Ideil.Project.Trust
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# The settings folder's reader and writer

`Ideil.Project.ConfigDir.read` / `readText?` read every settings file through one bounded reader,
and `ConfigDir.writeText` writes every settings file safely. These checks cover:

1. the reader: a regular file is read; a link to a regular file is read; nothing, or a link that
   leads nowhere, is no file; a FIFO, a link to `/dev/zero`, a folder and a file over its cap are
   refused without being opened or read whole; bytes that are not UTF-8 are not text; a refusal of
   a settings file is noted once per path for the message line; the caps;
2. the trust records: a store file that cannot be read is kept as it is (granting and revoking
   fail instead of replacing it);
3. the writer: the text lands whole; a fresh temporary name beside the file for every write; a
   failure at the data, rename or folder step leaves the old or the new file whole and no temporary
   file; a symbolic link is written through; a temporary file left by a process that is gone is
   swept by the next write, one of a running process is not;
4. two writers in this process (two tasks, writes of different lengths) and a reader: the reader
   only ever sees whole files and no temporary file is left;
5. two writer processes at once (this executable started twice in its writer mode), and a writer
   process killed with SIGKILL at each step of a write (the data written, before the rename, after
   the rename): the file is always whole, and after the next write no temporary file is left.

The terminal side (a theme file that is a FIFO, a link to `/dev/zero`, 60 MB, binary, one invalid
byte: the first screen in normal time, bounded memory, a message) is
`tests/pty/test_settings_files.py`.
-/

namespace LeanTests.SettingsFiles

open LeanTests.Support (Check withRtTempDir)
open Ideil.Project

/-- The environment variable of this executable's writer mode (`writerChild`): `kill <file>
<step>` writes once and kills itself with SIGKILL at `step` of the write; `loop <file> <n> <c>`
writes `n` times a text of `c`s whose length changes each time. -/
def writerVar : String := "IDEIL_TEST_SETTINGS_WRITER"

/-- A text of `n` copies of `c` ending in a newline, whole when its last line is there. -/
def textOf (c : Char) (n : Nat) : String := String.ofList (List.replicate n c) ++ "\nend\n"

/-- Whether `t` is one whole text of `textOf` (any character and length). -/
def whole (t : String) : Bool :=
  t.endsWith "\nend\n" && match t.toList with
    | c :: _ => (t.dropEnd 5).all (· == c)
    | [] => false

/-- The temporary files beside `f`: every `<file>.….tmp` (`ConfigDir.tempFor` names, and a fixed
`<file>.tmp`). -/
def tempsBeside (f : System.FilePath) : IO (Array String) := do
  let names ← Ideil.Rt.IO.listDir (f.parent.getD ".")
  let base := f.fileName.getD ""
  return names.filter fun n => n.startsWith (base ++ ".") && n.endsWith ".tmp"

/-- The writer mode of this executable, when `writerVar` is set: its exit code (`none`: not in
writer mode). Started by the checks below as a separate process. -/
def writerChild : IO (Option UInt32) := do
  let some v ← IO.getEnv writerVar | return none
  match v.splitOn "\t" with
  | ["kill", f, step] =>
    Ideil.Rt.TestHooks.durableStandIn.set (some fun s => do
      if s == step then
        discard <| Ideil.Rt.IO.sysKill (← ConfigDir.selfPid).toUInt64 9
        -- the signal may land after `kill` returns: nothing of the write runs meanwhile
        IO.sleep 10000)
    let ok ← ConfigDir.writeText f (textOf 'k' 70000)
    return some (if ok then 0 else 1)
  | ["loop", f, n, c] =>
    let c := c.toList.headD 'x'
    for i in [0:n.toNat!] do
      unless ← ConfigDir.writeText f (textOf c (1000 + (i * 7919) % 50000)) do return some 1
    return some 0
  | _ => return some 2

/-- Run `sh -c cmd`; whether it exited 0. -/
private def sh (cmd : String) : IO Bool := do
  let o? ← Ideil.Rt.IO.runUngated { cmd := "sh", args := #["-c", cmd] }
  return o?.any (·.exitCode == 0)

/-- The reader's checks (module doc, 1 and 2). -/
def reader (ck : Check) : IO Unit := withRtTempDir fun d => do
  let reg := d / "theme.conf"
  Ideil.Rt.IO.writeFile reg "name = A\n"
  let isOk (r : ConfigDir.Found) (t : String) : Bool :=
    match r with
    | .ok s => s == t
    | _ => false
  let isRefused (r : ConfigDir.Found) (sub : String) : Bool :=
    match r with
    | .refused w => (w.splitOn sub).length > 1
    | _ => false
  let isAbsent (r : ConfigDir.Found) : Bool := match r with | .absent => true | _ => false
  ck "settings reader: a regular file is read"
    (isOk (← ConfigDir.read reg ConfigDir.themeCap) "name = A\n") ""
  let _ ← sh s!"ln -s '{reg}' '{d}/link.conf' && ln -s /dev/zero '{d}/zero.conf' && \
    mkfifo '{d}/fifo.conf' && ln -s '{d}/nowhere' '{d}/dangling.conf' && mkdir '{d}/dir.conf'"
  ck "settings reader: a link to a regular file is read (the file kept as a link elsewhere)"
    (isOk (← ConfigDir.read (d / "link.conf") ConfigDir.themeCap) "name = A\n") ""
  ck "settings reader: nothing there, or a link that leads nowhere, is no file"
    (isAbsent (← ConfigDir.read (d / "none.conf") ConfigDir.themeCap) &&
      isAbsent (← ConfigDir.read (d / "dangling.conf") ConfigDir.themeCap)) ""
  let ((zero, fifo), took) ← LeanTests.Support.timeOf do
    return (← ConfigDir.read (d / "zero.conf") ConfigDir.themeCap,
      ← ConfigDir.read (d / "fifo.conf") ConfigDir.themeCap)
  ck "settings reader: a link to /dev/zero and a FIFO are refused, never read or waited on"
    (isRefused zero "not a regular file" && isRefused fifo "not a regular file") ""
  LeanTests.Support.loadBoundTime ck
    "settings reader: a link to /dev/zero and a FIFO are refused at once (within 1 s)" took
    (.ofMs 1000) (strict := true)
  ck "settings reader: a folder is refused"
    (isRefused (← ConfigDir.read (d / "dir.conf") ConfigDir.themeCap) "a folder") ""
  Ideil.Rt.IO.writeFile (d / "big.conf") (String.ofList (List.replicate 5000 'x'))
  ck "settings reader: a file over its cap is refused, with the cap named"
    (isRefused (← ConfigDir.read (d / "big.conf") 4096) "larger than 4 KiB") ""
  Ideil.Rt.IO.writeBytes (d / "bin.conf") ⟨#[0x6e, 0x61, 0xff, 0x00]⟩
  ck "settings reader: bytes that are not UTF-8 are not text (the offset named)"
    (match ← ConfigDir.read (d / "bin.conf") ConfigDir.themeCap with
      | .notText w => (w.splitOn "offset 2").length > 1
      | _ => false) ""
  -- notes: once per path, cleared when taken; no note without a fallback
  discard <| ConfigDir.takeNotes
  let _ ← ConfigDir.readText? (d / "fifo.conf") ConfigDir.themeCap "the default theme is used"
  let _ ← ConfigDir.readText? (d / "fifo.conf") ConfigDir.themeCap "the default theme is used"
  let _ ← ConfigDir.readText? (d / "zero.conf")
  let ns ← ConfigDir.takeNotes
  let ns2 ← ConfigDir.takeNotes
  ck "settings reader: a refused settings file is noted once, with what is used instead"
    (ns == #["fifo.conf not read: it is not a regular file (a FIFO, a device or a socket); the \
      default theme is used"] && ns2.isEmpty) s!"{ns}"
  ck "settings reader: the caps (1 MiB small files, 4 MiB session and theme, 64 MiB data)"
    (ConfigDir.smallCap == 1048576 && ConfigDir.sessionCap == 4194304 &&
      ConfigDir.themeCap == 4194304 && ConfigDir.dataCap == 67108864) ""
  -- the trust records: a store that cannot be read is not replaced
  let old ← Ideil.Project.Trust.override.get
  Ideil.Project.Trust.override.set (some (.store (some (d / "fifo.conf"))))
  let (g, r) ← try
      pure (← Ideil.Project.Trust.grant d, ← Ideil.Project.Trust.revoke d)
    finally Ideil.Project.Trust.override.set old
  let st ← Ideil.Rt.IO.lstat (d / "fifo.conf")
  ck "settings reader: a trust store that cannot be read is kept (grant and revoke fail)"
    (!g && !r && st.kind == .other) ""

/-- The writer's checks in this process (module doc, 3 and 4). -/
def writer (ck : Check) : IO Unit := withRtTempDir fun d => do
  let f := d / "config"
  let ok ← ConfigDir.writeText f (textOf 'a' 10)
  ck "settings writer: the text lands whole, with no temporary file left"
    (ok && (← Ideil.Rt.IO.readFile f) == textOf 'a' 10 && (← tempsBeside f).isEmpty) ""
  let t1 ← ConfigDir.tempFor f
  let t2 ← ConfigDir.tempFor f
  ck "settings writer: every write has a temporary name of its own, beside the file"
    (t1 != t2 && t1.parent == f.parent && (ConfigDir.tempPid? f (t1.fileName.getD "")).isSome &&
      (ConfigDir.tempPid? f "config.tmp").isNone && (ConfigDir.tempPid? f "config.1-x.tmp").isNone)
    s!"{t1} {t2}"
  -- a failure at each step: the old or the new text whole, no temporary file
  let mut bad : Array String := #[]
  for step in ["data", "rename", "dir"] do
    let _ ← ConfigDir.writeText f (textOf 'o' 100)
    Ideil.Rt.TestHooks.durableStandIn.set (some fun s =>
      if s == step then throw (IO.userError s!"fails at {s}") else pure ())
    let ok ← ConfigDir.writeText f (textOf 'n' 300)
    Ideil.Rt.TestHooks.durableStandIn.set none
    let t ← Ideil.Rt.IO.readFile f
    let want := if step == "dir" then textOf 'n' 300 else textOf 'o' 100
    -- after the rename the file is the new one: a failed folder flush is no failed write
    if ok != (step == "dir") || t != want || !(← tempsBeside f).isEmpty then bad := bad.push step
  ck "settings writer: a failure at the data, rename or folder step leaves a whole file, no temp"
    bad.isEmpty s!"{bad}"
  -- a link is written through
  let target := d / "real-config"
  Ideil.Rt.IO.writeFile target "old\n"
  let _ ← sh s!"ln -s '{target}' '{d}/linked'"
  let _ ← ConfigDir.writeText (d / "linked") "new\n"
  ck "settings writer: a symbolic link is written through (the link stays)"
    ((← Ideil.Rt.IO.readFile target) == "new\n" && (← Ideil.Rt.IO.isLink (d / "linked"))) ""
  -- stale temporary files: a gone process's swept, a running one's (this process's) kept
  let gone := d / "config.999999-0.tmp"
  let mine := d / s!"config.{← ConfigDir.selfPid}-999.tmp"
  Ideil.Rt.IO.writeFile gone "x"
  Ideil.Rt.IO.writeFile mine "x"
  let _ ← ConfigDir.writeText f (textOf 's' 5)
  ck "settings writer: a temporary file of a process that is gone is swept, a running one's kept"
    (!(← Ideil.Rt.IO.fileExists gone) && (← Ideil.Rt.IO.fileExists mine)) ""
  Ideil.Rt.IO.remove mine
  -- two writers in this process and a reader
  let stop ← IO.mkRef false
  let seen ← IO.mkRef (0, 0)
  let readerT ← IO.asTask (prio := .dedicated) do
    for _ in [0:100000] do
      if ← stop.get then break
      let t ← try Ideil.Rt.IO.readFile f catch _ => pure "?"
      seen.modify fun (n, b) => (n + 1, if whole t then b else b + 1)
  let w (c : Char) : IO (Task (Except IO.Error Bool)) := IO.asTask (prio := .dedicated) do
    let mut ok := true
    for i in [0:150] do
      ok := ok && (← ConfigDir.writeText f (textOf c (500 + (i * 7919) % 40000)))
    return ok
  let a ← w 'a'
  let b ← w 'b'
  let ra ← IO.wait a
  let rb ← IO.wait b
  stop.set true
  discard <| IO.wait readerT
  let (reads, broken) ← seen.get
  ck "settings writer: two writers at once, a reader sees only whole files, no temporary left"
    (ra.toOption == some true && rb.toOption == some true && broken == 0 && reads > 0 &&
      whole (← Ideil.Rt.IO.readFile f) && (← tempsBeside f).isEmpty)
    s!"{reads} reads, {broken} broken"

/-- The writer's checks across processes (module doc, 5). -/
def processes (ck : Check) : IO Unit := withRtTempDir fun d => do
  let f := d / "theme.conf"
  let exe := (← IO.appPath).toString
  let spawn (v : String) : IO Ideil.Rt.IO.Child :=
    Ideil.Rt.IO.spawnUngated
      { cmd := exe, env := #[(writerVar, some v)], stdout := .null, stderr := .null }
  let _ ← ConfigDir.writeText f (textOf 'o' 100)
  -- two writer processes at once, this process reading
  let c1 ← spawn s!"loop\t{f}\t60\tp"
  let c2 ← spawn s!"loop\t{f}\t60\tq"
  let mut broken := 0
  let mut reads := 0
  for _ in [0:200000] do
    if (← c1.tryWait).isSome && (← c2.tryWait).isSome then break
    let t ← try Ideil.Rt.IO.readFile f catch _ => pure "?"
    reads := reads + 1
    unless whole t do broken := broken + 1
  let e1 ← c1.wait
  let e2 ← c2.wait
  ck "settings writer: two writer processes at once, every read sees a whole file, no temp left"
    (e1 == 0 && e2 == 0 && broken == 0 && whole (← Ideil.Rt.IO.readFile f) &&
      (← tempsBeside f).isEmpty) s!"exits {e1} {e2}, {reads} reads, {broken} broken"
  -- a writer killed at each step of a write
  let mut bad : Array String := #[]
  for step in ["data", "rename", "dir"] do
    let _ ← ConfigDir.writeText f (textOf 'o' 100)
    let c ← spawn s!"kill\t{f}\t{step}"
    let code ← c.wait
    let t ← Ideil.Rt.IO.readFile f
    let want := if step == "dir" then textOf 'k' 70000 else textOf 'o' 100
    -- the next write (by any process) sweeps what the killed one left
    let _ ← ConfigDir.writeText f (textOf 'z' 10)
    let left ← tempsBeside f
    if code == 0 || t != want || !left.isEmpty then
      bad := bad.push s!"{step}: exit {code}, length {t.length}, whole {whole t}, temps {left}"
  ck "settings writer: a writer killed at each step leaves a whole file; the next write sweeps"
    bad.isEmpty s!"{bad}"

/-- The checks (see the module docstring). -/
def run (ck : Check) : IO Unit := do
  reader ck
  writer ck
  processes ck

end LeanTests.SettingsFiles
