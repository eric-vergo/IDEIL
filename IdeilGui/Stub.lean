import IdeilGui.Backend

/-!
# Recording backend

Every call is appended to a log as a line of text, e.g. `run 6 0 "def" fg=std 4`.
`keys` feeds `pollEvents`; `sizeRef` is what `size` reports; setting `lostRef`
makes the next `beginFrame` report a reset canvas.
-/

namespace IdeilGui.Stub

open Ideil.Term

structure Rec where
  log : IO.Ref (Array String)
  keys : IO.Ref (Array Key)
  sizeRef : IO.Ref (Nat × Nat)
  lostRef : IO.Ref Bool
  closeRef : IO.Ref Bool

def colorStr : Color → String
  | .default => "default"
  | .std n => s!"std {n}"
  | .bright n => s!"bright {n}"

def styleStr (s : Style) : String :=
  let parts := (if s.fg != .default then [s!"fg={colorStr s.fg}"] else []) ++
    (if s.bg != .default then [s!"bg={colorStr s.bg}"] else []) ++
    (if s.bold then ["bold"] else []) ++ (if s.underline then ["underline"] else []) ++
    (if s.reverse then ["reverse"] else [])
  " ".intercalate parts

def new (cols rows : Nat) : IO Rec := do
  return { log := ← IO.mkRef #[], keys := ← IO.mkRef #[], sizeRef := ← IO.mkRef (cols, rows),
           lostRef := ← IO.mkRef false, closeRef := ← IO.mkRef false }

def backend (r : Rec) : Backend where
  init cols rows cw ch title := r.log.modify (·.push s!"init {cols} {rows} {cw} {ch} {title}")
  beginFrame := do
    let lost ← r.lostRef.modifyGet fun l => (l, false)
    r.log.modify (·.push (if lost then "begin lost" else "begin"))
    return lost
  drawRun c row t st :=
    let s := styleStr st
    r.log.modify (·.push (s!"run {c} {row} {repr t}" ++ (if s.isEmpty then "" else " " ++ s)))
  drawCursor c row := r.log.modify (·.push s!"cursor {c} {row}")
  endFrame := r.log.modify (·.push "end")
  pollEvents := r.keys.modifyGet fun ks => (ks, #[])
  shouldClose := r.closeRef.get
  size := r.sizeRef.get
  shutdown := r.log.modify (·.push "shutdown")

/-- Return the log and clear it. -/
def take (r : Rec) : IO (Array String) := r.log.modifyGet fun l => (l, #[])

end IdeilGui.Stub
