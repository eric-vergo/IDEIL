import Ideil.UI.Update
import Ideil.UI.View
import Ideil.Term.Ansi
import Ideil.Project.Build
import Ideil.Project.Setup
import Ideil.Lang.Lex

/-! Reducer, decoder and view unit tests. Run: `lake exe ideil-test`. -/

open Ideil.Core Ideil.Term Ideil.UI

def feed (s : State) (ks : List Key) : State × Array Cmd :=
  ks.foldl (fun (s, cs) k => let (s', c) := updateKey s k; (s', cs ++ c)) (s, #[])

def typeStr (s : State) (t : String) : State := (feed s (t.toList.map Key.char)).1

structure Result where
  passed : Nat := 0
  failed : Nat := 0

def check (r : IO.Ref Result) (name : String) (ok : Bool) : IO Unit := do
  if ok then r.modify fun x => { x with passed := x.passed + 1 }
  else
    r.modify fun x => { x with failed := x.failed + 1 }
    IO.eprintln s!"FAIL: {name}"

/-! WP-L1: the Lean lexer (`Ideil.Lang.Lex`). -/

open Ideil.Lang in
def lexSpans (line : String) (st : Lex.State := .normal) : Array Lex.Span := (Lex.scanLine st line).1

open Ideil.Lang in
def lexKinds (line : String) (st : Lex.State := .normal) : List Lex.Kind :=
  (lexSpans line st).toList.map (·.kind)

open Ideil.Lang in
/-- Lex a whole buffer, threading the state; returns the span count and the final state. -/
@[noinline] def lexAll (lines : Array String) : IO (Nat × Lex.State) := do
  let mut st := Lex.State.normal
  let mut n := 0
  for l in lines do
    let (sp, st') := Lex.scanLine st l
    n := n + sp.size
    st := st'
  return (n, st)

open Ideil.Lang Lex in
def lexTests (r : IO.Ref Result) : IO Unit := do
  -- nested block comment across three lines
  let (s1, e1) := scanLine .normal "/- a /- b"
  let (s2, e2) := scanLine e1 "-/ c"
  let (s3, e3) := scanLine e2 "-/ def"
  check r "lex nested comment" (e1 == .blockComment 2 false && e2 == .blockComment 1 false &&
    e3 == .normal && s1 == #[⟨0, 9, .comment⟩] && s2 == #[⟨0, 4, .comment⟩] &&
    s3 == #[⟨0, 2, .comment⟩, ⟨3, 6, .keyword⟩] && (scanLine .normal "/- a /- b -/ c -/ x").2 == .normal)
  check r "lex doc comment" (lexKinds "/-- doc -/ def" == [.docComment, .keyword] &&
    lexKinds "/-! mod -/" == [.docComment] && (scanLine .normal "/-- open").2 == .blockComment 1 true &&
    lexKinds "/- plain -/" == [.comment])
  -- strings: escapes, a literal newline, `\` continuation
  let (q1, qe1) := scanLine .normal "x := \"a\\\"b\\\\ \\n"
  let (q2, qe2) := scanLine qe1 "c\" ++ y"
  check r "lex string newline" (qe1 == .string false 0 && q1.back? == some ⟨5, 15, .string⟩ &&
    qe2 == .normal && q2.toList.map (·.kind) == [.string, .symbol, .symbol, .ident] &&
    q2[0]! == ⟨0, 2, .string⟩ && (scanLine .normal "\"abc\\").2 == .string false 0 &&
    lexKinds "\"-- not a comment\" -- but this is" == [.string, .comment])
  check r "lex interpolation" (lexKinds "s!\"a{f x}b\"" ==
      [.string, .interp, .ident, .ident, .interp, .string] &&
    (lexSpans "s!\"a{f x}b\"")[0]! == ⟨0, 4, .string⟩ &&
    lexKinds "s!\"{{x}} {g {a := 1}}\"" == [.string, .interp, .ident, .symbol, .ident, .symbol,
      .symbol, .number, .symbol, .interp, .string] &&
    (scanLine .normal "m!\"a {f").2 == .string true 1 &&
    lexKinds "x}\"" (.string true 1) == [.ident, .interp, .string])
  check r "lex raw string" (lexSpans "r#\"a \"q\" b\"# x" == #[⟨0, 12, .string⟩, ⟨13, 14, .ident⟩] &&
    (scanLine .normal "r#\"open").2 == .rawString 1 && lexKinds "r\"\\\"" == [.string])
  check r "lex prime vs char" (lexSpans "h' 'a' x'' '\\n'" ==
    #[⟨0, 2, .ident⟩, ⟨3, 6, .char⟩, ⟨7, 10, .ident⟩, ⟨11, 15, .char⟩])
  check r "lex numbers" (lexSpans "0x1F 1.5e3 x1 2" ==
    #[⟨0, 4, .number⟩, ⟨5, 10, .number⟩, ⟨11, 13, .ident⟩, ⟨14, 15, .number⟩])
  check r "lex guillemets and dotted" (lexSpans "«a b»" == #[⟨0, 5, .ident⟩] &&
    lexSpans "Nat.«a b».succ" == #[⟨0, 3, .ident⟩, ⟨4, 9, .ident⟩, ⟨10, 14, .ident⟩] &&
    lexKinds "α₁ := β" == [.ident, .symbol, .symbol, .ident])
  check r "lex hash command" (lexSpans "#eval 1" == #[⟨0, 5, .hashCommand⟩, ⟨6, 7, .number⟩] &&
    (lexSpans "  #check x")[0]! == ⟨2, 8, .hashCommand⟩ &&
    lexKinds "#[1]" == [.symbol, .symbol, .number, .symbol] &&
    !(lexKinds "def a := #eval").contains .hashCommand)
  let (a1, ae1) := scanLine .normal "@[simp,"
  let (a2, ae2) := scanLine ae1 "  norm_cast] theorem"
  check r "lex attribute two lines" (ae1 == .attribute 1 && a1 == #[⟨0, 7, .attribute⟩] &&
    ae2 == .normal && a2 == #[⟨2, 12, .attribute⟩, ⟨13, 20, .keyword⟩] &&
    lexKinds "@[simp, norm_cast] lemma" == [.attribute, .keyword])
  check r "lex keyword and sorry" (lexKinds "theorem t : True := by sorry" ==
    [.keyword, .ident, .symbol, .ident, .symbol, .symbol, .keyword, .sorry] &&
    lexKinds "admit stop fun λ ∀ ∃ Type" == [.sorry, .sorry, .keyword, .keyword, .keyword, .keyword,
      .keyword] && lexKinds "theorem.x" == [.ident, .ident])
  -- the cache: edit line 5 of a 20-line buffer
  let buf : Array String := (Array.range 20).map fun i =>
    if i == 2 then "/- comment" else if i == 4 then "-/ def x := 1" else s!"def l{i} := \"s\" -- {i}"
  let c0 := LexCache.build buf
  let edited := buf.set! 5 "def l5 := \"edited\""
  let (c1, n1) := c0.rescanN edited 5
  let opened := buf.set! 5 "/- open"
  let (c2, n2) := c0.rescanN opened 5
  let closed := opened.set! 9 "-/"
  let (c3, n3) := c2.rescanN closed 9
  let inner := buf.set! 3 "-/ x := 1 /- reopened"
  let (c4, n4) := c0.rescanN inner 3
  check r "lex cache rescan" (c0.starts.size == 21 && c0.starts[3]! == .blockComment 1 false &&
    n1 == 1 && c1 == LexCache.build edited && n2 == 15 && c2 == LexCache.build opened &&
    n3 == 11 && c3 == LexCache.build closed && n4 == 1 && c4 == LexCache.build inner)
  -- splices: insert two lines after line 3, delete them again
  let ins := (buf.extract 0 4) ++ #["\"multi", "line\""] ++ buf.extract 4 20
  let (ci, ni) := (c0.insertLines 3 2).rescanN ins 3 5
  let (cd, nd) := (ci.deleteLines 4 2).rescanN buf 4
  check r "lex cache splice" (ci == LexCache.build ins && cd == c0 && ni ≤ 4 && nd ≤ 2)
  -- the fixture ends in `normal`
  match ← (IO.FS.readFile "tests/fixtures/lex_sample.lean").toBaseIO with
  | .ok txt =>
    let lines := (txt.splitOn "\n").toArray
    let c := LexCache.build lines
    check r "lex fixture ends normal" (c.starts.back? == some .normal &&
      c.starts[1]! == .blockComment 1 true && c.starts.size == lines.size + 1)
  | .error _ => check r "lex fixture readable" false
  -- overlay
  let sp := lexSpans "foo -- bar"
  check r "lex overlay" (overlay sp #[⟨0, 3, .variable⟩] == #[⟨0, 3, .variable⟩, ⟨4, 10, .comment⟩] &&
    overlay sp #[⟨7, 3, .function⟩] == sp &&
    overlay (lexSpans "a.b c") #[⟨2, 1, .property⟩, ⟨3, 2, .function⟩] ==
      #[⟨0, 1, .ident⟩, ⟨2, 3, .property⟩, ⟨3, 4, .function⟩, ⟨4, 5, .function⟩] &&
    overlay sp #[⟨0, 3, .other⟩] == sp)
  -- timing: 10k mixed lines
  let t := (← IO.monoMsNow) % 2   -- keeps the buffer a runtime value
  let tmpl : Array String := #[
    "theorem foo_bar (h h' : Nat) : h + h' = h' + h := by simp [Nat.add_comm] -- done",
    "/- a block comment that /- nests -/ and",
    "   continues -/ def «x y» := s!\"value {Nat.succ 1} and {{esc}}\" ++ \"str\\n\"",
    "@[simp, norm_cast] lemma t₁ : (0x1F : Nat) = 31 ∧ 1.5e3 = 1500.0 := ⟨rfl, sorry⟩",
    "#eval ['a', '\\n'].length + r#\"raw \"q\"\"#.length",
    "  have : ∀ x : Nat, x = x := fun x => rfl"]
  let big := (Array.range (10000 + t)).map fun i => tmpl[i % tmpl.size]!
  let t0 ← IO.monoMsNow
  let (spans, endSt) ← lexAll big
  let t1 ← IO.monoMsNow
  IO.println s!"lex: 10k lines ({spans} spans) in {t1 - t0} ms"
  check r "lex 10k lines < 200 ms" (t1 - t0 < 200 && endSt == .normal && spans > 100000)

def main : IO UInt32 := do
  let r ← IO.mkRef ({} : Result)
  let s0 : State := {}
  -- typing, newline, backspace, delete
  let s := typeStr s0 "héllo"
  check r "insert utf8" (s.buf.lines == #["héllo"] && s.buf.cur.col == 5)
  let s := (feed s [.left, .left, .enter]).1
  check r "split line" (s.buf.lines == #["hél", "lo"] && s.buf.cur == ⟨1, 0⟩)
  let s := (feed s [.backspace]).1
  check r "backspace joins" (s.buf.lines == #["héllo"] && s.buf.cur == ⟨0, 3⟩)
  let s := (feed s [.delete, .endKey, .delete]).1
  check r "delete" (s.buf.lines == #["hélo"] && s.buf.cur.col == 4)
  check r "dirty" s.dirty
  -- undo/redo
  let (s, _) := feed s [.ctrl 'z']
  check r "undo" (s.buf.lines == #["héllo"])
  let (s, _) := feed s [.ctrl 'y']
  check r "redo" (s.buf.lines == #["hélo"])
  -- quit confirm
  let (s1, c1) := feed s [.ctrl 'q']
  check r "confirm prompt" (s1.mode == .confirmQuit && s1.message == quitPrompt && c1.isEmpty)
  let (s2, _) := feed s1 [.esc]
  check r "esc cancels" (s2.mode == .normal && s2.message == "")
  let (_, c3) := feed s1 [.ctrl 'q']
  check r "second ctrl-q quits" (c3 == #[.quit])
  let (_, c4) := feed s0 [.ctrl 'q']
  check r "clean quit" (c4 == #[.quit])
  check r "save cmd" ((feed s [.ctrl 's']).2 == #[.save])
  -- paste, tab, vertical movement keeps goal column
  let (s, _) := feed s0 [.paste "ab\r\ncdef\rg", .tab]
  check r "paste" (s.buf.lines == #["ab", "cdef", "g  "])
  let (s, _) := feed s [.up, .endKey, .up, .down]
  check r "goal column" (s.buf.cur == ⟨1, 4⟩)
  -- paging on a long buffer scrolls
  let big : State := { buf := Buffer.ofLines ((Array.range 100).map toString), rows := 12 }
  let (sb, _) := feed big [.pageDown, .pageDown]
  check r "page down" (sb.buf.cur.line == 20 && sb.scrollLine == 11)
  let (sb, _) := feed sb [.ctrlEnd]
  check r "ctrl-end" (sb.buf.cur.line == 99 && sb.scrollLine == 90)
  -- help / goals toggles
  let (sh, _) := feed s0 [.fn 1]
  check r "help on" (sh.mode == .help)
  check r "help off" ((feed sh [.ctrl 'h']).1.mode == .normal)
  check r "goals toggle" ((feed s0 [.ctrl 'g']).1.showGoals)
  -- decoder
  let ks := Input.decodeString "a\x1b[A\x1bOB\x1b[3~\x1b[5~\x1b[6~\x1b[1~\x1b[4~\x1bOP\x1b[11~\x7f\x08\x11é\x1b[1;5F"
  check r "decode" (ks == #[.char 'a', .up, .down, .delete, .pageUp, .pageDown, .home, .endKey,
    .fn 1, .fn 1, .backspace, .ctrl 'h', .ctrl 'q', .char 'é', .ctrlEnd])
  let (d, k1) := ({} : Input.Decoder).feed "\x1b".toUTF8
  check r "esc pending" (k1.isEmpty && d.pending == [0x1b])
  let (_, k2) := d.feed ByteArray.empty
  check r "esc on timeout" (k2 == #[.esc])
  let (d, k3) := ({} : Input.Decoder).feed "\x1b[200~x\ny".toUTF8
  let (_, k4) := d.feed "\x1b[201~z".toUTF8
  check r "paste across chunks" (k3.isEmpty && k4 == #[.paste "x\ny", .char 'z'])
  -- WP2-A: events with modifiers, SGR mouse, focus, Alt; the key view is unchanged
  let evs (t : String) : Array Event := (({} : Input.Decoder).feedEvents t.toUTF8).2
  check r "shift-up: key view" (Input.decodeString "\x1b[1;2A" == #[.up])
  check r "shift-up: event" (evs "\x1b[1;2A" == #[.key .up { shift := true }])
  check r "ctrl-end event" (evs "\x1b[1;5F" == #[.key .endKey { ctrl := true }])
  check r "mouse press" (evs "\x1b[<0;10;5M" ==
    #[.mouse { kind := .press, button := .left, col := 9, row := 4 }])
  check r "mouse drag" (evs "\x1b[<32;11;5M" ==
    #[.mouse { kind := .drag, button := .left, col := 10, row := 4 }])
  check r "mouse wheel up" (evs "\x1b[<64;1;1M" == #[.mouse { kind := .wheelUp, col := 0, row := 0 }])
  check r "mouse wheel down" (evs "\x1b[<65;1;1M" == #[.mouse { kind := .wheelDown, col := 0, row := 0 }])
  check r "mouse release ctrl" (evs "\x1b[<16;3;3m" ==
    #[.mouse { kind := .release, button := .left, col := 2, row := 2, mods := { ctrl := true } }])
  check r "mouse key view empty" (Input.decodeString "\x1b[<0;10;5Ma" == #[.char 'a'])
  check r "shift-tab" (evs "\x1b[Z" == #[.key .tab { shift := true }])
  check r "alt-x" (evs "\x1bx" == #[.key (.char 'x') { alt := true }] &&
    Input.decodeString "\x1bx" == #[.char 'x'])
  check r "focus" (evs "\x1b[I\x1b[O" == #[.focus true, .focus false])
  check r "ctrl-delete mods" (evs "\x1b[3;5~" == #[.key .delete { ctrl := true }])
  let (dm, km) := ({} : Input.Decoder).feedEvents "\x1b[<0;1".toUTF8
  let (_, km2) := dm.feedEvents ";1M".toUTF8
  check r "mouse across chunks" (km.isEmpty && km2 == #[.mouse { kind := .press, button := .left, col := 0, row := 0 }])
  check r "base64" (Base64.encode "".toUTF8 == "" && Base64.encode "f".toUTF8 == "Zg==" &&
    Base64.encode "fo".toUTF8 == "Zm8=" && Base64.encode "foo".toUTF8 == "Zm9v" &&
    Base64.encode "foobar".toUTF8 == "Zm9vYmFy" && Base64.encode "é".toUTF8 == "w6k=")
  check r "osc52" (Ansi.osc52 "hi" == "\x1b]52;c;aGk=\x07" && Ansi.osc2 "a\x07b" == "\x1b]2;ab\x07")
  -- WP2-A: the event reducer
  let sd0 := typeStr s0 "x"
  let (sc1, cc1) := update sd0 .closeRequest
  check r "close on dirty asks" (sc1.mode == .confirmQuit && !cc1.contains .quit)
  let (_, cc2) := update sc1 .closeRequest
  check r "second close quits" (cc2 == #[.quit])
  check r "close on clean quits" ((update s0 .closeRequest).2 == #[.quit])
  let (sr, cr) := update { sd0 with message := "m" } (.resize 100 30)
  check r "resize event" (sr.cols == 100 && sr.rows == 30 && cr == #[.redraw] && sr.message == "m")
  let (st1, ct1) := update { sd0 with message := "m" } (.tick 1234)
  check r "tick" (st1.nowMs == 1234 && ct1.isEmpty && st1.message == "m")
  check r "shift-tab inserts nothing" ((update s0 (.key .tab { shift := true })).1.buf.lines == #[""])
  check r "shift-arrow moves" ((update (typeStr s0 "ab") (.key .left { shift := true })).1.buf.cur.col == 1)
  check r "ctrl-end event folds" ((update big (.key .endKey { ctrl := true })).1.buf.cur.line == 99)
  let (sa, _) := update { sd0 with mode := .confirmQuit } (.key (.char 'y') { alt := true })
  check r "alt-char = esc then char" (sa.mode == .normal && sa.buf.lines == #["xy"])
  check r "mouse ignored" ((update sd0 (.mouse { kind := .press, col := 1, row := 1 })).2.isEmpty)
  -- view: diagnostics styles
  let diags : Array Diag := #[
    { start := ⟨0, 9⟩, stop := ⟨0, 10⟩, severity := .error, message := "unknown y" },
    { start := ⟨1, 0⟩, stop := ⟨1, 2⟩, severity := .warning, message := "w" }]
  let sd : State := { buf := Buffer.ofLines #["def x := y", "ok"], diagnostics := diags }
  let scr := render sd 80 24
  let c := scr.get 0 (State.textLeft + 9)
  check r "error cell red+underline" (c.ch == 'y' && c.style.fg == Color.red && c.style.underline)
  check r "plain cell" ((scr.get 0 State.textLeft).style == {})
  check r "warning yellow" ((scr.get 1 State.textLeft).style.fg == Color.yellow)
  check r "marker" ((scr.get 0 State.gutterWidth).ch == 'E')
  check r "message line" ((scr.rowText 22).startsWith "error: unknown y")
  check r "status bar" ((scr.rowText 23).startsWith "IDEIL  untitled.lean  Ln 1, Col 1  | engine: off")
  let su := sd.applyEngineUpdate { checkLabel := some "check: ok", goalsText := some #["⊢ True"] }
  check r "engine update" (su.checkLabel == "check: ok" && su.goalsText == #["⊢ True"])
  -- WP-03: stale diagnostics follow line inserts/joins and in-line edits
  let sh := (feed { sd with buf := sd.buf.setCursor ⟨0, 0⟩ } [.enter]).1
  check r "shift on newline" (sh.diagnostics[0]!.start == ⟨1, 9⟩ && sh.diagnostics[1]!.start == ⟨2, 0⟩)
  let sh := (feed sh [.backspace]).1
  check r "shift on join" (sh.diagnostics[0]!.start == ⟨0, 9⟩ && sh.diagnostics[1]!.start == ⟨1, 0⟩)
  let sh := (feed { sd with buf := sd.buf.setCursor ⟨0, 4⟩ } [.char 'a', .char 'b']).1
  check r "shift in line" (sh.diagnostics[0]!.start == ⟨0, 11⟩ && sh.diagnostics[0]!.stop == ⟨0, 12⟩)
  let sh := (feed { sd with buf := sd.buf.setCursor ⟨0, 10⟩ } [.delete]).1
  check r "shift on delete-join" (sh.diagnostics[1]!.start == ⟨0, 10⟩)
  check r "ctrl-r" ((feed sd [.ctrl 'r']).2 == #[Cmd.restartEngine])
  check r "info marker" (severityMarker .info == 'I')
  check r "wrap" (wrapLine 10 "aaaa bbbb cccc" == #["aaaa bbbb", "    cccc"] &&
    wrapLine 8 "abcdefghij" == #["abcdefgh", "    ij"])
  -- diff: identical frames produce nothing, one change produces one run
  check r "diff empty" (Screen.diff scr scr).isEmpty
  let scr2 := scr.set 5 10 { ch := 'Z' }
  check r "diff one" ((Screen.diff scr scr2).size == 1)
  -- WP-05: build output parsing, setup-file JSON, build panel keys
  let pl := Ideil.Project.parseLocation 0
  check r "lake error line" ((pl "error: Lakeproj/Bad.lean:6:8: Unknown identifier `x`").map
    (fun e => (e.file, e.line, e.col, e.isError)) == some ("Lakeproj/Bad.lean", 6, 8, true))
  check r "lean error line" ((pl "./A b/C.lean:12:0: error: oops").isNone &&
    (pl "/abs/C.lean:12:0: error: oops").map (·.line) == some 12)
  check r "warning line" ((pl "warning: X.lean:1:2: unused").map (·.isError) == some false)
  check r "not a location" ((pl "✔ [2/5] Built Lakeproj.A (168ms)").isNone && (pl "error: build failed").isNone)
  let sf := "info: x\n{\"dynlibs\":[],\"importArts\":{\"Lakeproj.A\":[[\"/p/.lake/build/lib/lean/Lakeproj/A.olean\"]]},\"name\":\"Lakeproj.B\"}"
  check r "setup-file json" ((Ideil.Project.parseSetupFile sf).toOption.map (·.searchPath) ==
    some #[("/p/.lake/build/lib/lean" : System.FilePath)])
  check r "ctrl-b" ((feed s0 [.ctrl 'b']).2 == #[Cmd.build])
  let ent : BuildEntry := { label := "B.lean:2:1", line := 2, col := 1, isError := true,
                            inOpenFile := true, outLine := 1 }
  let sb := ({ typeStr s0 "a" with rows := 24 } : State).applyEngineUpdate
    { build := some { lines := #["$ lake build", "error: B.lean:2:1: x"], entries := #[ent] } }
  let sb := (feed sb [.enter, .char 'b', .char 'c']).1
  check r "panel shrinks editor" (sb.build.visible && sb.editorRows == 22 - 8)
  let (sj, _) := feed { sb with buf := sb.buf.setCursor ⟨0, 0⟩ } [.ctrl 'e']
  check r "ctrl-e jumps" (sj.buf.cur == ⟨1, 1⟩ && sj.build.sel == some 0)
  let (sh, _) := feed sj [.esc]
  check r "esc hides panel" (!sh.build.visible && sh.editorRows == 22)
  -- WP-08: CRLF, empty file, path shortening, redo cursor, narrow Ctrl-G
  check r "crlf detect" (Document.detectCrlf "a\r\nb\r\n" && !Document.detectCrlf "a\nb\r\n" &&
    !Document.detectCrlf "one line")
  let crlfText := "def a := 1\r\ndef b := 2\r\n"
  let (cb, cnl) := Document.parse (Document.toLf true crlfText)
  check r "crlf parse" (cb.lines == #["def a := 1", "def b := 2"] && cnl)
  check r "crlf roundtrip" (Document.fromLf true (Document.serialize cb cnl) == crlfText)
  check r "empty file stays empty" (Document.serialize (Document.parse "").1 (Document.parse "").2 == "")
  check r "shorten path" (shortenPath "MyProj/Analysis/Normed.lean" 22 == "…/Analysis/Normed.lean" &&
    shortenPath "short.lean" 20 == "short.lean")
  -- WP-13 (QA2-01): long check verdicts are cut to the verdict and shown in full once
  check r "compact check label" (compactCheck "check: declined: use of sorryAx" == "check: declined" &&
    compactCheck "check: con-leche ✓ 1279 (452 ms)" == "check: con-leche ✓" &&
    compactCheck "check: -" == "check: -")
  let sv := { s0 with message := "Saved a.lean (1 line)" }.applyEngineUpdate
    { checkLabel := some "check: declined: use of sorryAx" }
  check r "declined verdict replaces Saved" (sv.message == "check: declined: use of sorryAx" &&
    (s0.applyEngineUpdate { checkLabel := some "check: declined: x" }).message == s0.message)
  -- WP-13 (QA2-06): undo keeps snapshots within a line budget, the newest always
  let big : Buffer := { lines := Array.replicate 10 "x" }
  let ub := (List.range 50).foldl (fun (u : Undo) _ => u.record big) { lineBudget := 100 }
  let u1 := ({ lineBudget := 5 } : Undo).record big
  check r "undo line budget" (ub.past.length == 10 && u1.past.length == 1 &&
    ((List.range 1200).foldl (fun (u : Undo) _ => u.record s0.buf) {}).past.length == 1000)
  let su := (feed (typeStr s0 "abc") [.home, .ctrl 'z', .ctrl 'y']).1
  check r "redo cursor after edit" (su.buf.lines == #["abc"] && su.buf.cur == ⟨0, 3⟩)
  let sg := (feed { s0 with cols := 50, rows := 20 } [.ctrl 'g']).1
  check r "narrow goals message" ((sg.message.splitOn "57 columns").length == 2)
  lexTests r
  let res ← r.get
  IO.println s!"unit: {res.passed} passed, {res.failed} failed"
  return if res.failed == 0 then 0 else 1
