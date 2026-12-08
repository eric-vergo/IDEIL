/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Scripted page actions and queries

The `web <id> <verb> [arg]` and `expect page <id> <query> …` steps of a GUI script
(`IdeilGui.Script`, `docs/QA-GUI.md`) act inside the page of a web tab without real input. Each is
a JavaScript expression evaluated in the `WKWebView` of the tab (`c/ideil_gui_webtest.m`). Else it
is a native verb (`@win`, `@find`, `@button:<title>`, `@close`, `@hit:<verb>`)
that acts on the window of the view. The module is pure, so the stub tests fix the scripts. The
answer of a page action is traced (`web … evalr`). The answer of a query is what `expect page`
compares
(`IdeilGui.Probe`).

Actions (`action`), each with what it does and what it answers:

* `click <css>`: scrolls the first match into view and clicks it (a link navigates, and `lean:`
  links become IDEiL jumps). It answers `clicked <tag>` or `missing`. The step stands for the
  press of the user. With it, the script sends IDEiL a press in the page (`pressVerb`). This lets a
  `lean:` link of a page, or a link to a different site, act (`Ideil.UI.WebGate`). `eval` is a
  page script, and sends none.
* `clicktext <text>`: the same for the first visible link, button, summary or label whose text
  contains `<text>`.
* `type <text>`: adds to the focused field (else the input of the find bar) and fires `input`. It
  answers the value of the field.
* `key <Enter|S-Enter|Esc>`: a `keydown` on the focused field (else the input of the find bar).
  It answers `key`.
* `scroll <y>`: `scrollTo(0, y)`. It answers the new `scrollY`.
* `eval <js>`: any expression. It answers its value.
* `find`: the in-page find bar, as Cmd-F on the focused page (`c/ideil_gui_webfind.m`). It answers
  `find`.
* `button <title>`: presses the strip button of the detached window (`◀ ▶ ⟳ Lean Dock`). It answers
  `pressed`.
* `close`: the close button of the detached window. It answers `closed`.
* `hit <verb>`: an old left press, which AppKit made the current event but did not dispatch, then
  the calls of `hitTest:` that AppKit makes outside a click (cursor updates, layout) on the host
  view of the page. With `out` the press is outside the page, and the host gets two calls at its
  middle. With `in` the press is at the middle of the page, and the host gets a call one point
  beside it, then two calls at it.
  With `hole` the press is at the middle of the page, in a hole of an overlay there: the host gets
  a call there, then the hole goes and the host gets a second call. With `under` the press is
  outside the page, then the host moves under it and gets a call at the press. With `shown` the
  press is at the middle of the page, the host is hidden and shown, and gets a call there. With
  `window` the press is at the middle of the page, the host leaves its window and comes back, and
  gets a call there. It answers `old press <verb>`. The host reports a press in the page (`focus`)
  only for a press that AppKit dispatches at that point, and one time: not for a press that it was
  asked about at its point before, nor for one that was current when the host was placed, shown or
  moved to a window.

Queries (`query`): `url`, `title`, `scrolly`, `win`, `findcount` (the `n of m` of the find bar),
`text <css>` (the text of the first match), `count <css>`, `attr <name> <css>`, `js <expr>`.
-/

namespace IdeilGui.WebTest

/-- `s` as a single-quoted JavaScript string literal. -/
def lit (s : String) : String :=
  "'" ++ s.foldl (fun acc c => acc ++ match c with
    | '\\' => "\\\\" | '\'' => "\\'" | '\n' => "\\n" | '\r' => "\\r" | '\t' => "\\t"
    | '<' => "\\x3c" | c => c.toString) "" ++ "'"

/-- An expression evaluated as a string, errors as `error: <message>`. -/
def wrap (body : String) : String :=
  s!"(function()\{try\{var r=(function()\{{body}})();\
    return r===undefined?'undefined':(typeof r==='string'?r:JSON.stringify(r))}\
    catch(e)\{return 'error: '+e}})()"

/-- The focused field, else the in-page find bar's input. -/
def fieldJs : String :=
  "var d=document,e=d.activeElement;\
    if(!e||e===d.body){var b=d.getElementById('ideil-find');e=b?b.querySelector('input'):null}"

/-- True if a `web` verb stands for a press of the user in the page (`click`, `clicktext`). -/
def pressVerb (verb : String) : Bool := verb == "click" || verb == "clicktext"

/-- The JavaScript (or native `@verb`) of a `web` action. The result is `none` for an unknown verb.
-/
def action (verb arg : String) : Option String :=
  match verb with
  | "click" =>
      some <| wrap s!"var e=document.querySelector({lit arg});if(!e)return 'missing';\
        e.scrollIntoView(\{block:'center'});e.click();return 'clicked '+e.tagName.toLowerCase()"
  | "clicktext" =>
      some <| wrap s!"var t={lit arg},\
        L=document.querySelectorAll('a,button,summary,label,[role=button],[onclick]');\
        for(var i=0;i<L.length;i++)\{var e=L[i];\
        if((e.innerText||e.textContent||'').indexOf(t)>=0&&\
        (!e.checkVisibility||e.checkVisibility()))\{e.scrollIntoView(\{block:'center'});\
        e.click();return 'clicked '+e.tagName.toLowerCase()}}return 'missing'"
  | "type" =>
      some <| wrap s!"{fieldJs};if(!e)return 'no field';e.focus();\
        e.value=(e.value||'')+{lit arg};\
        e.dispatchEvent(new Event('input',\{bubbles:true}));return e.value"
  | "key" =>
    let (k, sh) := match arg with
      | "S-Enter" => ("Enter", true) | "Esc" | "Escape" => ("Escape", false) | k => (k, false)
    some <|
      wrap s!"{fieldJs};if(!e)return 'no field';\
        e.dispatchEvent(new KeyboardEvent('keydown',\{key:{lit k},\
        shiftKey:{if sh then "true" else "false"},bubbles:true,cancelable:true}));return 'key'"
  | "scroll" =>
      some <| wrap s!"window.scrollTo(0,{(arg.toNat?.getD 0)});return Math.round(window.scrollY)"
  | "eval" => some <| wrap s!"return ({arg})"
  | "find" => some "@find"
  | "button" => some s!"@button:{arg}"
  | "close" => some "@close"
  | "hit" => some s!"@hit:{arg}"
  | _ => none

/-- The JavaScript (or native `@win`) of an `expect page` query (`words` after the tab id). The
result is `none` for an unknown query. -/
def query (words : List String) : Option String :=
  match words with
  | ["url"] => some <| wrap "return location.href"
  | ["title"] => some <| wrap "return document.title"
  | ["scrolly"] => some <| wrap "return Math.round(window.scrollY)"
  | ["win"] => some "@win"
  | ["findcount"] =>
      some <| wrap "var b=document.getElementById('ideil-find');\
        return b?b.querySelector('span').textContent:'(no bar)'"
  | "text" :: css@(_ :: _) =>
      some <| wrap s!"var e=document.querySelector({lit (" ".intercalate css)});\
        return e?(e.innerText||e.textContent).trim():'(none)'"
  | "count" :: css@(_ :: _) =>
      some <| wrap s!"return document.querySelectorAll({lit (" ".intercalate css)}).length"
  | "attr" :: name :: css@(_ :: _) =>
      some <| wrap s!"var e=document.querySelector({lit (" ".intercalate css)});\
        return e?String(e.getAttribute({lit name})):'(none)'"
  | "js" :: e@(_ :: _) => some <| wrap s!"return ({" ".intercalate e})"
  | _ => none

end IdeilGui.WebTest
