/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Signal
import Ideil.Rt.TestHooks

/-!
# `Ideil.Rt.IO`: files, directories, processes and the clock over POSIX

Every operation here goes through `c/ideil_sys.c`, a set of one-syscall
wrappers (open/read/write/close/fstat/lseek, stat/lstat/mkdir/opendir+readdir/
unlink/rmdir/rename, pipe/waitpid/kill, environ, clock_gettime), and
`c/ideil_spawn.c`, `posix_spawnp` with the child's spawn attributes.
All policy is Lean: buffering, whole-file reads, UTF-8 validation, `mkdir -p`,
recursive removal (never through a symbolic link), environment merging, the timeout loop, line
splitting.
This module uses none of the toolchain's file, process or async modules (the
`FS`/`Process` namespaces under `IO`, nor the libuv bindings); checked by
`scripts/purity-check.sh`.

## What stays on the Lean runtime, and why

* **Allocation and objects**: `ByteArray`, `String`, `Array` and their
  reference counting are the runtime's (mimalloc + `lean.h`). A Lean-written
  allocator would belong to a native backend, not to this layer.
* **Strings**: UTF-8 validation uses `String.fromUTF8?` (the runtime's
  validator, also what the toolchain's own whole-file reader uses); our
  `firstInvalidUtf8` only locates the offending byte for the error message.
* **Errors**: the C side turns `errno` into an `IO.Error` with the runtime's
  `lean_decode_io_error`, so messages match the toolchain's ("no such file or
  directory (error code: 2)"); the `IO` monad itself is the runtime's.
* **Tasks**: concurrent pipe readers and the build-output pump are `IO.asTask`
  threads with `prio := .dedicated` (blocking `read` on a dedicated thread);
  the runtime's thread pool and `IO.sleep` stay.
* **Paths**: `System.FilePath` is plain Lean data and is used as is.

## Spawn attributes

Every child gets this process's descriptors 0, 1 and 2 as `SpawnArgs` says and no other: every
other descriptor is closed when it starts, whether or not it was marked close-on-exec (the
system's libraries, Metal's shader cache among them, open files that are not). It starts with
every signal at its default action and none blocked.

A child with `SpawnArgs.ownGroup` (a build) runs in a process group of its own that also holds a
stopped placeholder (`/bin/sleep`, the group's leader, a child of this process). When this process
ends, however it ends (also by `SIGKILL`), the group loses its last parent in the session while it
has a stopped member; the system then sends `SIGHUP` and `SIGCONT` to every process in it (POSIX's
orphaned process group rule), so the build and everything it started end with this process. The
placeholder keeps the group's number from being reused while the child runs and is killed when
the child is reaped.

Every child is also started with two attributes. Its quality-of-service class
(`SpawnArgs.qos`): `inherit` leaves it to the system, and `utility` and `background` clamp the child
and everything it starts, which is how builds stay off the cores the active file's worker and the UI
need. And, when this
process runs under a terminal's crash reporter (a task-level `EXC_CRASH` handler, as VS Code's
Crashpad sets for every process in its terminal), the child's crash, resource and guard exception
ports are reset, so a child that aborts gets the system's small crash report instead of a memory
dump of up to 2 GiB in the reporter's folder; started from Finder or the Dock there is no such
handler and nothing changes.

## References

* `docs/design/testing.md`: the dumps a terminal's crash reporter wrote for test
  children, and the reset the test scripts apply (`scripts/crashpad_off.py`).
* `docs/design/frame-pacing.md`: the classes IDEiL gives its threads and children.
-/

namespace Ideil.Rt.IO

/-! ## Raw wrappers (`c/ideil_sys.c`) -/

/-- The C binding of `open(2)` (close-on-exec): `kind` 0 opens for reading, 1 for writing (create,
truncate), 2 for appending (create), 3 as 1 but private (created with mode 0600, and never through
a symbolic link: the call fails on one), 4 for reading without blocking and never through a
symbolic link, 5 for reading without blocking through links; the descriptor. -/
@[extern "ideil_sys_open"] opaque sysOpen (path : @& String) (kind : UInt32) : IO UInt64
/-- The C binding of `close(2)`. -/
@[extern "ideil_sys_close"] opaque sysClose (fd : UInt64) : IO UInt64
/-- The C binding of `read(2)`: up to `n` bytes as a fresh `ByteArray`. -/
@[extern "ideil_sys_read"] opaque sysRead (fd : UInt64) (n : UInt64) : IO ByteArray
/-- The C binding of `write(2)`: writes `buf` from byte `off`; the number of bytes written. -/
@[extern "ideil_sys_write"]
opaque sysWrite (fd : UInt64) (buf : @& ByteArray) (off : UInt64) : IO UInt64
/-- The C binding of `lseek(2)`: `whence` 0 sets, 1 adds to the current offset, 2 counts from the
end; the resulting offset. -/
@[extern "ideil_sys_lseek"]
opaque sysLseek (fd : UInt64) (off : Int64) (whence : UInt32) : IO UInt64
/-- The C binding of `stat(2)`: `#[kind (0 file, 1 directory, 2 other), size in bytes, mtime
seconds, mtime nanoseconds, device, inode, link count]`. -/
@[extern "ideil_sys_stat"] opaque sysStat (path : @& String) : IO (Array UInt64)
/-- The C binding of `lstat(2)`, with the layout of `sysStat` and kind 3 for a symbolic link (the
link itself, not what it names). -/
@[extern "ideil_sys_lstat"] opaque sysLstat (path : @& String) : IO (Array UInt64)
/-- The C binding of `fstat(2)`, with the layout of `sysStat`. -/
@[extern "ideil_sys_fstat"] opaque sysFstat (fd : UInt64) : IO (Array UInt64)
/-- The C binding of `mkdir(2)` with the permission bits `mode` (less the process's umask). -/
@[extern "ideil_sys_mkdir"] opaque sysMkdir (path : @& String) (mode : UInt32) : IO UInt64
/-- The C binding of `unlink(2)`. -/
@[extern "ideil_sys_unlink"] opaque sysUnlink (path : @& String) : IO UInt64
/-- The C binding of `rmdir(2)`. -/
@[extern "ideil_sys_rmdir"] opaque sysRmdir (path : @& String) : IO UInt64
/-- The C binding of `rename(2)`. -/
@[extern "ideil_sys_rename"] opaque sysRename (src dst : @& String) : IO UInt64
/-- The C binding of directory listing: the entry names, without `.` and `..`. -/
@[extern "ideil_sys_list_dir"] opaque sysListDir (path : @& String) : IO (Array String)
/-- The C binding of a bounded directory listing: at most `max` entry names (without `.` and
`..`), in the order the directory gives them; the rest is never read. -/
@[extern "ideil_sys_list_dir_max"]
opaque sysListDirMax (path : @& String) (max : UInt32) : IO (Array String)
/-- The C binding of `removeAll` (`c/ideil_rmtree.c`): `path` unlinked when it is not a real
directory, else emptied relative to its open descriptor (`openat` with `O_NOFOLLOW`, `fstatat`,
`unlinkat`) and removed; at most 100 levels of folders. -/
@[extern "ideil_sys_remove_tree"] opaque sysRemoveTree (path : @& String) : IO Unit
/-- The C binding of `pipe(2)`: `(read end << 32) | write end`, both close-on-exec. -/
@[extern "ideil_sys_pipe"] opaque sysPipe : IO UInt64
/-- The C binding of `posix_spawnp` (`c/ideil_spawn.c`): `argv` (`argv[0]` looked up on `PATH`),
`envp` (empty: inherit), `cwd` (`""`: inherit), the descriptors the child gets as 0, 1 and 2 (`i`
for stream `i`: this process's own, inherited as itself; no other descriptor reaches the child),
its class `qos` (`SpawnQos.code`) and its process group `pg` (`0`: this process's, `1`: a new
group led by the child, else the existing group `pg`); the pid. Every signal starts at its
default action and none is blocked; under a terminal's crash reporter the child's crash exception
ports are reset (module docstring), unless `qos` has bit 8 set (`0x100`, the test build's
`keepCrashPorts`: an inherited handler stays). -/
@[extern "ideil_sys_spawn"] opaque sysSpawn (argv envp : @& Array String) (cwd : @& String)
    (f0 f1 f2 qos : UInt32) (pg : UInt64) : IO UInt64
/-- The C binding of `waitpid`: 0 while the child runs, else 1 plus its exit status (128 + signal
when killed); `nohang` returns at once instead of waiting. -/
@[extern "ideil_sys_wait"] opaque sysWait (pid : UInt64) (nohang : Bool) : IO UInt64
/-- The C binding of `kill(2)`. -/
@[extern "ideil_sys_kill"] opaque sysKill (pid : UInt64) (sig : UInt32) : IO UInt64
/-- The C binding of the process environment, as `KEY=value` strings. -/
@[extern "ideil_sys_environ"] opaque sysEnviron : IO (Array String)
/-- The C binding of `clock_gettime(CLOCK_MONOTONIC)`, in nanoseconds. -/
@[extern "ideil_sys_mono_ns"] opaque sysMonoNs : IO UInt64

/-! ## Clock -/

/-- The monotonic clock in nanoseconds. -/
def monoNanos : IO Nat := return (← sysMonoNs).toNat
/-- The monotonic clock in milliseconds. -/
def monoMs : IO Nat := return (← sysMonoNs).toNat / 1000000

/-! ## File descriptors -/

/-- An owned file descriptor. -/
structure Fd where
  /-- The descriptor number. -/
  fd : UInt64
  deriving Inhabited, BEq, Repr

namespace Fd

/-- Open the file at `p` for reading. -/
def openRead (p : System.FilePath) : IO Fd := return ⟨← sysOpen p.toString 0⟩
/-- Open the file at `p` for writing, creating it; it is truncated unless `append`. -/
def openWrite (p : System.FilePath) (append := false) : IO Fd :=
  return ⟨← sysOpen p.toString (if append then 2 else 1)⟩
/-- Open the file at `p` for writing, creating it with mode 0600 or truncating it; fails when `p`
is a symbolic link. -/
def openPrivate (p : System.FilePath) : IO Fd := return ⟨← sysOpen p.toString 3⟩
/-- Open the file at `p` for reading without blocking (a FIFO opens at once, with no writer) and
never through a symbolic link (fails when `p` is one). -/
def openNoFollow (p : System.FilePath) : IO Fd := return ⟨← sysOpen p.toString 4⟩
/-- Open the file at `p` for reading without blocking (a FIFO opens at once, with no writer),
following symbolic links (a loop fails at once). The caller decides on what was opened
(`Fd.stat`): `readUser`. -/
def openUser (p : System.FilePath) : IO Fd := return ⟨← sysOpen p.toString 5⟩
/-- Close the descriptor (an error from `close(2)` is ignored). -/
def close (f : Fd) : IO Unit := discard <| sysClose f.fd

/-- Up to `n` bytes; empty at end of file. Blocks until data is available. -/
def readSome (f : Fd) (n : Nat := 65536) : IO ByteArray := sysRead f.fd n.toUInt64

/-- All bytes until end of file. -/
partial def readToEnd (f : Fd) (chunk : Nat := 65536) : IO ByteArray := do
  let rec go (acc : ByteArray) : IO ByteArray := do
    let b ← f.readSome chunk
    -- the first chunk is kept as it is: a whole file read at once is never copied
    if b.isEmpty then return acc else go (if acc.isEmpty then b else acc ++ b)
  go .empty

/-- Write every byte (loops over short writes). -/
partial def writeAll (f : Fd) (b : ByteArray) : IO Unit := do
  let rec go (off : Nat) : IO Unit := do
    if off < b.size then
      let n ← sysWrite f.fd b off.toUInt64
      go (off + n.toNat)
  go 0

/-- Move the file offset (`whence` 0 from the start, 1 from the current offset, 2 from the end); the
new offset. -/
def seek (f : Fd) (off : Int) (whence : UInt32 := 0) : IO Nat :=
  return (← sysLseek f.fd (Int64.ofInt off) whence).toNat

end Fd

/-! ## Metadata -/

/-- What a path names. -/
inductive Kind where
  /-- A regular file. -/
  | file
  /-- A directory. -/
  | dir
  /-- Anything else (device, socket, ...). -/
  | other
  /-- A symbolic link (only `lstat` reports one: `stat` follows it). -/
  | link
  deriving BEq, Inhabited, Repr

/-- File metadata. -/
structure Stat where
  /-- What the path is. -/
  kind : Kind
  /-- The size in bytes. -/
  size : Nat
  /-- Modification time: seconds and nanoseconds since the epoch. -/
  mtimeSec : Nat
  /-- The nanoseconds part of the modification time. -/
  mtimeNsec : Nat
  /-- The device the file is on. -/
  dev : Nat := 0
  /-- The inode that names the file on its device. -/
  ino : Nat := 0
  /-- The number of names (hard links) the file has. -/
  nlink : Nat := 1
  deriving BEq, Inhabited, Repr

private def decodeStat (a : Array UInt64) : Stat :=
  { kind := match a[0]! with | 0 => .file | 1 => .dir | 3 => .link | _ => .other
    size := a[1]!.toNat, mtimeSec := a[2]!.toNat, mtimeNsec := a[3]!.toNat,
    dev := (a[4]?.map (·.toNat)).getD 0, ino := (a[5]?.map (·.toNat)).getD 0,
    nlink := (a[6]?.map (·.toNat)).getD 1 }

/-- Metadata of the file at `p` (symbolic links are followed). -/
def stat (p : System.FilePath) : IO Stat := return decodeStat (← sysStat p.toString)
/-- Metadata of `p` itself: a symbolic link is reported as `.link`, not followed. -/
def lstat (p : System.FilePath) : IO Stat := return decodeStat (← sysLstat p.toString)
/-- Metadata of the open descriptor. -/
def Fd.stat (f : Fd) : IO Stat := return decodeStat (← sysFstat f.fd)

/-- `(seconds, nanoseconds)`, or `none` if `p` cannot be stat'ed. -/
def mtime? (p : System.FilePath) : IO (Option (Nat × Nat)) := do
  try let s ← stat p; return some (s.mtimeSec, s.mtimeNsec) catch _ => return none

/-- Whether `p` exists. -/
def fileExists (p : System.FilePath) : IO Bool := do
  try discard <| stat p; return true catch _ => return false

/-- Whether `p` is an existing directory (a symbolic link to one counts). -/
def isDir (p : System.FilePath) : IO Bool := do
  try return (← stat p).kind == .dir catch _ => return false

/-- Whether `p` itself is a symbolic link (dangling or not). -/
def isLink (p : System.FilePath) : IO Bool := do
  try return (← lstat p).kind == .link catch _ => return false

/-- Whether `p` is a directory and not a symbolic link to one: what a walk may descend into. -/
def isRealDir (p : System.FilePath) : IO Bool := do
  try return (← lstat p).kind == .dir catch _ => return false

/-! ## Whole files -/

/-- Run `k` on the descriptor from `open_` and close it afterwards, even on failure. -/
def withFd {α} (open_ : IO Fd) (k : Fd → IO α) : IO α := do
  let f ← open_
  try k f finally f.close

/-- Byte offset of the first byte that breaks UTF-8 well-formedness (for the
error message; validation itself is `String.fromUTF8?`). -/
def firstInvalidUtf8 (b : ByteArray) : Nat := Id.run do
  let mut i := 0
  while i < b.size do
    let c := b[i]!
    let (n, lo, hi) : Nat × UInt8 × UInt8 :=
      if c < 0x80 then (0, 0x80, 0xBF)
      else if c < 0xC2 then (99, 0, 0)
      else if c < 0xE0 then (1, 0x80, 0xBF)
      else if c == 0xE0 then (2, 0xA0, 0xBF)
      else if c == 0xED then (2, 0x80, 0x9F)
      else if c < 0xF0 then (2, 0x80, 0xBF)
      else if c == 0xF0 then (3, 0x90, 0xBF)
      else if c < 0xF4 then (3, 0x80, 0xBF)
      else if c == 0xF4 then (3, 0x80, 0x8F)
      else (99, 0, 0)
    if n == 99 || i + n ≥ b.size then return i
    for k in [1:n+1] do
      let d := b[i + k]!
      let (l, h) := if k == 1 then (lo, hi) else ((0x80 : UInt8), (0xBF : UInt8))
      if d < l || d > h then return i
    i := i + n + 1
  return b.size

/-- Decode UTF-8 or fail with the path and byte offset. -/
def decodeUtf8 (what : String) (b : ByteArray) : IO String :=
  match String.fromUTF8? b with
  | some s => return s
  | none => throw <| IO.userError
      s!"{what}: not valid UTF-8 (invalid byte at offset {firstInvalidUtf8 b}); not loaded"

/-- Decode UTF-8, replacing each invalid byte by U+FFFD (process output). -/
def decodeLossy (b : ByteArray) : String :=
  match String.fromUTF8? b with
  | some s => s
  | none => Id.run do
    let mut out := ""
    let mut i := 0
    while i < b.size do
      let j := firstInvalidUtf8 (b.extract i b.size)
      out := out ++ String.fromUTF8! (b.extract i (i + j))
      i := i + j
      if i < b.size then
        out := out.push '�'
        i := i + 1
    return out

/-- The size limit of `readControl` by default, in bytes: a one-line file such as `lean-toolchain`
is far below it. -/
def controlFileMax : Nat := 4096

/-- At most `cap + 1` bytes of the regular file open as `f`, whose size was `size` when it was
opened: the first read asks for `min cap size + 1` bytes (one read of the right size, then the end
of file), and the loop is bounded by the limit, since a regular file answers each read at once. -/
def readCapped (f : Fd) (cap size : Nat) : IO ByteArray := do
  let mut acc ← f.readSome (min cap size + 1)
  if acc.isEmpty then return acc
  for _ in [0:cap + 2] do
    if acc.size > cap then break
    let b ← f.readSome (min 65536 (cap + 1 - acc.size))
    if b.isEmpty then break
    acc := acc ++ b
  return acc

/-- What `readControl` found at a path. -/
inductive ControlRead where
  /-- Nothing is there (or the path cannot be examined). -/
  | absent
  /-- Something is there that is not read (`why`): not a regular file (a symbolic link, a FIFO, a
  device, a directory), or larger than the limit. -/
  | refused (why : String)
  /-- The file's bytes (with `truncate`, the first bytes of a larger file, up to the limit). -/
  | ok (bytes : ByteArray)
  deriving Inhabited

/-- A small control file (`lean-toolchain`, a lakefile, elan's settings) read so that a crafted one
cannot stall or exhaust the reader: only a regular file, decided by `lstat` without following a
symbolic link and checked again on the open descriptor; opened without blocking and never through a
link; at most `cap` bytes. A larger file is refused, or with `truncate` read up to `cap` bytes. -/
def readControl (p : System.FilePath) (cap : Nat := controlFileMax) (truncate : Bool := false) :
    IO ControlRead := do
  let some st ← (try some <$> lstat p catch _ => pure none) | return .absent
  let notRegular (k : Kind) : Option String := match k with
    | .file => none
    | .link => some s!"{p} is a symbolic link"
    | .dir => some s!"{p} is a directory"
    | .other => some s!"{p} is not a regular file"
  if let some why := notRegular st.kind then return .refused why
  if st.size > cap && !truncate then return .refused s!"{p} is larger than {cap} bytes"
  let f ← try Fd.openNoFollow p catch e => return .refused s!"{p}: {e}"
  try
    -- the path may name something else since the `lstat`: decide again on what was opened
    let fs ← f.stat
    if let some why := notRegular fs.kind then return .refused why
    let acc ← readCapped f cap fs.size
    if acc.size ≤ cap then return .ok acc
    if truncate then return .ok (acc.extract 0 cap)
    return .refused s!"{p} is larger than {cap} bytes"
  finally f.close

/-- The text of the small control file at `p` (`readControl`, decoded lossily); `""` for anything
that is not read. -/
def readControlText (p : System.FilePath) (cap : Nat := controlFileMax) (truncate : Bool := false) :
    IO String := do
  match ← readControl p cap truncate with
  | .ok b => return decodeLossy b
  | _ => return ""

/-- The size limit of `readUser` by default, in bytes (256 MiB): above it a file is not opened
in a tab. -/
def userFileMax : Nat := 256 * 1024 * 1024

/-- Why `readUser` read nothing from a path that names something. -/
inductive UserRefusal where
  /-- A directory. -/
  | dir
  /-- Not a regular file: a FIFO, a device or a socket. -/
  | special
  /-- A regular file of `size` bytes, over the limit `cap`. -/
  | tooLarge (size cap : Nat)
  /-- A symbolic link that leads nowhere: a loop, or a target that does not exist. -/
  | badLink
  /-- The open or the read failed, for the reason given. -/
  | failed (why : String)
  deriving Inhabited, BEq, Repr

/-- `n` bytes as a message says them: whole MiB, or bytes below one. -/
def mibText (n : Nat) : String :=
  if n < 1048576 then s!"{n} bytes" else s!"{n / 1048576} MiB"

/-- The refusal as the end of a sentence about the file ("x.png is not a regular file"). -/
def UserRefusal.text : UserRefusal → String
  | .dir => "is a directory"
  | .special => "is not a regular file (a pipe, a device or a socket)"
  | .tooLarge size cap => s!"is too large to open ({mibText size}; the limit is {mibText cap})"
  | .badLink => "is a symbolic link that leads nowhere (a loop or a missing target)"
  | .failed why => s!"cannot be read: {why}"

/-- What `readUser` found at a path. -/
inductive UserRead where
  /-- Nothing is there. -/
  | absent
  /-- Something is there that is not read (`UserRefusal`). -/
  | refused (r : UserRefusal)
  /-- The file's bytes (with `truncate`, at most the limit), and its metadata at the open. -/
  | ok (bytes : ByteArray) (st : Stat)
  deriving Inhabited

/-- A file the user opens for viewing or editing (a tab's text, an image's header, a session's
tab, a recent file, an argument), read so that no path can stall the caller: symbolic links are
followed (a loop fails at once), the file is opened without blocking (a FIFO with no writer opens
at once) and read only when the opened descriptor is a regular file, of at most `cap` bytes. A
larger file is refused before it is opened, or with `truncate` read up to `cap` bytes. Every
path returns promptly: a FIFO, a device, a socket, a directory, a link loop, a file over the
limit. -/
def readUser (p : System.FilePath) (cap : Nat := userFileMax) (truncate : Bool := false) :
    IO UserRead := do
  let some st ← (try some <$> stat p catch _ => pure none)
    | return if ← isLink p then .refused .badLink else .absent
  let kindRefusal (k : Kind) : Option UserRefusal := match k with
    | .file => none
    | .dir => some .dir
    | _ => some .special
  if let some r := kindRefusal st.kind then return .refused r
  if st.size > cap && !truncate then return .refused (.tooLarge st.size cap)
  let f ← try Fd.openUser p catch e => return .refused (.failed (toString e))
  try
    -- the path may name something else since the `stat`: decide again on what was opened
    let fs ← f.stat
    if let some r := kindRefusal fs.kind then return .refused r
    if fs.size > cap && !truncate then return .refused (.tooLarge fs.size cap)
    let acc ← readCapped f cap fs.size
    if acc.size ≤ cap then return .ok acc fs
    if truncate then return .ok (acc.extract 0 cap) fs
    return .refused (.tooLarge acc.size cap)
  catch e => return .refused (.failed (toString e))
  finally f.close

/-- All bytes of the file at `p`, read by `readUser` (so no path stalls the caller): fails with
the reason for anything that is not a regular file of at most `cap` bytes (a directory, a FIFO,
a device, a socket, a symbolic link loop, a larger file) and for a missing file. Every whole-file
read in IDEiL goes through here or `readUser` (the reach gate, `lake exe ideil-reach check`,
fails on a declaration that opens a file and is not named in its lists). -/
def readBytes (p : System.FilePath) (cap : Nat := userFileMax) : IO ByteArray := do
  match ← readUser p cap with
  | .ok b _ => return b
  | .absent => throw <| IO.userError s!"{p}: no such file or directory"
  | .refused r => throw <| IO.userError s!"{p} {r.text}"

/-- The text of the file at `p` (`readBytes`); fails when it is not valid UTF-8. -/
def readFile (p : System.FilePath) (cap : Nat := userFileMax) : IO String := do
  decodeUtf8 p.toString (← readBytes p cap)

/-- Write `b` to `p`, creating or truncating it. -/
def writeBytes (p : System.FilePath) (b : ByteArray) : IO Unit :=
  withFd (Fd.openWrite p) (·.writeAll b)

/-- Write the UTF-8 text `s` to `p`, creating or truncating it. -/
def writeFile (p : System.FilePath) (s : String) : IO Unit := writeBytes p s.toUTF8

/-- Write the UTF-8 text `s` to `p` for this user only (`Fd.openPrivate`: created with mode 0600,
never through a symbolic link). -/
def writePrivate (p : System.FilePath) (s : String) : IO Unit :=
  withFd (Fd.openPrivate p) (·.writeAll s.toUTF8)

/-! ## Directories -/

/-- Entry names (no `.`/`..`), sorted. -/
def listDir (p : System.FilePath) : IO (Array String) := do
  return (← sysListDir p.toString).qsort (· < ·)

/-- At most `max` entry names of `p` (no `.`/`..`), sorted, and whether there were more: the
listing stops reading the directory after `max + 1` names, so a folder of a million entries costs
no more than `max`. -/
def listDirMax (p : System.FilePath) (max : Nat) : IO (Array String × Bool) := do
  let names ← sysListDirMax p.toString (min (max + 1) 0xFFFFFFFF).toUInt32
  return ((names.extract 0 max).qsort (· < ·), names.size > max)

/-- Create the directory `p` (its parent must exist) with the permission bits `mode`. -/
def mkdir (p : System.FilePath) (mode : UInt32 := 0o755) : IO Unit :=
  discard <| sysMkdir p.toString mode

/-- `mkdir -p`. -/
partial def mkdirAll (p : System.FilePath) : IO Unit := do
  if ← isDir p then return
  if let some parent := p.parent then
    if parent != p && !parent.toString.isEmpty then mkdirAll parent
  try mkdir p catch e => unless ← isDir p do throw e

/-- Remove a file, a symbolic link (the link itself, never what it names) or an empty
directory. -/
def remove (p : System.FilePath) : IO Unit := do
  if ← isRealDir p then discard <| sysRmdir p.toString else discard <| sysUnlink p.toString

/-- `rm -r` that never follows a symbolic link: a link anywhere in the tree, `p` itself included,
is unlinked and nothing behind it is touched (a link to a folder outside `p`, to a file, a
dangling link, a link cycle). Every step below `p` is taken relative to the open descriptor of
the folder it is in (`sysRemoveTree`), never by a path from the top, so a folder another process
swaps for a link while the removal runs cannot send it out of `p`: only `p`'s own path is resolved.
Folders nested more than 100 levels deep are refused (the error names `p`). -/
def removeAll (p : System.FilePath) : IO Unit := sysRemoveTree p.toString

/-- Rename `src` to `dst`. -/
def rename (src dst : System.FilePath) : IO Unit :=
  discard <| sysRename src.toString dst.toString

/-- The C binding of an exclusive rename (`renamex_np` with `RENAME_EXCL` on macOS,
`renameat2` with `RENAME_NOREPLACE` on Linux). -/
@[extern "ideil_sys_rename_excl"] opaque sysRenameExcl (src dst : @& String) : IO UInt64

/-- Move `src` to `dst` only when `dst` names nothing, in one step: it fails when `dst` is
anything, also an empty directory or a dangling symbolic link, which a plain rename would replace or
follow. -/
def renameExclusive (src dst : System.FilePath) : IO Unit :=
  discard <| sysRenameExcl src.toString dst.toString

/-- `c/ideil_flush.c`: flush the file of descriptor `fd` to the disk itself (`fcntl(F_FULLFSYNC)` on
macOS, where `fsync` alone leaves the data in the drive's cache; `fsync` on a file system without
it). On a folder's descriptor this flushes its entries (a rename into it). -/
@[extern "ideil_fd_flush_to_disk"] opaque sysFlushToDisk (fd : UInt64) : IO Unit

/-- Flush `f`'s file (or, for a folder, its entries) to the disk itself (`sysFlushToDisk`). -/
def Fd.flushToDisk (f : Fd) : IO Unit := sysFlushToDisk f.fd

/-- `flushToDisk`, or the test's stand-in (`TestHooks.durableStandIn`) called first with the step's
name (`"data"`: the file, `"dir"`: the folder's entry), which may throw to stand for a failure
there. -/
def flushStep (f : Fd) (step : String) : IO Unit := do
  if let some k ← TestHooks.durableStandIn.get then k step
  f.flushToDisk

private builtin_initialize durableSeq : IO.Ref Nat ← IO.mkRef 0

/-- A fresh temporary name for `writeDurable` beside `p`: `.<name>.<clock>-<n>.tmp`, new for every
write of this process (a counter) and, through the monotonic clock, of any other. It starts with a
dot, so it is never the name of a file a reader of the folder takes as its own (a recovery copy's
name never starts with one: `Recovery.isCopyName`). -/
def durableTemp (p : System.FilePath) : IO System.FilePath := do
  let n ← durableSeq.modifyGet fun n => (n, n + 1)
  let dir := (p.parent.filter (!·.toString.isEmpty)).getD "."
  return dir / s!".{p.fileName.getD "file"}.{← monoNanos}-{n}.tmp"

/-- Whether `name` is a temporary name `durableTemp` gives for the file named `base`. -/
def isDurableTemp (base name : String) : Bool :=
  name.startsWith ("." ++ base ++ ".") && name.endsWith ".tmp"

/-- The C binding of an exclusive create (`c/ideil_save.c`): `open(2)` for writing with
`O_CREAT | O_EXCL` and permission bits `mode` (less the umask); fails when the name is taken by
anything, a symbolic link (dangling or not) included, so it never writes through one. -/
@[extern "ideil_sys_open_excl"] opaque sysOpenExcl (path : @& String) (mode : UInt32) : IO UInt64

/-- Create the empty file `p` (mode 0644 less the umask) in one step: it fails (`alreadyExists`)
when anything is at the name, a dangling symbolic link included, so no file is ever truncated and
no link followed. -/
def createExclusive (p : System.FilePath) : IO Unit := do
  discard <| sysClose (← sysOpenExcl p.toString 0o644)

/-- Flush the entries of the folder of `p` to the disk (a create or a rename into it,
`flushStep`'s `"dir"`). -/
def flushDirOf (p : System.FilePath) : IO Unit := do
  let dir := (p.parent.filter (!·.toString.isEmpty)).getD "."
  withFd (Fd.openRead dir) (flushStep · "dir")

/-- Write `b` to `p` for this user only so that, once the rename is done, `p` holds all of `b`,
and before it, its old contents, also after a power cut: `b` is written to the temporary file
`tmp` beside it (a fresh `durableTemp p` unless given; created exclusively with mode 0600, so
never an existing file and never through a symbolic link, and no two writes of one file share
it), flushed to the disk itself (`flushToDisk`), renamed over `p`, and the folder's entry
flushed. With `exclusive` the rename takes the name only while nothing is at `p`
(`renameExclusive`): a file made there since the caller looked is never replaced, and the write
fails. On a failure before the rename the temporary file is removed, `p` keeps its old contents
and the error is thrown. The result says whether the folder's entry was flushed after the rename
(`false`: `p` holds `b`, but a power cut before the system writes the folder may bring the old
contents back; nothing is thrown then, since `p` was replaced). -/
def writeDurable (p : System.FilePath) (b : ByteArray) (tmp : Option System.FilePath := none)
    (exclusive : Bool := false) : IO Bool := do
  let tmp ← match tmp with | some t => pure t | none => durableTemp p
  -- the temporary file is this write's own from here on (a name taken fails here, untouched)
  let f : Fd := ⟨← sysOpenExcl tmp.toString 0o600⟩
  try
    try
      f.writeAll b
      flushStep f "data"
    finally f.close
    if let some k ← TestHooks.durableStandIn.get then k "rename"
    if exclusive then renameExclusive tmp p else rename tmp p
  catch e =>
    try discard <| sysUnlink tmp.toString catch _ => pure ()
    throw e
  try flushDirOf p; return true catch _ => return false

/-! ## Environment and temp dirs -/

/-- The process environment as `(key, value)` pairs. -/
def environ : IO (Array (String × String)) := do
  return (← sysEnviron).map fun kv =>
    match kv.splitOn "=" with
    | k :: rest => (k, "=".intercalate rest)
    | [] => (kv, "")

/-- The value of the environment variable `k`, `none` when it is unset. -/
def getEnv (k : String) : IO (Option String) := do
  return (← environ).find? (·.1 == k) |>.map (·.2)

/-- `$HOME` when it names a folder: set and absolute. An empty or relative `HOME` is no home
directory: every per-user path built on it would land under the working directory. -/
def homeDir? : IO (Option String) := do
  return (← getEnv "HOME").filter (·.startsWith "/")

private builtin_initialize tempCounter : IO.Ref Nat ← IO.mkRef 0

/-- A fresh directory under `$TMPDIR` (or `/tmp`), made with `mode` (0o700: for this user
only). Throws, naming the folder and the variable, when it cannot be made there (`TMPDIR` names a
folder that does not exist or cannot be written). -/
partial def createTempDir (mode : UInt32 := 0o755) : IO System.FilePath := do
  let base : System.FilePath := ((← getEnv "TMPDIR").filter (!·.isEmpty)).getD "/tmp"
  let n ← tempCounter.modifyGet fun n => (n, n + 1)
  let d := base / s!"ideil-{← monoNanos}-{n}"
  try mkdir d mode; return d
  catch e =>
    if ← fileExists d then createTempDir mode else
    throw <| IO.userError s!"cannot make a temporary folder in {base} (TMPDIR, else /tmp): {e}"

/-! ## Processes -/

/-- What a child's standard stream is connected to. -/
inductive Stdio where
  /-- `/dev/null`. -/
  | null
  /-- The parent's own stream. -/
  | inherit
  /-- A pipe whose parent end is in the `Child`. -/
  | piped
  deriving BEq, Inhabited, Repr

/-- The quality-of-service class a child starts with (`SpawnArgs.qos`). -/
inductive SpawnQos where
  /-- The system's choice: the child's main thread starts at the spawning thread's class. -/
  | inherit
  /-- A clamp at utility for the child and its descendants: builds that run beside the user's
  work. -/
  | utility
  /-- A clamp at background: efficiency cores only and throttled I/O. -/
  | background
  deriving BEq, Inhabited, Repr

/-- The number `c/ideil_spawn.c` reads for `q`. -/
def SpawnQos.code : SpawnQos → UInt32
  | .inherit => 0
  | .utility => 1
  | .background => 2

/-- How to start a child process. -/
structure SpawnArgs where
  /-- Program; looked up on `PATH` when it has no `/`. -/
  cmd : String
  /-- The arguments after the program name. -/
  args : Array String := #[]
  /-- The working directory; `none`: inherit. -/
  cwd : Option System.FilePath := none
  /-- Overrides: `(k, some v)` sets, `(k, none)` unsets. -/
  env : Array (String × Option String) := #[]
  /-- What the child's standard input is connected to. -/
  stdin : Stdio := .null
  /-- What the child's standard output is connected to. -/
  stdout : Stdio := .piped
  /-- What the child's standard error is connected to. -/
  stderr : Stdio := .piped
  /-- The child's quality-of-service class. -/
  qos : SpawnQos := .inherit
  /-- Run the child in a process group of its own that the system ends when this process ends,
  also by `SIGKILL` (module docstring): for builds, whose `lean` processes would otherwise run on,
  and write into the project, after the editor died. -/
  ownGroup : Bool := false
  deriving Inhabited

/-- A running (or finished) child process. -/
structure Child where
  /-- The process id. -/
  pid : UInt64
  /-- Parent ends of the pipes requested with `.piped`. -/
  stdin? : Option Fd
  /-- The parent's end of the child's standard output pipe, when it was `.piped`. -/
  stdout? : Option Fd
  /-- The parent's end of the child's standard error pipe, when it was `.piped`. -/
  stderr? : Option Fd
  /-- Exit status once reaped (so `kill` never hits a recycled pid). -/
  status : IO.Ref (Option UInt32)
  /-- With `SpawnArgs.ownGroup`: the stopped placeholder that leads the child's process group (its
  pid is the group's number); killed and reaped when the child is reaped. -/
  guard? : Option UInt64 := none

private def mergedEnv (ov : Array (String × Option String)) : IO (Array String) := do
  if ov.isEmpty then return #[]
  let base := (← environ).filter fun (k, _) => !ov.any (·.1 == k)
  let extra := ov.filterMap fun | (k, some v) => some (k, v) | _ => none
  return (base ++ extra).map fun (k, v) => s!"{k}={v}"

private def pipe : IO (Fd × Fd) := do
  let p ← sysPipe
  return (⟨p >>> 32⟩, ⟨p &&& 0xFFFFFFFF⟩)

/-- SIGSTOP (17 on macOS, 19 on Linux). -/
private def sigStopNum : UInt32 := if System.Platform.isOSX then 17 else 19

/-- End `ownGroup`'s placeholder `g`: killed and reaped, so its pid is free again. -/
private def endGuard (g : UInt64) : IO Unit := do
  try discard <| sysKill g 9; discard <| sysWait g false catch _ => pure ()
  Ideil.Rt.Signal.untrack g

/-- The placeholder of an `ownGroup` child (module docstring): `/bin/sleep`, its streams on
`null`, as the leader of a new process group, then stopped (a stopped process does not sleep its
time out; it ends when the child is reaped or with this process). -/
private def startGuard (null : UInt32) : IO UInt64 := do
  let g ← sysSpawn #["/bin/sleep", "86400"] #[] "" null null null 0 1
  Ideil.Rt.Signal.track g
  try discard <| sysKill g sigStopNum catch e => endGuard g; throw e
  return g

/-- Start a child, with its class `a.qos`, only the streams `a` names and, under a terminal's crash
reporter, its crash exception ports reset (module docstring). For each `.piped` stream the parent's
end is in the `Child`; reading it incrementally (`Fd.readSome`, `LineReader`) is how a streaming
consumer such as the build panel follows the output. When any step fails (a pipe that cannot be
made, the spawn itself), every descriptor the set-up opened is closed and the placeholder of
`a.ownGroup` ended before the error is thrown.

Ungated: this primitive asks no workspace trust. A child that runs a folder's code starts through
`Ideil.Rt.Permit.spawn`, which takes the proof that trust allowed it; this name is used directly
only for IDEiL's own tools and the user's own programs, each use named in the reach gate's lists
(`LeanTests/Reach/Allow.lean`). -/
def spawnUngated (a : SpawnArgs) : IO Child := do
  let opened ← IO.mkRef (#[] : Array Fd)  -- every descriptor opened here: closed on any failure
  let guard ← IO.mkRef (none : Option UInt64)
  try
    let devnull ← Fd.openRead "/dev/null"
    opened.modify (·.push devnull)
    let mut childFds : Array UInt32 := #[]
    let mut parent : Array (Option Fd) := #[]
    for (i, s) in [(0, a.stdin), (1, a.stdout), (2, a.stderr)] do
      match s with
      | .null => childFds := childFds.push devnull.fd.toUInt32; parent := parent.push none
      | .inherit => childFds := childFds.push (UInt32.ofNat i); parent := parent.push none
      | .piped =>
        let (r, w) ← pipe
        opened.modify (·.push r |>.push w)
        let (mine, theirs) := if i == 0 then (w, r) else (r, w)
        childFds := childFds.push theirs.fd.toUInt32
        parent := parent.push (some mine)
    let env ← mergedEnv a.env
    let cwd := (a.cwd.map (·.toString)).getD ""
    let pg ← if a.ownGroup then do
        let g ← startGuard devnull.fd.toUInt32
        guard.set (some g)
        pure g
      else pure 0
    -- the test build's `keepCrashPorts`: an inherited crash handler stays (bit 8 of the class)
    let keep : UInt32 := if ← TestHooks.flag .keepCrashPorts then 0x100 else 0
    -- the test build's record of every start (`spawnLog`): the program as started and where
    if let some log := (← TestHooks.get .spawnLog).filter (!·.isEmpty) then
      try
        let f ← Fd.openWrite log (append := true)
        try f.writeAll s!"{a.cmd}\t{cwd}\n".toUTF8 finally f.close
      catch _ => pure ()
    let pid ← sysSpawn (#[a.cmd] ++ a.args) env cwd childFds[0]! childFds[1]! childFds[2]!
      (a.qos.code ||| keep) pg
    -- the child has its copies: only the parent's ends stay open here
    for f in ← opened.get do
      unless parent.contains (some f) do f.close
    Ideil.Rt.Signal.track pid  -- ended with this process (`Ideil.Rt.Signal`)
    return { pid, stdin? := parent[0]!, stdout? := parent[1]!, stderr? := parent[2]!,
             status := ← IO.mkRef none, guard? := ← guard.get }
  catch e =>
    for f in ← opened.get do
      try f.close catch _ => pure ()
    if let some g ← guard.get then endGuard g
    throw e

namespace Child

/-- Exit code (or 128 + signal) if the child has exited; never blocks. Reaping the child also ends
its `guard?`. -/
def tryWait (c : Child) : IO (Option UInt32) := do
  if let some s ← c.status.get then return some s
  let r ← sysWait c.pid true
  if r == 0 then return none
  let s := (r - 1).toUInt32
  c.status.set (some s)
  Ideil.Rt.Signal.untrack c.pid
  if let some g := c.guard? then endGuard g
  return some s

/-- Wait for the child to exit; its exit code (128 + signal when killed). Reaping the child also
ends its `guard?`. -/
def wait (c : Child) : IO UInt32 := do
  if let some s ← c.status.get then return s
  let s := ((← sysWait c.pid false) - 1).toUInt32
  c.status.set (some s)
  Ideil.Rt.Signal.untrack c.pid
  if let some g := c.guard? then endGuard g
  return s

/-- Send `sig` (default SIGKILL) unless the child was already reaped. -/
def kill (c : Child) (sig : UInt32 := 9) : IO Unit := do
  if (← c.status.get).isNone then discard <| sysKill c.pid sig

end Child

/-- The longest line `LineReader.next` returns whole by default: 16 MiB. -/
def maxLineBytes : Nat := 16 * 1024 * 1024

/-- What ends a line `LineReader.next` cut at `maxLine` bytes (the rest of that line is dropped):
` [line truncated at 16 MiB]` (in bytes when `maxLine` is not a whole number of MiB). -/
def truncationMarker (maxLine : Nat) : String :=
  let mib := 1024 * 1024
  let size := if maxLine % mib == 0 then s!"{maxLine / mib} MiB" else s!"{maxLine} bytes"
  s!" [line truncated at {size}]"

/-- Splits a byte stream into lines (without the `\n`), decoding each lossily. A line longer than
`maxLine` bytes is returned cut to its first `maxLine` bytes followed by `truncationMarker`, and
the rest of it is dropped, so a reader holds at most `maxLine` bytes plus one read. -/
structure LineReader where
  /-- The stream the lines are read from. -/
  fd : Fd
  /-- The longest line returned whole. -/
  maxLine : Nat
  /-- Unconsumed bytes are `buf[pos:]`. -/
  buf : IO.Ref ByteArray
  /-- The offset in `buf` of the first unconsumed byte. -/
  pos : IO.Ref Nat
  /-- `buf[pos:scan]` were searched already and hold no newline. -/
  scan : IO.Ref Nat
  /-- Whether the reader is dropping the rest of a line it cut. -/
  dropping : IO.Ref Bool
  /-- Whether the stream has ended. -/
  eof : IO.Ref Bool

/-- A reader over `fd` that returns lines of at most `maxLine` bytes whole. -/
def LineReader.new (fd : Fd) (maxLine : Nat := maxLineBytes) : IO LineReader :=
  return { fd, maxLine, buf := ← IO.mkRef .empty, pos := ← IO.mkRef 0, scan := ← IO.mkRef 0,
           dropping := ← IO.mkRef false, eof := ← IO.mkRef false }

/-- Where the next line of `b[pos:]` ends, as `LineReader.next` decides it. -/
inductive LineCut where
  /-- A whole line `b[pos:stop]`: `b[stop]` is its newline. -/
  | line (stop : Nat)
  /-- No newline in the first `maxLine + 1` bytes: the line is cut after `maxLine`. -/
  | long
  /-- More bytes are needed; `b[pos:scan]` hold no newline. -/
  | more (scan : Nat)
  deriving Repr, BEq

/-- Where the next line of `b[pos:]` ends when `b[pos:scan]` are known to hold no newline: the
search covers `b[max pos scan : min b.size (pos + maxLine + 1)]` only, so each byte is looked at
once over a line's reads. -/
def LineCut.find (b : ByteArray) (pos scan maxLine : Nat) : LineCut := Id.run do
  let stop := min b.size (pos + maxLine + 1)
  for i in [max pos scan:stop] do
    if b[i]! == 10 then return .line i
  return if b.size > pos + maxLine then .long else .more stop

private def findNewline (b : ByteArray) (start : Nat) : Option Nat := Id.run do
  for i in [start:b.size] do
    if b[i]! == 10 then return some i
  return none

/-- Read more of the stream into the reader: the bytes `b[pos:]` kept (moved to the front when at
least half of `b` is consumed, so the copies stay linear in the stream) and the next read appended
in place; at the end of the stream `eof` is set. -/
private def LineReader.refill (r : LineReader) (b : ByteArray) (p scan : Nat) : IO Unit := do
  let more ← r.fd.readSome
  if more.isEmpty then
    r.eof.set true
    r.buf.set b; r.pos.set p; r.scan.set scan
  else if 2 * p ≥ b.size then
    r.buf.set (b.extract p b.size ++ more); r.pos.set 0; r.scan.set (scan - p)
  else
    r.buf.set (b ++ more); r.pos.set p; r.scan.set scan

/-- Next line, or `none` at end of stream (a final unterminated line is returned first). Blocks
until a full line, `maxLine` bytes of one, or EOF. -/
partial def LineReader.next (r : LineReader) : IO (Option String) := do
  -- the buffer taken out of its ref, so appending to it does not copy
  let b ← r.buf.swap .empty
  let p ← r.pos.get
  if ← r.dropping.get then
    -- the rest of a cut line: dropped up to and including its newline
    if let some i := findNewline b p then
      r.dropping.set false
      r.buf.set b; r.pos.set (i + 1); r.scan.set (i + 1)
    else if ← r.eof.get then
      r.pos.set 0; r.scan.set 0
      return none
    else
      r.refill .empty 0 0
    return ← r.next
  match LineCut.find b p (← r.scan.get) r.maxLine with
  | .line i =>
    r.buf.set b; r.pos.set (i + 1); r.scan.set (i + 1)
    return some (decodeLossy (b.extract p i))
  | .long =>
    let head := decodeLossy (b.extract p (p + r.maxLine))
    r.dropping.set true
    r.buf.set b; r.pos.set (p + r.maxLine); r.scan.set (p + r.maxLine)
    return some (head ++ truncationMarker r.maxLine)
  | .more scan =>
    if ← r.eof.get then
      r.buf.set b; r.pos.set b.size; r.scan.set b.size
      return if p ≥ b.size then none else some (decodeLossy (b.extract p b.size))
    r.refill b p scan
    r.next

/-- What a finished child printed and how it ended. -/
structure Output where
  /-- The exit code (128 + signal when killed). -/
  exitCode : UInt32
  /-- Everything written to standard output, decoded with `decodeLossy`. -/
  stdout : String
  /-- Everything written to standard error, decoded with `decodeLossy`. -/
  stderr : String
  deriving Inhabited, Repr

/-- Read a pipe to EOF on a dedicated thread, then close it. -/
def drainTask (f? : Option Fd) : IO (Task (Except IO.Error String)) :=
  IO.asTask (prio := .dedicated) do
    let some f := f? | return ""
    try return decodeLossy (← f.readToEnd) finally f.close

/-- Run to completion, capturing stdout and stderr. `none` on timeout (the
child is killed with SIGKILL and reaped; its pipes are closed by the reader
threads once any grandchildren holding them exit). Ungated, as `spawnUngated` is: a run of a
folder's code goes through `Ideil.Rt.Permit.run`. -/
def runUngated (a : SpawnArgs) (timeoutMs? : Option Nat := none) (pollMs : Nat := 10) :
    IO (Option Output) := do
  let c ← spawnUngated { a with stdout := .piped, stderr := .piped }
  if let some f := c.stdin? then f.close
  let outT ← drainTask c.stdout?
  let errT ← drainTask c.stderr?
  let code ← match timeoutMs? with
    | none => some <$> c.wait
    | some t => do
      let deadline := (← monoMs) + t
      let mut r := none
      repeat
        if let some s ← c.tryWait then
          r := some s
          break
        if (← monoMs) ≥ deadline then break
        IO.sleep pollMs.toUInt32
      pure r
  let some code := code
    | try
        c.kill
        discard c.wait
      catch _ => pure ()
      return none
  let out := match ← IO.wait outT with | .ok s => s | .error _ => ""
  let err := match ← IO.wait errT with | .ok s => s | .error _ => ""
  return some { exitCode := code, stdout := out, stderr := err }

/-- `pgrep` by full path on macOS (never one that `PATH` or the working directory, an opened
folder, could name); by name elsewhere. -/
def pgrepCmd : String := if System.Platform.isOSX then "/usr/bin/pgrep" else "pgrep"

/-- The descendants of process `pid` (`pgrep -P`, children before their own
children, at most `depth` levels); empty when `pgrep` is missing or fails. -/
partial def descendants (pid : Nat) (depth : Nat := 6) : IO (Array Nat) := do
  if depth == 0 then return #[]
  let o? ← try runUngated { cmd := pgrepCmd, args := #["-P", toString pid] } (some 2000)
    catch _ => pure none
  let some o := o? | return #[]
  let kids := ((o.stdout.splitOn "\n").filterMap (·.trimAscii.toString.toNat?)).toArray
  let mut out := kids
  for k in kids do out := out ++ (← descendants k (depth - 1))
  return out

/-- Send `sig` (default 9, SIGKILL) to each of `pids`, collected with `descendants` before a
shutdown so that the grandchildren a worker leaves behind (`lake`, `git`) are found while still
ours. Pass 15 (SIGTERM) for a gentler first pass. -/
def killAll (pids : Array Nat) (sig : UInt32 := 9) : IO Unit := do
  for p in pids do
    try discard <| sysKill p.toUInt64 sig catch _ => pure ()

/-- Stop process `pid` (SIGSTOP, 17 on macOS), then each of its descendants the same way, a
process before its children are listed (`pgrep -P`), at most `depth` levels; every process
stopped, `pid` first. A stopped process cannot start another, so the list is the whole tree. -/
partial def stopTree (pid : Nat) (depth : Nat := 6) : IO (Array Nat) := do
  try discard <| sysKill pid.toUInt64 17 catch _ => pure ()
  if depth == 0 then return #[pid]
  -- the process is stopped, so its children stay as they are: `pgrep` may take its time (a
  -- loaded machine took more than 2 s), and one that did not answer is asked once more
  let ask : IO (Option Output) :=
    try runUngated { cmd := pgrepCmd, args := #["-P", toString pid] } (some 30000)
    catch _ => pure none
  let o? ← match ← ask with
    | some o => pure (some o)
    | none => ask
  let kids : Array Nat := match o? with
    | some o => ((o.stdout.splitOn "\n").filterMap (·.trimAscii.toString.toNat?)).toArray
    | none => #[]
  let mut out := #[pid]
  for k in kids do out := out ++ (← stopTree k (depth - 1))
  return out

/-- Ask process `pid` and every process under it to end, as a build's cancel does: the tree is
stopped (`stopTree`: none can start another meanwhile), every member gets SIGTERM, then SIGCONT (a
stopped process handles its SIGTERM once continued), and after `graceMs` every member still there
gets SIGKILL. Waits for the grace period: call it in a task. -/
def termTree (pid : Nat) (graceMs : Nat := 300) (depth : Nat := 6) : IO Unit := do
  let tree ← stopTree pid depth
  killAll tree 15
  -- SIGCONT: 19 on macOS, 18 on Linux
  killAll tree (if System.Platform.isOSX then 19 else 18)
  IO.sleep graceMs.toUInt32
  killAll tree 9

/-- End process `pid` and every process under it, also one it starts while this runs: the tree is
stopped (`stopTree`), then each member gets SIGKILL, which a stopped process takes. Listing the
children first and signalling them after (`descendants`, `killAll`) misses a child started in
between, which then runs on, holding the parent's pipes open. -/
def killTree (pid : Nat) (depth : Nat := 6) : IO Unit := do
  killAll (← stopTree pid depth)

end Ideil.Rt.IO
