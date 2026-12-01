/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Blueprint freshness: the reducer's data

What the pure reducer keeps about whether the built blueprint site is up to date. The
fingerprint itself (hashing the sources, the cache file) is `Ideil/Project/BlueprintCache.lean`;
the reducer only asks (`AppJob.blueprintCheck`) and hears a `BlueprintVerdict` back
(`AppMsg.blueprintChecked`), and the engine bridge reports each finished blueprint build
(`BlueprintFinished`: exit code, the pages whose bytes changed). The behaviour is in
`Ideil/UI/RunBlueprintFresh.lean`; this file holds the types and the pure debounce / queue rules
(time injected: the reducer's `nowMs`), so `State` can hold them and the tests can drive them.

## References

* `docs/design/site-server.md`: the freshness design.
-/

namespace Ideil.UI

/-- What a freshness check found (`Project.BlueprintCache.check`). -/
inductive BlueprintVerdict where
  /-- No built site (`<outDir>/index.html` missing). -/
  | missing
  /-- The site was built from the current inputs. `adopted`: there was no record of IDEiL's
  own build, but the site is newer than every input (built outside IDEiL), so it was taken. -/
  | fresh (adopted : Bool)
  /-- Inputs changed since the site was built: the chapter modules affected (`all`: a global
  input changed, or nothing is known about the build), and why in a few words. -/
  | stale (chapters : Array String) (all : Bool) (why : String)
  /-- The check itself failed (no workspace, unreadable files): treated as unknown. -/
  | failed (err : String)
deriving Repr, BEq, Inhabited

/-- Why a check was asked: what its verdict leads to (`RunBlueprintFresh.checkedMsg`). -/
inductive CheckWhy where
  /-- Blueprint: Open (and the other site opens): the site is already being shown; stale →
  a background rebuild. -/
  | opened
  /-- Rebuild on save (debounced) or after a build that had a save queued: stale → rebuild. -/
  | auto
deriving Repr, BEq, Inhabited

/-- Whether the blueprint site shown is up to date (`BlueprintState.freshness`; the status item,
the banner on the blueprint tabs). -/
inductive Freshness where
  /-- No verdict: none yet, the check failed, or no site is built. Shown as "freshness unknown"
  (the status item, a `?` badge, the banner), never as `fresh` is. -/
  | unknown
  /-- The site was built from the current inputs. -/
  | fresh
  /-- Inputs changed since the build: the chapter modules affected. -/
  | stale (chapters : Array String)
  /-- A rebuild runs (the last stale chapters stay in `BpAuto.stale`). -/
  | building
deriving Repr, BEq, Inhabited

/-- A finished blueprint build as the engine bridge saw it (`BlueprintUpdate.finished?`). -/
structure BlueprintFinished where
  /-- Counts the bridge's blueprint runs (the reducer acts once per run). -/
  seq : Nat
  /-- The build's exit code (0: success). -/
  exit : UInt32
  /-- Site pages (relative to the site directory, `Ch/index.html`) whose bytes changed, or that
  were added or removed, between the build's start and its end. -/
  pages : Array String := #[]
  /-- The fingerprint taken at the build's start was recorded as the site's (exit 0). -/
  committed : Bool := false
  /-- No `vbp` ran: Blueprint: Build found the site up to date (the fingerprint matched). -/
  skipped : Bool := false
deriving Repr, BEq, Inhabited

/-- Rebuild-on-save and build-queue bookkeeping (pure). -/
structure BpAuto where
  /-- The `blueprintAutoRebuild` setting (UI config; default on). -/
  enabled : Bool := true
  /-- A save was seen: check (and rebuild when stale) at this `nowMs` (2 s after the last save). -/
  due? : Option Nat := none
  /-- A check was wanted while a build ran: check again when it ends (one queued, never two). -/
  queued : Bool := false
  /-- Rebuild (force) while a build ran: build again when it ends. -/
  queuedForce : Bool := false
  /-- A check is out (its verdict not back yet). -/
  checking : Bool := false
  /-- The last `BlueprintFinished.seq` acted on. -/
  seenSeq : Nat := 0
  /-- The chapters of the last stale verdict (shown while rebuilding). -/
  stale : Array String := #[]
  /-- The last stale verdict affected every chapter. -/
  allStale : Bool := false
  /-- The last rebuild failed with this exit code (the site shown is older than the sources). -/
  failedExit? : Option UInt32 := none
  /-- The current build was started by the freshness rules in the background (no Build panel
  pop-up). -/
  background : Bool := false
  /-- Web tabs reloaded after a build whose scroll position is restored on their next load. -/
  restore : Array Nat := #[]
  /-- The last `.lean` document a `prepare` hint was sent to the blueprint session for (one per
  switch of the active document; a finished build clears it). -/
  preparedPath : String := ""
deriving Repr, BEq, Inhabited

namespace BpAuto

/-- The rebuild-on-save debounce. -/
def debounceMs : Nat := 2000

/-- A save happened at `now` (`relevant`: a file that can feed the blueprint, `.lean` or a Lake
file): the check is (re)scheduled `debounceMs` later. Off: nothing. -/
def noteSave (a : BpAuto) (now : Nat) (relevant : Bool) : BpAuto :=
  if a.enabled && relevant then { a with due? := some (now + debounceMs) } else a

/-- The tick at `now`: `true` when the debounced check fires now. While a build runs (or a check
is out) the due check becomes the queued one (`queued`), run when the build ends. -/
def tick (a : BpAuto) (now : Nat) (building : Bool) : BpAuto × Bool :=
  match a.due? with
  | none => (a, false)
  | some t =>
    if now < t then (a, false)
    else if building || a.checking then ({ a with due? := none, queued := true }, false)
    else ({ a with due? := none, checking := true }, true)

/-- What to do when a build ended. -/
inductive AfterBuild where
  /-- Nothing was queued. -/
  | nothing
  /-- A save came in during the build: check again (and rebuild when stale). -/
  | check
  /-- Rebuild (force) was asked during the build. -/
  | force
deriving Repr, BEq, Inhabited

/-- The build ended (`cancelled`: by Build: Cancel, which also drops the queue). -/
def buildEnded (a : BpAuto) (cancelled : Bool) : BpAuto × AfterBuild :=
  let a' := { a with queued := false, queuedForce := false, background := false }
  if cancelled then (a', .nothing)
  else if a.queuedForce then (a', .force)
  else if a.queued then ({ a' with checking := true }, .check)
  else (a', .nothing)

end BpAuto

/-- The short name of a chapter module (`Chapters.Cayley` → `Cayley`). -/
def chapterShort (m : String) : String := (m.splitOn ".").getLastD m

/-- `Cayley, Main`, at most `n` names then `+k`; `all` when every chapter is affected. -/
def staleLabel (chapters : Array String) (all : Bool) (n : Nat := 2) : String :=
  if all || chapters.isEmpty then "all" else
  let names := chapters.map chapterShort
  let shown := ", ".intercalate (names.extract 0 n).toList
  if names.size > n then s!"{shown} +{names.size - n}" else shown

/-- Why a generated site is out of date (`Ideil.Project.CodeSite.check`), as data: whether such a
site may be served is decided from the constructor (`SiteStale.unserved`), never from its words. -/
inductive SiteStale where
  /-- No cache folder for the project's site. -/
  | noFolder
  /-- No site was generated yet. -/
  | notGenerated
  /-- The site has no record of the generation that wrote it (or one of another format). -/
  | noRecord
  /-- The set of the project's built modules changed. -/
  | modulesChanged
  /-- Modules were built again (`names`: up to three, and how many more). -/
  | rebuilt (names : String)
  /-- The README, the licence or the Lean files changed. -/
  | inputsChanged
  /-- A file the informal statements were read from changed (`file`: its name). -/
  | statementsChanged (file : String)
  /-- Another generator wrote the site (an update of the app, the project's VersoBlueprint
  rebuilt). -/
  | generatorChanged
  /-- The check itself failed (`why`). -/
  | checkFailed (why : String)
deriving Repr, BEq, Inhabited

/-- The words of a stale site's reason, as the message and the banner say them. -/
def SiteStale.text : SiteStale → String
  | .noFolder => "no cache folder"
  | .notGenerated => "not generated yet"
  | .noRecord => "no record of the last generation"
  | .modulesChanged => "the built modules changed"
  | .rebuilt names => s!"rebuilt: {names}"
  | .inputsChanged => "the README, licence or Lean files changed"
  | .statementsChanged file => s!"the informal statements' source changed: {file}"
  | .generatorChanged => "the site generator changed"
  | .checkFailed why => why

/-- Whether a site out of date for this reason is shown only after it is generated again: one
without a record, or one another generator wrote. Such a site's words, marks and colours come from
a generator whose rules for "proved" may not be the current one's (an earlier generator's kernel
replay), so it is not served while the new generation runs; any other stale site is. -/
def SiteStale.unserved : SiteStale → Bool
  | .noRecord | .generatorChanged => true
  | _ => false

/-- Whose rules the marks of a served blueprint site follow, as the site's own record says
(`ofStatsPage`): those of the generator IDEiL ships, whose "proved" rests on the two-checker
replay and whose Project Stats page has one headline per Comparator challenge, or not known. Read
when the site is served, from the generator's Project Stats page (the `data-bp-schema-version` of
its stats element, `schemaOf`), never from a sentence: only exactly that generator's schema
(`twoCheckerSchema`) counts, so a site of an earlier generator (schema 8, without the record of
which sources the build compiled; schema 7, one headline for one challenge) or of a later one IDEiL
has not read is not known. A generator that writes a false
record is not detected: the record is the generator's own word. -/
inductive SiteMarks where
  /-- The Project Stats page has the schema of the generator IDEiL ships (9: the replay record
  names its checkers, each Comparator challenge has its own headline, and a module whose source
  differs from the build has no positive mark): a "proved" of the site
  needs both `con-leche` and `con-ron` to accept, and is about its own challenge only. -/
  | twoChecker
  /-- Not known (`why`: no Project Stats page, one that states no schema or more than one, another
  schema): the site's marks are its generator's own, possibly with one checker or none behind a
  "proved". -/
  | unknown (why : String)
deriving Repr, BEq, Inhabited

namespace SiteMarks

/-- The schema of the Project Stats page that the generator IDEiL ships writes (the two-checker
replay, one headline per Comparator challenge): the only schema whose marks IDEiL knows. -/
def twoCheckerSchema : Nat := 9

/-- One attribute of an HTML start tag as `startTags` reads it: the name in ASCII lower case,
the value, and whether the value was written in double quotes (the generator's form). -/
structure Attr where
  /-- The name, in ASCII lower case (HTML's attribute names are not case-sensitive). -/
  name : String
  /-- The value as written, without its quotes and with no reference decoded. -/
  value : String
  /-- The value was written in double quotes. -/
  quoted : Bool
deriving Repr, BEq, Inhabited

/-- Whether `c` ends an attribute name or an unquoted value. -/
private def isTagSpace (c : UInt8) : Bool :=
  c == ' '.toUInt8 || c == '\t'.toUInt8 || c == '\n'.toUInt8 || c == '\r'.toUInt8 ||
    c == 0x0C

/-- ASCII lower case of a byte. -/
private def lowerByte (c : UInt8) : UInt8 :=
  if 'A'.toUInt8 ≤ c && c ≤ 'Z'.toUInt8 then c + 32 else c

/-- The first index `≥ i` at which the bytes of `pat` occur in `b` (ASCII case ignored), or
`b.size`. -/
private partial def findFrom (b : ByteArray) (pat : ByteArray) (i : Nat) : Nat :=
  if i + pat.size > b.size then b.size
  else if (List.range pat.size).all fun k => lowerByte b[i + k]! == lowerByte pat[k]! then i
  else findFrom b pat (i + 1)

/-- The first index `≥ i` at which `p` holds of the byte, or `b.size`. -/
private partial def scanTo (b : ByteArray) (p : UInt8 → Bool) (i : Nat) : Nat :=
  if i ≥ b.size then b.size else if p b[i]! then i else scanTo b p (i + 1)

/-- The text of the bytes `[i, j)` of `b` (invalid UTF-8 gives the empty string). -/
private def slice (b : ByteArray) (i j : Nat) : String :=
  (String.fromUTF8? (b.extract i j)).getD ""

/-- The attributes of the start tag whose name ends before `i`, the index after its `>`, and
whether the tag was closed: a tag or a quoted value that the end of the text cuts off is not
(an HTML parser drops such a tag). -/
private partial def attrsFrom (b : ByteArray) (i : Nat) (acc : Array Attr) :
    Array Attr × Nat × Bool :=
  let i := scanTo b (fun c => !isTagSpace c) i
  if i ≥ b.size then (acc, b.size, false)
  else if b[i]! == '>'.toUInt8 then (acc, i + 1, true)
  else if b[i]! == '/'.toUInt8 then attrsFrom b (i + 1) acc
  else
    let e := scanTo b (fun c => isTagSpace c || c == '='.toUInt8 || c == '>'.toUInt8 ||
      c == '/'.toUInt8) (i + 1)
    let name := (slice b i e).map fun c => if c.isUpper then c.toLower else c
    let j := scanTo b (fun c => !isTagSpace c) e
    if j < b.size && b[j]! == '='.toUInt8 then
      let k := scanTo b (fun c => !isTagSpace c) (j + 1)
      if k < b.size && (b[k]! == '"'.toUInt8 || b[k]! == '\''.toUInt8) then
        let q := b[k]!
        let close := scanTo b (· == q) (k + 1)
        if close ≥ b.size then (acc, b.size, false) else
        attrsFrom b (close + 1)
          (acc.push { name, value := slice b (k + 1) close, quoted := q == '"'.toUInt8 })
      else
        let close := scanTo b (fun c => isTagSpace c || c == '>'.toUInt8) k
        attrsFrom b close (acc.push { name, value := slice b k close, quoted := false })
    else attrsFrom b e (acc.push { name, value := "", quoted := false })

/-- The elements whose content is text up to their end tag, not markup (`plaintext` has no end
tag: the rest of the text is its content). -/
private def rawTextTags : List String :=
  ["script", "style", "textarea", "title", "xmp", "iframe", "noembed", "noframes", "noscript",
    "plaintext"]

/-- The start tags of `html` in order, each as its name in ASCII lower case and its attributes,
read as an HTML parser tokenizes them: comments, declarations, processing instructions and end
tags are skipped, attribute values are read up to their closing quote (a `<` or `>` inside one is
text), a tag the end of the text cuts off is dropped, and the content of the raw-text elements
(`script`, `style`, `iframe` and the like) is text up to the end tag. Text between tags (prose,
an attribute written out in a sentence) is no tag. Where this reading and a browser's could
differ (a comment closed by `--!>`, a `title` inside SVG) `schemaOf` also counts the attribute's
name in the whole text. One pass over the bytes. -/
partial def startTags (html : String) : Array (String × Array Attr) :=
  let b := html.toUTF8
  let rec go (i : Nat) (acc : Array (String × Array Attr)) : Array (String × Array Attr) :=
    let i := scanTo b (· == '<'.toUInt8) i
    if i + 1 ≥ b.size then acc
    else
      let c := b[i + 1]!
      if c == '!'.toUInt8 && i + 3 < b.size && b[i + 2]! == '-'.toUInt8 &&
          b[i + 3]! == '-'.toUInt8 then
        let e := findFrom b "-->".toUTF8 (i + 4)
        go (e + 3) acc
      else if c == '!'.toUInt8 || c == '?'.toUInt8 || c == '/'.toUInt8 then
        go (scanTo b (· == '>'.toUInt8) (i + 2) + 1) acc
      else if ('a'.toUInt8 ≤ lowerByte c && lowerByte c ≤ 'z'.toUInt8) then
        let e := scanTo b (fun c => isTagSpace c || c == '>'.toUInt8 || c == '/'.toUInt8) (i + 1)
        let name := (slice b (i + 1) e).map fun c => if c.isUpper then c.toLower else c
        let (attrs, next, closed) := attrsFrom b e #[]
        let acc := if closed then acc.push (name, attrs) else acc
        if rawTextTags.contains name then go (findFrom b ("</" ++ name).toUTF8 next) acc
        else go next acc
      else go (i + 1) acc
  go 0 #[]

/-- `n` plus the number of places at or after `i` where the bytes of `pat` occur in `b` (ASCII
case ignored, `findFrom`). -/
private partial def countFrom (b pat : ByteArray) (i n : Nat) : Nat :=
  let k := findFrom b pat i
  if k ≥ b.size then n else countFrom b pat (k + 1) (n + 1)

/-- Whether `s` is a number as the generator writes one: decimal digits, no sign, no space, no
leading zero. -/
def isCanonicalNat (s : String) : Bool :=
  !s.isEmpty && s.all Char.isDigit && (s == "0" || !s.startsWith "0")

/-- The schema the Project Stats page `html` states, or why none is read. It is the value of the
`data-bp-schema-version` attribute of the page's stats element, the start tag the generator
writes with the class `bp_project_stats` (`startTags`: never text, a comment or a script): the
attribute must occur exactly once in the page, on that element, in double quotes, as a number in
the generator's form (`isCanonicalNat`), and its name, in any case, nowhere else in the text (so a
copy that a reading of tags unlike a browser's could hide or show counts too). Another attribute
whose name merely ends in it is not it. Two such attributes, two stats elements or a second
occurrence of the name are read as more than one schema; anything else (no such attribute,
another form of the value) as no schema. -/
def schemaOf (html : String) : Except String Nat :=
  let tags := startTags html
  let isStats (attrs : Array Attr) : Bool :=
    attrs.any fun a => a.name == "class" &&
      (a.value.splitToList (fun c => c == ' ' || c == '\t' || c == '\n' || c == '\r' ||
        c == '\x0c')).contains
        "bp_project_stats"
  let stated := tags.foldl (fun n (_, attrs) =>
    n + (attrs.filter (·.name == "data-bp-schema-version")).size) 0
  let stats := tags.filter fun (_, attrs) => isStats attrs
  -- every occurrence of the name in the text, in any case, wherever it stands
  let named := countFrom html.toUTF8 "data-bp-schema-version".toUTF8 0 0
  if stated > 1 || stats.size > 1 || named > 1 then
    .error "its Project Stats page states more than one schema"
  else
    match stats[0]? with
    | none => .error "its Project Stats page states no schema"
    | some (_, attrs) =>
      match attrs.find? (·.name == "data-bp-schema-version") with
      | some a =>
        if a.quoted && isCanonicalNat a.value then .ok a.value.toNat!
        else .error "its Project Stats page states no schema"
      | none => .error "its Project Stats page states no schema"

/-- What the Project Stats page `html` (`none`: there is none) says of the site's marks: exactly
the schema of the generator IDEiL ships (`schemaOf`, `twoCheckerSchema`), or why not known. -/
def ofStatsPage (html? : Option String) : SiteMarks :=
  match html? with
  | none => .unknown "it has no Project Stats page"
  | some html =>
    match schemaOf html with
    | .error why => .unknown why
    | .ok n =>
      if n == twoCheckerSchema then .twoChecker
      else .unknown s!"its Project Stats page has schema {n}, not {twoCheckerSchema}"

/-- Whether the Project Stats page `html` says that sources differ from the build its kernel
replay checked: its replay band lists modules whose source changed since the build or is not known
to match it (an element of class `bp_stats_replay_source_changed`), or its replay summary marks
its acceptance as the compiled build's (a `data-bp-replay-sources` attribute, or the value
`changed` of `data-bp-replay`). Read from the page's start tags (`startTags`), never from a
sentence; a page that says none of this is not read as changed. -/
def sourcesChanged (html : String) : Bool :=
  (startTags html).any fun (_, attrs) => attrs.any fun a =>
    (a.name == "class" &&
      (a.value.splitToList (fun c => c == ' ' || c == '\t' || c == '\n' || c == '\r' ||
        c == '\x0c')).contains "bp_stats_replay_source_changed") ||
    a.name == "data-bp-replay-sources" ||
    (a.name == "data-bp-replay" && a.value == "changed")

/-- The frame line of a web tab on a site with these marks (`none` for `twoChecker`). -/
def note? : SiteMarks → Option String
  | .twoChecker => none
  | .unknown why => some s!"This site's marks come from the project's own generator ({why}); \
      IDEiL has not checked them"

end SiteMarks

end Ideil.UI
