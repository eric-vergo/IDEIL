/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Scripted page actions and queries

The `web <id> <verb> [arg]` and `expect page <id> <query> …` steps of a GUI script
(`IdeilGui.Script`, `docs/QA-GUI.md`) act inside a web tab's page without real input: each is a
JavaScript expression evaluated in the tab's `WKWebView` (`c/ideil_gui_webtest.m`), or a native
verb (`@win`, `@find`, `@button:<title>`, `@close`) that acts on the view's window. Pure, so the
stub tests pin the scripts. A page action's answer is traced (`web … evalr`); a query's answer is
what `expect page` compares (`IdeilGui.Probe`).

Actions (`action`), each with what it does and what it answers:

* `click <css>`: scrolls the first match into view and clicks it (a link navigates: `lean:` links
  become IDEiL jumps); `clicked <tag>` / `missing`. The step stands for the user's press: the
  script sends IDEiL a press in the page with it (`pressVerb`), which is what lets a page's
  `lean:` link or link to another site act (`Ideil.UI.WebGate`); `eval` is a page script and
  sends none.
* `clicktext <text>`: the same for the first visible link / button / summary / label whose text
  contains `<text>`.
* `type <text>`: appends to the focused field (else the find bar's input) and fires `input`; the
  field's value.
* `key <Enter|S-Enter|Esc>`: a `keydown` on the focused field (else the find bar's input); `key`.
* `scroll <y>`: `scrollTo(0, y)`; the new `scrollY`.
* `eval <js>`: any expression; its value.
* `find`: the in-page find bar, as Cmd-F on the focused page (`c/ideil_gui_webfind.m`); `find`.
* `button <title>`: presses the detached window's strip button (`◀ ▶ ⟳ Lean Dock`); `pressed`.
* `close`: the detached window's close button; `closed`.

Queries (`query`): `url`, `title`, `scrolly`, `win`, `findcount` (the find bar's `n of m`),
`text <css>` (the first match's text), `count <css>`, `attr <name> <css>`, `js <expr>`.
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

/-- Whether a `web` verb stands for a press of the user's in the page (`click`, `clicktext`). -/
def pressVerb (verb : String) : Bool := verb == "click" || verb == "clicktext"

/-- The JavaScript (or native `@verb`) of a `web` action; `none` for an unknown verb. -/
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
  | _ => none

/-- The JavaScript (or native `@win`) of an `expect page` query (`words` after the tab id); `none`
for an unknown one. -/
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
