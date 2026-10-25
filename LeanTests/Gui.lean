import IdeilGui.Render
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop

/-! GUI slice tests on the recording backend (no window). Run: `lake exe ideil-gui-test`. -/

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

structure Result where
  passed : Nat := 0
  failed : Nat := 0

def check (r : IO.Ref Result) (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
  if ok then r.modify fun x => { x with passed := x.passed + 1 }
  else
    r.modify fun x => { x with failed := x.failed + 1 }
    IO.eprintln s!"FAIL: {name}{if detail.isEmpty then "" else "\n  " ++ detail}"

def runs (log : Array String) : Array String := log.filter (·.startsWith "run ")

/-- Rows touched by `run` lines. -/
def runRows (log : Array String) : List Nat :=
  ((runs log).toList.filterMap fun l => ((l.splitOn " ").getD 2 "").toNat?).eraseDups

def stateOf (text : String) (cols rows : Nat) : State :=
  ({ buf := Buffer.ofString text, cols, rows } : State).ensureVisible

def main : IO UInt32 := do
  let r ← IO.mkRef ({} : Result)
  let red : Style := { fg := Color.red }
  -- 1. runs of equal style are merged; eol fills the rest of the row
  let scr := ((Screen.blank 10 2).putStr 0 0 "abc" red).putStr 0 3 "de"
  let rec_ ← Stub.new 10 2
  let b := Stub.backend rec_
  frame b none scr
  let log ← Stub.take rec_
  let want := #["begin", "run 0 0 \"abc\" fg=std 1", "run 3 0 \"de\"", "run 5 0 \"     \"",
    "run 0 1 \"          \"", "end"]
  check r "full frame: runs merged per style" (log == want) s!"{log}"
  -- reverse/bold are part of the style key
  let scr2 := (scr.putStr 1 0 "xy" { reverse := true }).putStr 1 2 "z" { reverse := true, bold := true }
  let got := ((plan none scr2).toList.take 6).drop 3
  check r "style split" (got ==
    [.run 0 1 "xy" { reverse := true }, .run 2 1 "z" { reverse := true, bold := true },
     .run 3 1 "       " {}]) s!"{repr got}"
  -- 2. a rendered editor state: gutter, text, status bar, cursor
  let st := stateOf "def x := 1\ntheorem t : True := trivial" 60 12
  let s1 := render st 60 12
  frame b none s1
  let log ← Stub.take rec_
  let col := State.textLeft
  check r "cursor placed at text start" (log.contains s!"cursor {col} 0") s!"{log}"
  check r "all rows painted on first frame" (runRows log == (List.range 12)) s!"{runRows log}"
  check r "text drawn" ((runs log).any (fun l => (l.splitOn "def x := 1").length > 1))
  check r "status bar is reverse" ((runs log).any fun l => l.startsWith "run 0 11 " && l.endsWith "reverse")
  -- 3. second frame after typing: only dirty cells
  let (st2, _) := update st (.char 'q')
  let s2 := render st2 60 12
  frame b (some s1) s2
  let log ← Stub.take rec_
  let dirtyRows := (List.range 12).filter fun i => s1.cells[i]! != s2.cells[i]!
  check r "second frame: only changed rows" (runRows log == dirtyRows) s!"{runRows log} vs {dirtyRows}"
  check r "second frame: row 0 redraws from the edit" ((runs log).any fun l => l.startsWith s!"run {col} 0 \"q")
    s!"{log}"
  check r "second frame: cursor moved" (log.contains s!"cursor {col + 1} 0")
  frame b (some s2) s2
  check r "unchanged frame: no runs" ((runs (← Stub.take rec_)).isEmpty)
  -- 4. resize and lost canvas repaint everything
  let s3 := render st2 70 14
  frame b (some s2) s3
  check r "resize: full repaint" (runRows (← Stub.take rec_) == List.range 14)
  rec_.lostRef.set true
  frame b (some s3) s3
  let log ← Stub.take rec_
  check r "lost canvas: full repaint" (log[0]? == some "begin lost" && runRows log == List.range 14)
  -- 5. key decoding
  let ctrl := Keys.ctrlBit
  let ch (c : Char) := Keys.charBit ||| c.toNat.toUInt32
  let keys := Keys.decode #[265, 264, 263, 262, 257, 259, 261, 268, 269, 266, 267, 290, 256, 258,
    ctrl ||| 83, ch 'a', ch 'é', ch '∀', ctrl ||| ch 's', 65, ctrl ||| 268, 340]
  check r "key map" (keys == #[.up, .down, .left, .right, .enter, .backspace, .delete, .home, .endKey,
    .pageUp, .pageDown, .fn 1, .esc, .tab, .ctrl 's', .char 'a', .char 'é', .char '∀', .ctrlHome])
    s!"{repr keys}"
  -- 6. the loop on the stub: keys reach the reducer, resize reaches the state, quit ends it
  let lr ← Stub.new 60 12
  let lb := Stub.backend lr
  lr.keys.set #[.char 'h', .char 'i', .enter]
  let some sh ← step lb {} { st := stateOf "" 60 12 } | check r "loop step" false; return 1
  check r "loop: typed text" (sh.st.buf.lines == #["hi", ""]) s!"{sh.st.buf.lines}"
  let log ← Stub.take lr
  check r "loop: one frame presented" (log[0]? == some "begin" && log.back? == some "end")
  lr.sizeRef.set (80, 20)
  let some sh ← step lb {} sh | check r "loop resize" false; return 1
  check r "loop: resize" (sh.st.cols == 80 && sh.st.rows == 20 && runRows (← Stub.take lr) == List.range 20)
  lr.keys.set #[.ctrl 'g']
  let some sh ← step lb {} sh | check r "loop goals" false; return 1
  check r "loop: Ctrl-G toggles goals" sh.st.showGoals
  lr.keys.set #[.ctrl 'q', .ctrl 'q']
  let quit ← step lb {} sh
  check r "loop: quit (dirty buffer, confirmed)" quit.isNone
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return if res.failed == 0 then 0 else 1
