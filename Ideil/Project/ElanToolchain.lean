/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Rt.Sysroot
import Ideil.Project.ConfigDir

/-!
# The toolchain elan would use for a folder

A Lake project with no `lean-toolchain` file runs, from a terminal or under VS Code, on the
toolchain elan picks for its folder. IDEiL picks the same one, so that its engine and its builds
agree with
`lake build` in a terminal (which would otherwise rebuild the project with another Lean each time).
It only *reads* elan's state: its settings file and its `toolchains/` folder. It never runs `elan`,
never changes its default or its overrides, and never asks the network.

elan's order, for a folder `d` (`forDir`):

1. the `ELAN_TOOLCHAIN` environment variable;
2. from `d` up to `/`: an override elan's settings record for that folder (`elan override set`),
   then a `lean-toolchain` file in it;
3. `default_toolchain` in `$ELAN_HOME/settings.toml`.

A name without an origin (`v4.8.0`, `stable`) is `leanprover/lean4`'s, unless a toolchain folder of
that exact name exists (a toolchain linked with `elan toolchain link`). A channel (`stable`, `beta`,
`nightly`) names no fixed version: online, elan asks for the newest release and installs it;
IDEiL takes the newest one installed (`resolveChannel`), what elan uses when it cannot ask. The
same resolution (`resolve`, `resolveName`) serves a project's own `lean-toolchain`. A toolchain elan
names but that is not installed is reported by the caller; so is a folder for which elan names none.

elan walks up from the folder's real path (the working directory it is given has every symbolic
link resolved), and records its overrides by real path: `forDirIn` does the same, so a project
opened through a link gets the toolchain `lake build` in a terminal gets.

Every file is read with `Ideil.Rt.IO.readControl` (a regular file, never through a link, without
blocking, bounded): this runs before the folder is trusted, on the UI thread.

## Main definitions

* `ElanSettings`, `parseSettings`: the two keys of elan's `settings.toml` IDEiL reads.
* `normalise`, `resolveChannel`, `resolve`, `resolveName`: a toolchain name as its folder under
  `toolchains/` spells it.
* `Pick`, `pickFor`, `forDirIn`, `forDir`: elan's choice for a folder, and why.
-/

namespace Ideil.Project.ElanToolchain

/-- What IDEiL reads of elan's `settings.toml`: the default toolchain and the folder overrides. -/
structure ElanSettings where
  /-- `default_toolchain` (`none` when unset). -/
  default? : Option String := none
  /-- The `[overrides]` table: folder → toolchain. -/
  overrides : Array (String × String) := #[]
  deriving Repr, Inhabited, BEq

/-- The value of a TOML basic string starting just after its opening quote in `cs`, and the rest
after its closing quote (escapes `\"`, `\\`, `\n`, `\t`; others kept as written); `none` when it
does not close. -/
def basicString (cs : List Char) : Option (String × List Char) :=
  let rec go : List Char → String → Option (String × List Char)
    | [], _ => none
    | '"' :: rest, acc => some (acc, rest)
    | '\\' :: c :: rest, acc =>
      let e := match c with
        | 'n' => "\n"
        | 't' => "\t"
        | '"' => "\""
        | '\\' => "\\"
        | c => "\\" ++ c.toString
      go rest (acc ++ e)
    | c :: rest, acc => go rest (acc.push c)
  go cs ""

/-- One `key = "value"` line of TOML: the key (bare or a basic string) and the string value. -/
def keyValue? (line : String) : Option (String × String) := do
  let cs := line.trimAscii.toString.toList
  let (key, rest) ← match cs with
    | '"' :: r => basicString r
    | _ =>
      let k := cs.takeWhile (fun c => c != '=' && c != ' ' && c != '\t')
      if k.isEmpty then none else some (String.ofList k, cs.drop k.length)
  let rest := rest.dropWhile (· == ' ') |>.dropWhile (· == '\t')
  let '=' :: rest := rest | none
  let rest := rest.dropWhile (fun c => c == ' ' || c == '\t')
  let '"' :: rest := rest | none
  let (v, _) ← basicString rest
  return (key, v)

/-- The keys of elan's `settings.toml` IDEiL reads (a line-based reading of the TOML elan writes:
top-level `default_toolchain`, and the `[overrides]` table). -/
def parseSettings (text : String) : ElanSettings := Id.run do
  let mut table := ""
  let mut s : ElanSettings := {}
  for raw in text.splitOn "\n" do
    let l := raw.trimAscii.toString
    if l.isEmpty || l.startsWith "#" then continue
    if l.startsWith "[" then
      table := ((l.drop 1).takeWhile (· != ']')).trimAscii.toString
      continue
    let some (k, v) := keyValue? l | continue
    if table.isEmpty && k == "default_toolchain" then s := { s with default? := some v }
    else if table == "overrides" then s := { s with overrides := s.overrides.push (k, v) }
  return s

/-- `name` with its origin: a name without one (`v4.8.0`, `stable`) is `leanprover/lean4`'s, as
elan reads it. -/
def normalise (name : String) : String :=
  let n := name.trimAscii.toString
  if n.contains ':' then n else s!"leanprover/lean4:{n}"

/-- The version numbers of a release folder name's `v4.35.0` or `v4.36.0-rc2`: `(4, 35, 0)` and
whether it is a release candidate; `none` for anything else. -/
def releaseOf? (v : String) : Option ((Nat × Nat × Nat) × Bool) := do
  let v ← v.dropPrefix? "v" |>.map (·.toString)
  let (core, rc) := match v.splitOn "-" with
    | [c] => (c, false)
    | c :: _ => (c, true)
    | [] => (v, false)
  match core.splitOn "." with
  | [a, b, c] => return ((← a.toNat?, ← b.toNat?, ← c.toNat?), rc)
  | _ => none

/-- Whether release `a` (numbers and release-candidate flag, as `releaseOf?`) comes before `b`; at
equal numbers the candidate comes first. -/
def releaseLt (a b : (Nat × Nat × Nat) × Bool) : Bool :=
  let ((x1, y1, z1), r1) := a
  let ((x2, y2, z2), r2) := b
  x1 < x2 || (x1 == x2 && (y1 < y2 || (y1 == y2 && (z1 < z2 || (z1 == z2 && r1 && !r2)))))

/-- The toolchain a channel `spec` (normalised) means among the installed folders `installed`
(names under `toolchains/`): a folder for the channel itself (elan before version 4 kept one), else
`stable` the newest installed release, `beta` the newest release or candidate, `nightly` the newest
installed nightly of the same origin. Any other `spec` is returned as it is; `none` when the channel
has nothing installed. -/
def resolveChannel (spec : String) (installed : Array String) : Option String := do
  let (origin, chan) := match spec.splitOn ":" with
    | [o, c] => (o, c)
    | _ => ("leanprover/lean4", spec)
  if chan != "stable" && chan != "beta" && chan != "nightly" then return spec
  if installed.contains (Ideil.Rt.elanDirName spec) then return spec
  if chan == "nightly" then
    let pre := Ideil.Rt.elanDirName s!"{origin}-nightly:nightly-"
    let own := Ideil.Rt.elanDirName s!"{origin}:nightly-"
    let ns := installed.filter fun d => d.startsWith pre || d.startsWith own
    let best ← ns.foldl (fun b d => match b with
      | some x => if x < d then some d else b
      | none => some d) none
    -- the folder name back to the toolchain name (`--` → `/`, `---` → `:`)
    return (best.replace "---" ":").replace "--" "/"
  let pre := Ideil.Rt.elanDirName s!"{origin}:"
  let rels := installed.filterMap fun d => do
    let v ← (d.dropPrefix? pre).map (·.toString)
    let r ← releaseOf? v
    if chan == "stable" && r.2 then none else some (v, r)
  let best ← rels.foldl (fun b x => match b with
    | some y => if releaseLt y.2 x.2 then some x else b
    | none => some x) none
  return s!"{origin}:{best.1}"

/-- The toolchain a name `spec` (as written in a `lean-toolchain` file or elan's settings) means
among the installed folders `installed`: the name itself when a folder of that exact name exists (a
linked toolchain), else `normalise` and `resolveChannel`. `none` for a channel with nothing
installed. -/
def resolve (spec : String) (installed : Array String) : Option String :=
  let t := spec.trimAscii.toString
  if installed.contains (Ideil.Rt.elanDirName t) then some t
  else resolveChannel (normalise t) installed

/-- The folders under elan's `toolchains/` in `home` (none when it cannot be listed). -/
def installedIn (home : System.FilePath) : IO (Array String) :=
  try Ideil.Rt.IO.listDir (home / "toolchains") catch _ => pure #[]

/-- The toolchain the name `spec` of a project's own `lean-toolchain` means (`resolve` among elan's
installed toolchains, `Ideil.Rt.elanHome?`); a name that resolves to nothing installed is returned
normalised, for the caller to report as not installed. -/
def resolveName (spec : String) : IO String := do
  let installed ← match ← Ideil.Rt.elanHome? with
    | some home => installedIn home
    | none => pure #[]
  return (resolve spec installed).getD (normalise spec)

/-- elan's choice for a folder: the toolchain (normalised, a channel resolved) and the reason, as
the messages say it (`elan's default`, `elan's override for /x`, `ELAN_TOOLCHAIN`,
`the lean-toolchain of /x`); or why there is none. -/
abbrev Pick := Except String (String × String)

/-- The pick from a toolchain name `spec` found for `reason`, among `installed`. -/
def pickOf (spec reason : String) (installed : Array String) : Pick :=
  match resolve spec installed with
  | some t => .ok (t, reason)
  | none => .error s!"{reason} is `{spec}`, a channel with no release of it installed"

/-- elan's choice for folder `dir` (absolute, real), from the settings `s`, the installed folders
`installed`, `ELAN_TOOLCHAIN`'s value `env?` and `toolchainFile`, which reads the `lean-toolchain`
of a folder (`none`: there is none; an error: one is there that is not read, and the pick fails
with it, as elan would fail on it). The module docstring has the order. -/
def pickFor (dir : System.FilePath) (s : ElanSettings) (installed : Array String)
    (env? : Option String) (toolchainFile : System.FilePath → IO (Option (Except String String))) :
    IO Pick := do
  if let some e := env? then
    if !e.trimAscii.isEmpty then return pickOf e "ELAN_TOOLCHAIN" installed
  let mut d := dir
  for _ in [0:64] do
    if let some (_, t) := s.overrides.find? (fun (k, _) => k == d.toString) then
      return pickOf t s!"elan's override for {d}" installed
    match ← toolchainFile d with
    | some (.ok t) =>
      let t := t.trimAscii.toString
      if !t.isEmpty then return pickOf t s!"the lean-toolchain of {d}" installed
    | some (.error why) => return .error s!"the lean-toolchain of {d} is not read ({why})"
    | none => pure ()
    match d.parent with
    | some p => if p == d then break else d := p
    | none => break
  match s.default? with
  | some t =>
    if t.trimAscii.isEmpty then return .error "elan has no default toolchain"
    return pickOf t "elan's default" installed
  | none => return .error "elan has no default toolchain"

/-- The size limit of elan's `settings.toml` (`forDirIn`), in bytes: room for many overrides. -/
def settingsMax : Nat := 64 * 1024

/-- The `lean-toolchain` of folder `d` as `pickFor` reads it (`Ideil.Rt.IO.readControl`): `none`
when there is none, an error when one is there that is not read. -/
def readToolchainFile (d : System.FilePath) : IO (Option (Except String String)) := do
  match ← Ideil.Rt.IO.readControl (d / "lean-toolchain") with
  | .absent => return none
  | .refused why => return some (.error why)
  | .ok b => return some (.ok (Ideil.Rt.IO.decodeLossy b))

/-- elan's choice for folder `dir` with elan's home at `home` and `ELAN_TOOLCHAIN` set to `env?`:
its settings, its installed toolchains, the `lean-toolchain` files above `dir` (`pickFor`), along
`dir`'s real path as elan walks it (its overrides are recorded by real path). A home with neither
settings nor toolchains: `elan is not installed`. -/
def forDirIn (home : System.FilePath) (env? : Option String) (dir : System.FilePath) :
    IO Pick := do
  let installed ← installedIn home
  let settings ← Ideil.Rt.IO.readControl (home / "settings.toml") settingsMax
  if (match settings with | .absent => true | _ => false) && installed.isEmpty then
    return .error "elan is not installed"
  let s := parseSettings (match settings with
    | .ok b => Ideil.Rt.IO.decodeLossy b
    | _ => "")
  let real : System.FilePath ← Ideil.Project.ConfigDir.canonical dir.toString
  pickFor real s installed env? readToolchainFile

/-- elan's choice for folder `dir`, from elan's home (`Ideil.Rt.elanHome?`: `ELAN_HOME`, else
`~/.elan`) and `ELAN_TOOLCHAIN` (`forDirIn`). Without a home: `elan is not installed`. -/
def forDir (dir : System.FilePath) : IO Pick := do
  let some home ← Ideil.Rt.elanHome? | return .error "elan is not installed"
  forDirIn home (← Ideil.Rt.IO.getEnv "ELAN_TOOLCHAIN") dir

end Ideil.Project.ElanToolchain
