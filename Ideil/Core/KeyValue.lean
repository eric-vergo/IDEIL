/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The `key = value` text format

The three line-based settings formats share these parts. The formats are `UIConfig`
(`Ideil/UI/Config.lean`), the session file (`Ideil/UI/SessionText.lean`) and theme files
(`Ideil/UI/ThemeSpec.lean`). The shared parts are:

* one `key = value` on each line;
* the reader skips `#` comments and blank lines;
* the reader ignores a UTF-8 byte-order mark on the first line;
* booleans are written `on` or `off`.

The formats are different in one rule, which is a parameter. The session and theme files permit a
value that contains `=` (a path, a theme name), and split the line at the first `=`. `UIConfig`
refuses such a value: it ignores a line with two `=`.
-/

namespace Ideil.Core.KeyValue

/-- `on` / `off`. -/
def boolStr : Bool → String | true => "on" | false => "off"

/-- `on`, `true` and `1` give true. `off`, `false` and `0` give false. All other text gives `none`.
-/
def parseBool? : String → Option Bool
  | "on" | "true" | "1" => some true
  | "off" | "false" | "0" => some false
  | _ => none

/-- The lines with a UTF-8 byte-order mark dropped from the first one. -/
def dropBom (ls : Array String) : Array String :=
  ls.modify 0 fun l => if l.startsWith "﻿" then (l.drop 1).toString else l

/-- True if the line `l` carries no setting: it is blank, or a `#` comment (`l` already trimmed).
-/
def isSkipped (l : String) : Bool := l.isEmpty || l.startsWith "#"

/-- `key = value`, with both parts trimmed. If `eqInValue` is true (the default), the line is split
at the first `=`, and the rest is the value. If it is `false`, the line must have exactly one `=`,
or the result is `none`. A line without `=` also gives `none`. -/
def splitKV? (l : String) (eqInValue : Bool := true) : Option (String × String) :=
  match l.splitOn "=" with
  | [k, v] => some (k.trimAscii.toString, v.trimAscii.toString)
  | k :: rest@(_ :: _ :: _) =>
    if eqInValue then
      some (k.trimAscii.toString, ("=".intercalate rest).trimAscii.toString)
    else none
  | _ => none

/-- The file's text: the lines joined by `\n`, newline-terminated. -/
def render (ls : Array String) : String := "\n".intercalate ls.toList ++ "\n"

/-- The file's lines (`render`'s inverse up to the final empty line, which every reader skips). -/
def lines (t : String) : Array String := (t.splitOn "\n").toArray

end Ideil.Core.KeyValue
