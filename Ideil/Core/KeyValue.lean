/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The `key = value` text format

Round 6 B2: the pieces the three line-based settings formats share — `UIConfig`
(`Ideil/UI/Config.lean`), the session file (`Ideil/UI/SessionText.lean`) and theme files
(`Ideil/UI/ThemeSpec.lean`): one `key = value` per line, `#` comments and blank lines skipped, a
UTF-8 byte-order mark on the first line ignored, booleans written `on`/`off`.

The formats differ in one rule, kept as a parameter: a value containing `=` (a path, a theme
name) is allowed by the session and theme files (split at the first `=`) and refused by
`UIConfig` (a line with two `=` is ignored).
-/

namespace Ideil.Core.KeyValue

/-- `on` / `off`. -/
def boolStr : Bool → String | true => "on" | false => "off"

/-- `on`, `true`, `1` / `off`, `false`, `0`; anything else `none`. -/
def parseBool? : String → Option Bool
  | "on" | "true" | "1" => some true
  | "off" | "false" | "0" => some false
  | _ => none

/-- The lines with a UTF-8 byte-order mark dropped from the first one (round 5 B7, T5-01). -/
def dropBom (ls : Array String) : Array String :=
  ls.modify 0 fun l => if l.startsWith "﻿" then (l.drop 1).toString else l

/-- A line that carries no setting: blank, or a `#` comment (`l` already trimmed). -/
def isSkipped (l : String) : Bool := l.isEmpty || l.startsWith "#"

/-- `key = value`, both trimmed. `eqInValue` (default): split at the first `=`, the rest is the
value; `false`: exactly one `=`, else `none`. `none` also without any `=`. -/
def splitKV? (l : String) (eqInValue : Bool := true) : Option (String × String) :=
  match l.splitOn "=" with
  | [k, v] => some (k.trimAscii.toString, v.trimAscii.toString)
  | k :: rest@(_ :: _ :: _) =>
    if eqInValue then some (k.trimAscii.toString, ("=".intercalate rest).trimAscii.toString) else none
  | _ => none

/-- The file's text: the lines joined by `\n`, newline-terminated. -/
def render (ls : Array String) : String := "\n".intercalate ls.toList ++ "\n"

/-- The file's lines (`render`'s inverse up to the final empty line, which every reader skips). -/
def lines (t : String) : Array String := (t.splitOn "\n").toArray

end Ideil.Core.KeyValue
