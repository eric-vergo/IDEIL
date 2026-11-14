/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeImport
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: VS Code colour theme files

A colour theme file comes from whoever wrote it, and the files it includes too.

* `theme-import`: the import (`ThemeImport.ofTexts`) on JSON with comments built from a theme's
  pieces and hostile ones (deep nesting, long numbers and exponents, unclosed strings and
  comments, invalid colours, odd selectors, an `ideil` section) and a fixed set of included files
  (a cycle, a chain deeper than four files, absolute, `~` and `..` paths, a nested folder): it
  never panics; an error is one line without control characters; a theme it gives has every slot
  and counts that add up; every file it asks for is a relative `.json` path inside the theme's
  folder (no `..`, nothing absolute), and none past four includes; and exporting what it gives and
  importing that again gives the same theme, slot for slot.
-/

namespace LeanTests.Fuzz.Theme

open Ideil.Project Ideil.UI
open LeanTests.Fuzz

/-- The pieces of a theme file, and hostile ones. -/
private def pieces : Array String := #[
  "{", "}", "[", "]", ",", ":", " ", "\n", "// c\n", "/* c */", "/*", "\"", ",}", ",]",
  "\"colors\"", "\"tokenColors\"", "\"include\"", "\"name\"", "\"type\"", "\"ideil\"",
  "\"styles\"", "\"radius\"", "\"scope\"", "\"settings\"", "\"foreground\"", "\"background\"",
  "\"fontStyle\"", "\"semanticTokenColors\"", "\"editor.background\"", "\"editor.foreground\"",
  "\"panel.border\"", "\"terminal.ansiRed\"", "\"focusBorder\"", "\"#FFF\"", "\"#12345678\"",
  "\"#1234\"", "\"#zz\"", "\"#1234567\"", "\"keyword\"", "\"comment, string\"",
  "\"-x (y | z)\"", "\"bold italic\"", "\"a.json\"", "\"b.json\"", "\"../a.json\"",
  "\"/etc/a.json\"", "\"sub/b.json\"", "\"~/x.json\"", "\"f0.json\"", "\"x.txt\"", "1", "-0.5",
  "1e9999999", "123456789012345678901234567890123456789", "true", "null",
  "\"\\u202E\"", "\"chrome.header\"", "\"#010203 bold\"", "\"light\"", "\"dark\"",
  "\"\\\"\"", "\"\\\\\""]

/-- Colour keys of the slot map, and one it does not know. -/
private def keys : Array String := #["editor.background", "editor.foreground", "panel.border",
  "terminal.ansiRed", "focusBorder", "statusBar.background", "tab.activeBackground",
  "errorForeground", "lean4.infoView.turnstile", "editor.selectionBackground", "unknown.key"]

/-- Colour values, valid and not. -/
private def values : Array String := #["#FFF", "#1234", "#12345678", "#ABCDEF", "#00000000",
  "#zz", "#1234567", "red", ""]

/-- Token scopes, plain and odd. -/
private def scopes : Array String := #["keyword", "comment", "string, constant", "variable",
  "keyword.control", "entity.name.function", "source.lean4 keyword", "-x", "(a | b)", "invalid",
  "storage.modifier", "string.interpolated keyword"]

/-- A theme file: a skeleton with a name, an include, colours, rules, an `ideil` section and a
radius, then (one time in three) pieces dropped in at random places, and sometimes deep nesting.
-/
private def themeGen : Gen ByteArray := do
  let inc ← Gen.pick #["", "\"include\": \"a.json\",", "\"include\": \"f0.json\",",
    "\"include\": \"f3.json\",", "\"include\": \"sub/b.json\",",
    "\"include\": \"../a.json\",", "\"include\": \"/x.json\","]
  let kind ← Gen.pick #["dark", "light", "hc-black", "hc-light", "x"]
  let mut body := "{ \"name\": \"" ++ (← Gen.pick #["N", "", "a\\u202Eb", "Mine (edited)"]) ++
    "\", \"type\": \"" ++ kind ++ "\", " ++ inc ++ " \"colors\": { "
  for _ in [0:(← Gen.len 8)] do
    body := body ++ s!"\"{← Gen.pick keys}\": \"{← Gen.pick values}\", "
  body := body ++ "}, \"tokenColors\": [ "
  for _ in [0:(← Gen.len 5)] do
    let fs ← Gen.pick #["", "bold", "italic underline"]
    body := body ++ s!"\{\"scope\": \"{← Gen.pick scopes}\", \"settings\": \{\"foreground\": \
      \"{← Gen.pick values}\", \"fontStyle\": \"{fs}\"}}, "
  body := body ++ "], \"ideil\": {\"radius\": " ++ (← Gen.pick #["6", "3", "99", "\"x\""]) ++
    ", \"styles\": {\"" ++ (← Gen.pick #["chrome.header", "editor.text", "nope"]) ++ "\": \"" ++
    (← Gen.pick #["#010203 bold", "reverse", "fg:default bg:#102030", "junk"]) ++ "\"}} }"
  let mut cs := body.toList.toArray
  if (← Gen.below 3) == 0 then
    for _ in [0:(← Gen.len 4)] do
      let pos ← Gen.below (cs.size + 1)
      let p := (← Gen.pick pieces).toList.toArray
      cs := cs.extract 0 pos ++ p ++ cs.extract pos cs.size
  let mut t := String.ofList cs.toList
  if (← Gen.below 10) == 0 then
    let n ← Gen.below 200
    t := String.ofList (List.replicate n '[') ++ t
  return t.toUTF8

/-- The included files the import may ask for: a cycle (`a` and `b`), a chain of seven (`f0` …),
a nested folder whose file includes its sibling. -/
private def includes : Array (String × String) :=
  #[("a.json", "{\"include\": \"b.json\", \"colors\": {\"editor.background\": \"#010101\"}}"),
    ("b.json", "{\"include\": \"a.json\"}"),
    ("sub/b.json", "{\"include\": \"c.json\"}"),
    ("sub/c.json", "{\"colors\": {\"panel.border\": \"#FF000080\"}}")] ++
  (Array.range 7).map fun i =>
    (s!"f{i}.json", if i < 6 then s!"\{\"include\": \"f{i + 1}.json\"}" else "{}")

/-- Whether a path the import asked for stays inside the theme's folder. -/
private def inside (rel : String) : Bool :=
  !rel.startsWith "/" && !rel.startsWith "~" && !(rel.splitOn "/").contains ".." &&
    rel.endsWith ".json"

/-- The paths `ThemeImport.chain` asks for on `t`. -/
private def fetched (t : String) : Array String :=
  let fetch (rel : String) : ExceptT String (StateM (Array String)) String := do
    modify (·.push rel)
    match includes.find? (·.1 == rel) with
    | some (_, x) => pure x
    | none => throw "not found"
  ((ThemeImport.chain t fetch).run.run #[]).2

/-- The import never panics; its error is one clean line; a theme has every slot and counts
that add up; it asks only for paths inside the folder; export then import is the identity. -/
private def themeImport : Target := .pure "theme-import"
  ("ThemeImport.ofTexts: total; one clean error line; 188 slots and counts that add up; " ++
    "includes only inside the folder, at most 4; export then import gives the same theme")
  (weight := 1) themeGen fun b =>
    let t := text b
    let asked := fetched t
    let r : Except String (ThemeSpec × ThemeRules.ThemeMode × ThemeImportReport) :=
      ThemeImport.ofTexts t includes "t.json"
    match r with
    | .error e =>
      firstFail [
        fun _ => expect (!e.isEmpty && !e.any (fun (c : Char) => c.toNat < 0x20)) fun _ =>
          s!"error {e.quote}",
        fun _ => expect (asked.all inside && asked.size ≤ ThemeImport.maxIncludes) fun _ =>
          s!"asked {asked}"]
    | .ok (sp, _, r) =>
      firstFail [
        fun _ => expect (sp.styles.size == ThemeSlot.all.size &&
            r.slotsSet + r.slotsDefault == ThemeSlot.all.size) fun _ => s!"{repr r}",
        fun _ => expect (asked.all inside && asked.size ≤ ThemeImport.maxIncludes) fun _ =>
          s!"asked {asked}",
        fun _ =>
          match ThemeImport.ofTexts (ThemeImport.exportText sp) with
          | .ok (sp', _, _) =>
            let diff := ThemeSlot.all.filter fun sl => sp'.get sl != sp.get sl
            expect (diff.isEmpty && sp'.name == sp.name && sp'.radiusPx == sp.radiusPx)
              fun _ => s!"export changed {diff.map (·.key)} {sp.name.quote}"
          | .error e => some s!"its export does not import: {e}"]

/-- This module's targets. -/
def targets : List Target := [themeImport]

end LeanTests.Fuzz.Theme
