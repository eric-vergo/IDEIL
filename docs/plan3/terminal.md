# Round 3 design: integrated terminal (packages T1, T2, T3)

Reference for packages T1–T3 of `docs/PLAN-3.md`. Written by the planning agent on 2026-10-25 from the
tree at `610d802`. Where this document and PLAN-3 differ, PLAN-3 wins.

## 0. Verified ground truth that shapes the design

- `Ideil/Rt/IO.lean`: `Fd {fd : UInt64}`, `Fd.readSome` (one `read(2)`, blocks), `Fd.writeAll`, `Child {pid, status : IO.Ref (Option UInt32)}` with `tryWait/wait/kill`, `environ/getEnv`, `monoMs`. No poll, no pty. `c/ideil_sys.c` is 99 lines (full), so all pty code goes to a new `c/ideil_pty.c`.
- `App.run.readInput` (`Ideil/UI/App.lean:420-427`) does one `Fd.readSome ⟨0⟩ 4096` per tick (VMIN=0/VTIME=1 → ≤ 100 ms); an empty chunk is what flushes a pending bare Esc in `Input.Decoder.feedEvents`. `tickOnce` (`App.lean:356-367`) is shared by both shells (`IdeilGui.step` calls it with the GUI's `readInput`), and `drainJobs` is the one-shot inbox.
- Dispatch: `updateCore` (drops Shift-Tab at `Update.lean:218`) → `keyEvent` (modes) → `dispatchKey` (overlays, `navPopupKey`, find bar) → `commandKey` (chord, `KeyMap.lookup`, `modKey`, alt replay) → `baseKey` (`normalKey | panelKey | treeKey | paneKey`). `panelKey` (`RunPanel.lean:295`) eats Left/Right/Up/Down/Enter when `focus == .panel`, so the terminal must capture in `dispatchKey`'s `none` branch, before `navPopupKey`.
- Panel: `PanelTab | build | problems | references`; exhaustive matches in `PanelState.tabLabels/listPos/select`, `Panel.draw` (header `rc.y`, body `rc.h - 1` rows, only caller `View.drawPanel`), `nextPanelTab`, `panelListSize`, `panelListEnter`. Visibility is `build.visible`; height `Layout.panelHeight` (hidden under 12 rows; `prefs.panelRows` from the header drag). At 80x24 the panel is 8 rows at y=14: header row 14, body rows 15..21.
- `render` (`View.lean:489-523`) sets `cursor` from the editor/prompt/quick pick/find only. `update` (`Update.lean:242-246`) already does a post-reduce comparison (title) — the resize push follows that pattern.
- GUI: `c/ideil_gui.c` `_poll` ORs Ctrl and Super into bit 24 (bits 25 Shift, 26 Alt, 30 char; bit 27 free). `Keys.ofKeyCode` maps letters with ctrl to `.ctrl c`; `Mods` is compared with `==` in tests but `Binding.matches` only reads `shift/alt/ctrl`, so a defaulted extra field is safe. `IdeilGui.zoomEvents` takes Ctrl-=/-/0 before the reducer; `present` renders every frame already.
- `Mods`/`Event`/`Key` derive `Repr, BEq`; `Cmd`/`AppJob`/`AppMsg` derive `Repr, BEq, Inhabited`; Lean 4.35 has `BEq ByteArray` and no `Repr ByteArray` → a `Bytes` wrapper with manual instances.
- Decoder tests (`LeanTests/Unit.lean:1354-1382`) never decode `CSI 2~`, 0x1c or 0x1e, so `Key.insert`, `.ctrl '\\'`, `.ctrl '^'` can be added without breaking them. `Key` matches elsewhere all have `| _` fallbacks.
- Tests: `tests/pty/harness_py.py` `App` sets `TERM=xterm-256color`, `IDEIL_COLORS=16`, `IDEIL_RECOVERY/RECENT=off`, `IDEIL_INFOVIEW_AUTO=off`, `cwd=ROOT`; `Scenario.env` applies to `open`; `_TOKEN` regex `<[A-Za-z0-9\]-]+>` cannot name a backtick key, so a new name like `<A-Grave>` is needed. `LeanTests/Unit.lean` reads fixtures relative to the repo root. `lakefile.lean:20-31` registers `ideil_sys_o` and `libideil_c`.
- pyte 0.8.2 + pexpect 4.9 + wcwidth are installed in `~/Library/Python/3.14/lib/python/site-packages`.

## 1. Architecture

```
            Cmd.io (.spawnShell | .ptyInput | .ptyResize | .ptyKill)
 reducer  ───────────────────────────────────────────────────────▶  shell (App.runCmd)
 State.term : TerminalState {vt : VtScreen, scroll, alive, exit?, ...}       │ Shell.term? : Option TermConn {id, pty : Pty}
   ▲ Event.app (.ptySpawned | .ptyOutput id Bytes | .ptyExited id code)       │
   └──────────────────────────────────────────────────────────────  App.drainTerminal (in tickOnce, both shells)
                                                                              │ poll(master, 0) → readSome → .ptyOutput
 c/ideil_pty.c: ideil_pty_spawn (openpt/grantpt/unlockpt/fork/setsid/TIOCSCTTY/execve),
                ideil_pty_resize (TIOCSWINSZ), ideil_pty_poll (poll(2) → ready mask)
```

- All policy in Lean: argv/env building, PATH lookup, write queue/backpressure, EOF/EIO → exit, resize comparison, VT parsing, rendering, key encoding.
- The TUI's `readInput` becomes a `poll` on `#[stdin] ++ sh.wakeFds` with the 100 ms timeout: a ready pty master ends the tick early so shell echo is not delayed by the stdin read; semantics of the tick (resize check, empty-chunk Esc flush) are preserved.
- One terminal (`id = 1`), ids threaded through every `Cmd`/`AppMsg` for later multiples.

## 2. Package T1: pty + poll shim, Lean binding, key encoder, GUI Cmd bit, TUI poll read

**Owned files**: new `c/ideil_pty.c`, new `Ideil/Rt/Pty.lean`, new `Ideil/Term/Encode.lean`, `Ideil/Term/Input.lean` (additive), `IdeilGui/Keys.lean`, `c/ideil_gui.c` (one line), `Ideil/UI/App.lean` (only `Shell.wakeFds` + `readInput` + the `Fd` import), `lakefile.lean`, `docs/PURITY.md`, `LeanTests/Unit.lean` (new `encodeTests`, `ptyTests`), `LeanTests/GuiFeatures.lean` (one cmd-bit check), `docs/decisions/WP3-T1-pty.md`, `tests/pty/harness_py.py` + `tests/harness/keys.mjs` + `tests/scenarios/README.md` (two key names: `<Ins>` = `\x1b[2~`, `<A-Grave>` = `` \x1b` ``).

### 2.1 `c/ideil_pty.c` (target < 80 lines)

```c
/* #[master_fd, pid]; prog absolute; argv/envp arrays; cwd "" = inherit */
LEAN_EXPORT lean_obj_res ideil_pty_spawn(b_lean_obj_arg prog, b_lean_obj_arg argv, b_lean_obj_arg envp,
    b_lean_obj_arg cwd, uint32_t cols, uint32_t rows, lean_obj_arg w);
LEAN_EXPORT lean_obj_res ideil_pty_resize(uint64_t fd, uint32_t cols, uint32_t rows, lean_obj_arg w); /* TIOCSWINSZ on the master */
/* fds[i] = fd | (events << 32), events: 1 POLLIN, 2 POLLOUT; result bit i set when ready (HUP/ERR count as ready); EINTR → 0; ≤ 64 fds */
LEAN_EXPORT lean_obj_res ideil_pty_poll(b_lean_obj_arg fds, uint32_t timeout_ms, lean_obj_arg w);
```

`ideil_pty_spawn` steps, in order: build `av`/`ev` with `calloc` (before fork); `m = posix_openpt(O_RDWR|O_NOCTTY)`; `fcntl(m, F_SETFD, FD_CLOEXEC)` immediately; `grantpt`, `unlockpt`, `ptsname_r(m, buf, sizeof buf)`; `s = open(buf, O_RDWR|O_NOCTTY)`; `ioctl(s, TIOCSWINSZ, &ws)`; termios on `s`: `tcgetattr`, `c_iflag |= IUTF8`, `c_cc[VERASE] = 0x7f`, `tcsetattr(TCSANOW)`; `pid = fork()`. Child (async-signal-safe only): `setsid()`; `ioctl(s, TIOCSCTTY, 0)`; `dup2(s, 0/1/2)`; `if (s > 2) close(s)`; `close(m)`; `sigprocmask(SIG_SETMASK, &empty)`; `signal(SIG_DFL)` for HUP INT QUIT TERM PIPE CHLD TSTP TTIN TTOU; `if (cwd[0]) chdir(cwd)`; `execve(prog, av, ev)`; `_exit(127)`. Parent: `close(s)`, `free`, return `#[m, pid]`; on `fork < 0` close both and `ERR`. `posix_spawn` + `POSIX_SPAWN_SETSID` is not enough: without `TIOCSCTTY` there is no controlling tty, so the line discipline has no foreground process group and Ctrl-C never becomes SIGINT (node-pty needs its `spawn-helper` for the same reason).

`lakefile.lean`: `target ideil_pty_o` (copy of `ideil_sys_o` with `ideil_pty.c`), `libideil_c` gets `o3`. `docs/PURITY.md`: three function rows + a "C files" row.

### 2.2 `Ideil/Rt/Pty.lean`

```lean
namespace Ideil.Rt
open Ideil.Rt.IO

@[extern "ideil_pty_spawn"] opaque sysPtySpawn (prog : @& String) (argv envp : @& Array String)
    (cwd : @& String) (cols rows : UInt32) : IO (Array UInt64)
@[extern "ideil_pty_resize"] opaque sysPtyResize (fd : UInt64) (cols rows : UInt32) : IO Unit
@[extern "ideil_pty_poll"] opaque sysPoll (fds : @& Array UInt64) (timeoutMs : UInt32) : IO UInt64

inductive PollReq | input | output deriving BEq, Repr
def poll (fds : Array (Fd × PollReq)) (timeoutMs : Nat) : IO (Array Bool)

structure Pty where
  master : Fd
  child : Child                     -- reuse tryWait/wait/kill (status ref)
  cols : Nat
  rows : Nat
  /-- Bytes not yet accepted by the master (its input queue is small); `flush` drains it. -/
  outQ : IO.Ref ByteArray

namespace Pty
def spawn (prog : System.FilePath) (args : Array String) (env : Array (String × String))
    (cwd : System.FilePath) (cols rows : Nat) : IO Pty      -- prog absolute (resolveProgram); env = full child environment
def resolveProgram (name : String) : IO (Option System.FilePath)
def resize (p : Pty) (cols rows : Nat) : IO Pty
/-- Queue `b`, then write as much as the master accepts now (poll `output` 0 ms, one `sysWrite` per ready
poll, at most 16 rounds); never blocks. Call `flush` each tick while `pending p > 0`. -/
def write (p : Pty) (b : ByteArray) : IO Unit
def flush (p : Pty) : IO Unit
def pending (p : Pty) : IO Nat
/-- `some bytes` when readable now, `some .empty` when nothing is ready, `none` at EOF (empty read or EIO). -/
def readAvailable (p : Pty) (max : Nat := 65536) : IO (Option ByteArray)
def tryWait (p : Pty) : IO (Option UInt32) := p.child.tryWait
/-- Close the master (SIGHUP to the session), give the child `graceMs`, then SIGKILL and reap. -/
def close (p : Pty) (graceMs : Nat := 100) : IO UInt32
end Pty
```

No non-blocking fd mode anywhere: readiness comes from `poll`, so `sysRead`/`sysWrite` on a ready fd return immediately.

### 2.3 `Ideil/Term/Encode.lean` (pure, imports `Ideil.Term.Input`)

```lean
structure TermModes where
  appCursor : Bool := false        -- DECCKM: arrows/Home/End as SS3 (`ESC O A`) when unmodified
  bracketedPaste : Bool := false   -- 2004: paste wrapped in `CSI 200~` … `CSI 201~`
namespace Encode
def modParam (m : Mods) : Nat := 1 + (if m.shift then 1 else 0) + (if m.alt then 2 else 0) + (if m.ctrl then 4 else 0)
def key (k : Key) (m : Mods) (modes : TermModes := {}) : ByteArray     -- empty for `.unknown`
def paste (text : String) (modes : TermModes) : ByteArray             -- bracketed when on; else `\n` → `\r`
```

Table (`m` = `modParam`, `alt` adds an `ESC` prefix where no CSI form exists): `.char c` → UTF-8 (ctrl+letter in the GUI → control byte); `.ctrl c` → `a..z` → `c - 0x60`, `' '`→0, `'['`→0x1b, `'\\'`→0x1c, `']'`→0x1d, `'^'`→0x1e, `'/'`,`'_'`→0x1f; `.enter`→`\r`; `.tab`→`\t`, shift → `CSI Z`; `.backspace`→0x7f, ctrl → 0x08; `.esc`→0x1b; `.delete`→`CSI 3~`/`CSI 3;m~`; `.insert`→`CSI 2~`; `.pageUp/Down`→`CSI 5~`/`6~` (`CSI 5;m~`); `.up/down/right/left/home/endKey` → `CSI A..D/H/F` (appCursor: `ESC O x`), with mods `CSI 1;m X`; `.ctrlHome/End` → `CSI 1;5H/F`; `.fn 1..4` → `ESC O P..S` / `CSI 1;m P..S`; `.fn 5..12` → `CSI 15/17/18/19/20/21/23/24 ~` (`CSI n;m~`); `.paste` → `paste`; `.unknown` → empty.

Decoder additions in `Input.lean` (all additive): `Key.insert`; `CSI 2~` → `.insert`; bytes `0x1c` → `.ctrl '\\'`, `0x1e` → `.ctrl '^'`. `Mods` gains `cmd : Bool := false` ("GUI only: the Cmd key was held; `ctrl` is set for both so the key map is unchanged"). `GuiKeys`: `cmdBit := 0x8000000` (bit 27); `ofKeyCode`: `260 → .insert`, `92 (KEY_BACKSLASH) with ctrl → .ctrl '\\'`, `96 (KEY_GRAVE) with ctrl or alt → .char '`'`. `c/ideil_gui.c:66-68`: `| (IsKeyDown(KEY_LEFT_SUPER) || IsKeyDown(KEY_RIGHT_SUPER) ? 1u << 27 : 0)`; bit 24 unchanged.

Round-trip unit test: for every `(k, m)` of a generated table, `Input.decodeStringEv (String.fromUTF8! (Encode.key k m {}))` must be `#[.key k' m']` with `k' == k` and `m'` equal to `m` modulo the documented lossy cases (`.ctrl c`: decoder leaves `ctrl := false`; Ctrl-Backspace 0x08 decodes to plain `.backspace`; `.ctrlHome/End` decode as `.home {ctrl}`, compare via `Event.toKey?`). Plus `appCursor` arrows decode through `ss3Key`, and `paste` round-trips through `findPasteEnd`.

### 2.4 TUI `readInput` (App.lean)

`Shell.wakeFds : Array Fd := #[]` (T3: the pty master). `readInput`: `ready ← poll (#[(⟨0⟩, .input)] ++ wakeFds…) 100`; if `ready[0]!` read stdin else `chunk := .empty`; the decoder ref becomes `(Decoder × lastStdinMs)` and an empty chunk is fed only when stdin has been idle ≥ 50 ms (so a pty burst between the two writes of a split `ESC [ A` does not flush a false bare Esc). Resize check unchanged.

### 2.5 T1 tests and acceptance
- Unit: `encodeTests` (round trips, ~12 checks); `ptyTests`: `Pty.spawn "/bin/echo" #["hi"]` → poll/`readAvailable` loop collects `"hi\r\n"` then `none`, `tryWait = some 0`; `Pty.spawn "/bin/sh" #["-c", "stty size; cat"] … 80 25` → first line `25 80`, `write "abc\n"` echoes `abc`; `close` reaps; `poll #[]` with timeout 10 returns in ≥ 10 ms; a 200 KB `write` does not block (`pending > 0` then drains against `cat`).
- GUI stub: `Keys.decodeEvents #[67 ||| ctrlBit ||| cmdBit]` → `.key (.ctrl 'c') {ctrl, cmd := true}`; without bit 27 → `cmd := false`.
- `tests/pty` suite unchanged and green; `purity-check` green with the new rows; `lake build --wfail`.

## 3. Package T2: VT emulator `Ideil/Term/Vt.lean` (pure; parallel with T1)

**Owned files**: new `Ideil/Term/Vt.lean`, new `scripts/gen-vt-fixtures.py`, new `tests/fixtures/vt/*.bin` + `*.txt`, `LeanTests/Unit.lean` (`vtTests`), `docs/decisions/WP3-T2-vt.md`.

### 3.1 Types

```lean
namespace Ideil.Term.Vt
inductive PState | ground | escape | escInter | csi | osc | oscEsc | str | strEsc   -- str: DCS/SOS/PM/APC, consumed to ST
structure Parser where
  state : PState := .ground
  params : Array Nat := #[]         -- ≤ 16 entries, each saturates at 65535; an empty param is 0
  cur : Option Nat := none
  colon : Array Bool := #[]         -- param i was introduced by ':' (SGR 38:2::r:g:b)
  priv : Bool := false              -- '?' (also '>' / '=' recorded in `lead`)
  lead : UInt8 := 0
  inter : Array UInt8 := #[]        -- ≤ 2 intermediates
  osc : ByteArray := .empty         -- ≤ 4096 bytes kept
  utf8 : ByteArray := .empty        -- partial multibyte sequence carried across `feed` calls
structure Cursor where
  row : Nat := 0; col : Nat := 0; style : Style := {}
  wrapPending : Bool := false       -- DECAWM deferred wrap
  origin : Bool := false            -- DECOM, saved by DECSC
  graphics : Bool := false          -- ESC ( 0 : DEC special graphics
structure Modes where
  autoWrap : Bool := true; insert : Bool := false; lnm : Bool := false; appCursor : Bool := false
  cursorVisible : Bool := true; bracketedPaste : Bool := false; altScreen : Bool := false
  mouse : Nat := 0; mouseSgr : Bool := false; focusEvents : Bool := false; cursorShape : Nat := 0
structure VtScreen where
  cols : Nat; rows : Nat
  grid : Array (Array Cell)
  cur : Cursor := {}
  saved : Option Cursor := none
  mainSaved : Option (Array (Array Cell) × Cursor × Option Cursor) := none  -- main grid while on the alt screen
  scrollTop : Nat := 0; scrollBottom : Nat
  tabStops : Array Bool
  modes : Modes := {}
  title : String := ""
  scrollback : Array (Array Cell) := #[]; scrollbackCap : Nat := 2000
  pendingReplies : ByteArray := .empty      -- DSR / DA answers; the owner writes them to the pty
  bell : Bool := false; dirty : Bool := true
  parser : Parser := {}
def VtScreen.new (cols rows : Nat) (scrollbackCap : Nat := 2000) : VtScreen
def feed (vt : VtScreen) (b : ByteArray) : VtScreen
def resize (vt : VtScreen) (cols rows : Nat) : VtScreen
def takeReplies (vt : VtScreen) : VtScreen × ByteArray
def maxScroll (vt : VtScreen) : Nat := vt.scrollback.size
def render (vt : VtScreen) (off : Nat) : Array (Array Cell)       -- with `off > 0` the last `off` scrollback rows precede the grid
def cursorPos? (vt : VtScreen) (off : Nat) : Option (Nat × Nat)   -- none when DECTCEM hid it or scrolled
def rowText (vt : VtScreen) (r : Nat) : String
def termModes (vt : VtScreen) : TermModes
```

### 3.2 Semantics to pin (xterm; pyte where the two agree)
- Printable: UTF-8 decoded across chunks; invalid byte → U+FFFD; C1 bytes are never controls. `charWidth` 0 → dropped; width 2 writes `ch` + a `cont` cell and never straddles the last column. Deferred wrap: writing the last column sets `wrapPending`; the next printable with `autoWrap` does CR + LF first. CR/BS/CUP/any cursor motion clear `wrapPending`. IRM shifts the row right. Erase colour (BCE): erased cells are `{ ch := ' ', style := { bg := cur.style.bg } }`.
- C0 executed inline even inside CSI/OSC: BEL → `bell`; BS; HT; LF/VT/FF → index (LNM: also CR); CR; CAN/SUB abort the sequence; ESC restarts.
- Index at `scrollBottom` scrolls the region up; when the region is the whole screen and not `altScreen`, the dropped top row goes to `scrollback`. RI at `scrollTop` scrolls down. SU/SD: region only.
- CSI: CUU/CUD/CUF/CUB, CNL/CPL, CHA/HPA, CUP/HVP (origin-aware), CHT, ED 0-3 (3 clears scrollback), EL 0-2, IL/DL, DCH, SU/SD, ECH, CBT, REP, DA (`CSI ?62;22c`; `>c` → `CSI >0;0;0c`), VPA, TBC, SM/RM (4, 20; `?` 1 7 12 25 47 1047 1048 1049 1000 1002 1003 1004 1006 2004), SGR, DSR (5 → `CSI 0n`, 6 → `CSI r;cR`; `?6n`), DECSTBM, SCOSC/SCORC, window op 18 → `CSI 8;rows;colst`, DECSCUSR (recorded), ICH. Unknown finals consumed.
- SGR: 0; 1; 3; 4 (`4:n`); 7; 22/23/24/27; 30-37 `.std`; 39/49; 90-97 `.bright`; 40-47 `.std`; 100-107 → `.idx (8 + n)`; 38/48 with `5;n` → `.idx`, `2;r;g;b` → `.rgb`, colon forms; 2/5/8/9 ignored.
- 1049 h: save cursor, keep the main grid in `mainSaved`, switch to a cleared alt grid; 1049 l: restore both. 47/1047 switch without the cursor save; 1048 saves/restores the cursor only.
- ESC: 7/8, D, E, H, M, c (RIS: everything reset except `scrollback` and `title`), `( 0` / `( B` (graphics map `j k l m n q t u v w x` → `┘ ┐ ┌ └ ┼ ─ ├ ┤ ┴ ┬ │`), `=`/`>` ignored, `# 8` DECALN, `\` ST. OSC terminated by BEL or ST: 0/2 set `title`; others consumed. DCS/APC/PM/SOS consumed to ST.
- Caps: 16 params, params saturate at 65535, 4096 OSC bytes, 2 intermediates; counts clamped to the grid.

### 3.3 Fixtures and oracle
- `scripts/gen-vt-fixtures.py` (`python3 -I`): records each program through a real pty at a fixed size, writes `tests/fixtures/vt/<name>.bin`, and for pyte-safe cases runs `pyte.Screen(cols, rows)` + `ByteStream.feed` and writes `<name>.txt` (first line `cols rows`, then `display` rows). Programs: `ls -G` (`CLICOLOR_FORCE=1`), `git log --color=always -5 --oneline`, a `zsh -f` prompt typing `echo hi`, `/usr/bin/vim -u NONE -c q` (1049 enter/exit).
- Hand-written expectations (`_hand` suffix) where pyte is weaker: SU/SD inside a region, 1049 restore, `PROMPT_SP` deferred wrap, ICH/DCH/ECH/IL/DL, IRM, RI at the top, colon SGR, wide chars at the right margin, a combining mark, an OSC split across chunks, DSR reply bytes.
- Lean `vtTests`: feed each fixture in chunk sizes 1, 7, 64, 4096 and whole; every `render 0` must equal the whole-feed result and `rowText` rows must equal the `.txt` rows (trailing blanks stripped). Throughput: 1 MB synthesized coloured output at 80x24 feeds in < 500 ms; scrollback stays ≤ cap + 256.

Ordering inside T2: parser + printable/C0/CUP/ED/EL/SGR + render first, then region/IL/DL/ICH/DCH/alt screen/DSR, then the generator and fixtures.

## 4. Package T3: panel integration (after T1 and T2)

**Owned files**: new `Ideil/UI/Terminal.lean` (pure), new `Ideil/UI/RunTerminal.lean`, `Ideil/UI/Panel.lean`, `Ideil/UI/RunPanel.lean` (exhaustive matches), `Ideil/UI/State.lean` (`AppJob`, `State.term`), `Ideil/UI/AppMsg.lean`, `Ideil/UI/Commands.lean`, `Ideil/UI/KeyMap.lean`, `Ideil/UI/Run.lean`, `Ideil/UI/Update.lean`, `Ideil/UI/View.lean`, `Ideil/UI/App.lean` (shell side), `LeanTests/Unit.lean` (`termTests`), `LeanTests/GuiFeatures.lean`, new scenarios `50_terminal_echo.txt`, `51_terminal_resize_scroll.txt`, `52_terminal_focus_keys.txt`, `tests/scenarios/README.md`, `docs/decisions/WP3-T3-terminal-panel.md`.

### 4.1 Types

```lean
-- Ideil/UI/AppMsg.lean
structure Bytes where data : ByteArray deriving Inhabited
instance : BEq Bytes := ⟨fun a b => a.data == b.data⟩
instance : Repr Bytes := ⟨fun b _ => s!"<{b.data.size} bytes>"⟩
inductive AppMsg where … | ptySpawned (id : Nat) (ok : Bool) (err : String) | ptyOutput (id : Nat) (bytes : Bytes) | ptyExited (id : Nat) (code : UInt32)
-- Ideil/UI/State.lean
inductive AppJob where … | spawnShell (id : Nat) (cwd : System.FilePath) (cols rows : Nat) | ptyInput (id : Nat) (bytes : Bytes) | ptyResize (id : Nat) (cols rows : Nat) | ptyKill (id : Nat)
-- Ideil/UI/Terminal.lean
structure TerminalState where
  id : Nat := 1; vt : Vt.VtScreen := Vt.VtScreen.new 80 7; scroll : Nat := 0
  alive : Bool := false; spawnRequested : Bool := false; exit? : Option UInt32 := none; cwd : System.FilePath := ""
namespace Terminal
def bodyRect (l : Layout) : Rect := ⟨l.panel.x, l.panel.y + 1, l.panel.w, l.panel.h - 1⟩
def keyBytes (t : TerminalState) (k : Key) (m : Mods) : ByteArray := Encode.key k { m with cmd := false } t.vt.termModes
def exitLine (code : UInt32) : String := s!"[process exited {code}] press Enter to restart"
def draw (scr : Screen) (t : TerminalState) (rc : Rect) (th : Theme) : Screen
def cursor? (t : TerminalState) (rc : Rect) : Option (Nat × Nat)
-- Panel: inductive PanelTab | build | problems | references | terminal
```

`State.term : TerminalState := {}`; `Command.toggleTerminal` ("View: Toggle Terminal"), `killTerminal` ("Terminal: Kill Shell"); `KeyMap.table` gains `Alt-\`` (TUI, `ESC \``, harness `<A-Grave>`) and `Ctrl-\`` (`gui := true`). Why Alt-`: it decodes in every terminal, zsh/bash bind nothing to it, F11 is Show Desktop on macOS, Ctrl-` is 0x00 in a terminal, and chords are unreachable from inside the terminal.

### 4.2 Reducer (`Ideil/UI/RunTerminal.lean`)

```lean
def termVisible (s : State) : Bool := s.build.visible && s.panel.tab == .terminal && (layout s).panel.h > 0
def termCaptures (s : State) : Bool := s.mode == .normal && s.overlay.isNone && s.focus == .panel && s.termVisible
def termPassThrough (s : State) (k : Key) (m : Mods) : Bool :=
  m.cmd || (match KeyMap.lookup .panel (.key k m) with
    | some c => [Command.focusNext, .focusPrev, .quit, .toggleTerminal, .zoomIn, .zoomOut, .zoomReset].contains c
    | none => false)
def termKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd)   -- alive: scroll := 0, `.io (.ptyInput id ⟨keyBytes⟩)`; exited: Enter → spawn
def termMsg (s : State) (m : AppMsg) : Option (State × Array Cmd)          -- ptyOutput: feed, scroll 0, replies → ptyInput; ptyExited; ptySpawned
def termMouse (s : State) (m : Mouse) : Option (State × Array Cmd)         -- wheel over the body: scroll ±3 (alt screen: 3× Up/Down bytes); press: focus panel
def toggleTerminal (s : State) : State × Array Cmd
def spawnTerminal (s : State) : State × Array Cmd                          -- cwd := tree.root else active file's dir; body size from layout; message when rows < 12
def termSync (s : State) : State × Array Cmd                               -- after every update: resize when the body size differs
def RunTerminal.handle : Command → State → Option (State × Array Cmd)
```

Hooks: `Update.dispatchKey` `| none =>` branch tries `termKey` first; `updateCore`: Shift-Tab passthrough when `termCaptures`, `.app m` tries `termMsg`, `.mouse m` tries `termMouse` before `p4Mouse`; `update` runs `termSync` after `treeKick`; `toggleTerminal` hides when captured, else shows + focuses + spawns; `View.render` sets the cursor from `Terminal.cursor?` when the terminal is focused (hidden when DECTCEM off); `View.drawPanel` passes `s.term`; `Command.handlers`: `RunTerminal.handle` before `RunCore.handle`.

### 4.3 Shell side (`App.lean`)

`TermConn {id, pty}`, `Shell.term? : Option TermConn`. `runCmd`: `.spawnShell` (program `IDEIL_SHELL` else `SHELL` else `/bin/zsh`; args `IDEIL_SHELL_ARGS` split on spaces when set, else `#["-l"]`; env = `environ` minus `TERM_PROGRAM`, `TERM_PROGRAM_VERSION`, `TERM_SESSION_ID`, `IDEIL_SHELL*`, plus `TERM=xterm-256color`, `COLORTERM=truecolor`, `IDEIL=1`; synchronous spawn; `wakeFds := #[master]`; push `.ptySpawned`), `.ptyInput` → `pty.write`, `.ptyResize` → `pty.resize`, `.ptyKill` → `closeTerminal`. `drainTerminal` in `tickOnce` after `drainJobs`: `flush` when pending; up to 4 × `readAvailable` (≤ 256 KB per tick) → `.ptyOutput`; `none` → `close 100` → `.ptyExited`. Quit paths close the terminal.

### 4.4 Tests
- Unit `termTests`: toggle → tab/focus/`spawnShell 1 _ 80 7` at 80x24; output renders on rows 15/16 with the cursor at `(16, 2)`; `x` → `ptyInput "x"`; Shift-Tab → `CSI Z`; Esc → 0x1b (panel stays); F6 → focus editor; Ctrl-Q → `.quit`; Ctrl-C → 0x03; Ctrl-C with cmd → copy; header drag → `ptyResize`; resize → `ptyResize`; hiding emits none; `ptyExited 1 0` → exit line, Enter → spawn; wheel scrolls; DSR → `ptyInput` reply.
- GUI stub: output bytes render into panel cells; cursor in the body.
- Scenarios (`env IDEIL_SHELL=/bin/zsh`, `env IDEIL_SHELL_ARGS=`, `env HOME=$TMP`, `env ZDOTDIR=$TMP`, `write $TMP/.zshrc PS1='$ '\nsetopt no_prompt_sp\nPROMPT_EOL_MARK=\n`): `50_terminal_echo` (`echo hi`), `51_terminal_resize_scroll` (`seq 1 40`, wheel via `raw \e[<64;10;18M`, `[-9]` marker, `resize 100 30` + `echo $COLUMNS`), `52_terminal_focus_keys` (`/bin/sh` with `BASH_SILENCE_DEPRECATION_WARNING=1`: `sleep 5` + Ctrl-C, Esc stays, F6 then typing reaches the editor, Ctrl-Q confirm).

## 5. Sequencing, risks, out of scope

T1 (~80 min) ∥ T2 (~90 min, critical path) → T3 (~90 min). Risks: job control/SIGHUP (setsid + TIOCSCTTY; close master on quit); zsh rc noise (tests isolate; `-l` runs `/etc/zprofile`); idle CPU (TUI poll 100 ms; GUI `poll(0)` per frame); output bursts (≤ 256 KB/tick); `lake build` in the terminal while F7 builds (Lake lock; document); Esc latency ≤ 100 ms in the TUI; TUI copy/paste via Shift-drag; `Bytes` avoids `Array UInt8` copies. Out of scope: multiple terminals/splits, OSC 8 links, images, mouse reporting into the shell, scrollback persistence/search, blink/dim/strike, keypad application mode, Kitty keyboard protocol.
