/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
module
public import VersoManual
public meta import VersoManual

/-!
# The manual's markup extensions

The few elements the IDEiL manual adds to Verso's Manual genre, so that every page writes keys,
menus and commands the same way and the stylesheet (`Manual.Meta.Style`) gives them one look:

* `{kbd}[Cmd-Shift-P]` — a key or key chord, drawn as key caps (`Cmd-K Cmd-P` is two chords);
* `{menu}[Help ▸ Documentation]` — a menu path, as the menu bar shows it;
* `{cmd}[Help: Documentation]` — a command as the command palette lists it;
* `:::hero` … `:::` — the landing page's banner (the logo, the title line, the tagline);
* `:::cards` … `:::` — a grid of cards, one per block inside (each usually a heading-like first
  paragraph and a sentence), for the landing page and the part overviews;
* `:::callout "note"` … `:::` (also `"tip"`, `"warning"`) — an aside that stands out from the
  text;
* `{moduleDoc Ideil.Project.Serve}` — a module's docstring (`/-! … -/`), rendered as Markdown
  the way `{docstring}` renders a declaration's; the API reference opens each module's page with it.

Each is an inline or block extension with an HTML rendering and a plain TeX one, so the manual
still builds for print.
-/

open Verso Genre Manual Doc Elab ArgParse
open Lean (ToJson FromJson Json quote mkNullNode)

public section

namespace IdeilManual

/-- The HTML of a key label: each chord a `<kbd>` group, each key of a chord its own `<kbd>`
(`Cmd-Shift-P` → three caps, Cmd, Shift and P; `Cmd--` ends in the `-` key). -/
def kbdHtml (label : String) : Verso.Output.Html :=
  open Verso.Output.Html in
  let chords := label.splitOn " " |>.filter (!·.isEmpty)
  let keysOf (c : String) : List String :=
    if c.endsWith "--" then (((c.dropEnd 2).toString.splitOn "-").filter (!·.isEmpty)) ++ ["-"]
    else (c.splitOn "-").filter (!·.isEmpty)
  let one (c : String) : Verso.Output.Html :=
    let caps := (keysOf c).toArray.map fun k => {{<kbd>{{Verso.Output.Html.text true k}}</kbd>}}
    {{<kbd class="ideil-chord">{{caps}}</kbd>}}
  {{<span class="ideil-kbd">{{chords.toArray.map one}}</span>}}

inline_extension Inline.kbd (label : String) where
  data := Json.str label
  traverse _ _ _ := pure none
  toTeX := some fun go _ _ content => content.mapM go
  toHtml := some fun _ _ data _ => do
    match data with
    | .str l => pure (kbdHtml l)
    | _ => pure .empty

inline_extension Inline.menu where
  traverse _ _ _ := pure none
  toTeX := some fun go _ _ content => content.mapM go
  toHtml :=
    open Verso.Output.Html in
    some fun go _ _ content => do
      pure {{<span class="ideil-menu">{{← content.mapM go}}</span>}}

inline_extension Inline.cmd where
  traverse _ _ _ := pure none
  toTeX := some fun go _ _ content => content.mapM go
  toHtml :=
    open Verso.Output.Html in
    some fun go _ _ content => do
      pure {{<span class="ideil-cmd">{{← content.mapM go}}</span>}}

/-- The text of a role's argument (its plain text and code pieces). -/
meta def roleText (args : Array Lean.Syntax) : DocElabM String := do
  return inlineToString (← Lean.getEnv) (mkNullNode args)

/-- A key or key chord: `{kbd}[Cmd-Shift-P]`. -/
@[role]
meta def kbd : RoleExpanderOf Unit
  | (), args => do
    let label ← roleText args
    ``(Inline.other (Inline.kbd $(quote label)) #[Inline.code $(quote label)])

/-- A menu path: `{menu}[Help ▸ Documentation]`. -/
@[role]
meta def menu : RoleExpanderOf Unit
  | (), args => do
    ``(Inline.other Inline.menu #[$[$(← args.mapM elabInline)],*])

/-- A command as the palette lists it: `{cmd}[Help: Documentation]`. -/
@[role]
meta def cmd : RoleExpanderOf Unit
  | (), args => do
    ``(Inline.other Inline.cmd #[$[$(← args.mapM elabInline)],*])

/-- A block wrapped in `<div class="…">` (TeX: the blocks as they are). -/
def divHtml (cls : String) (body : Verso.Output.Html) : Verso.Output.Html :=
  open Verso.Output.Html in {{<div class={{cls}}>{{body}}</div>}}

block_extension Block.hero where
  traverse _ _ _ := pure none
  toTeX := some fun _ go _ _ content => content.mapM go
  toHtml := some fun _ go _ _ content => do
    return divHtml "ideil-hero" (← content.mapM go)

block_extension Block.cards where
  traverse _ _ _ := pure none
  toTeX := some fun _ go _ _ content => content.mapM go
  toHtml := some fun _ go _ _ content => do
    let cards ← content.mapM fun b => return divHtml "ideil-card" (← go b)
    return divHtml "ideil-cards" (.seq cards)

block_extension Block.callout (kind : String) where
  data := Json.str kind
  traverse _ _ _ := pure none
  toTeX := some fun _ go _ _ content => content.mapM go
  toHtml := some fun _ go _ data content => do
    let k := match data with | .str k => k | _ => "note"
    return divHtml s!"ideil-callout ideil-callout-{k}" (← content.mapM go)

/-- The landing page's banner. -/
@[directive]
meta def hero : DirectiveExpanderOf Unit
  | (), blocks => do
    ``(Block.other Block.hero #[$[$(← blocks.mapM elabBlock)],*])

/-- A grid of cards: each block inside is one card. -/
@[directive]
meta def cards : DirectiveExpanderOf Unit
  | (), blocks => do
    ``(Block.other Block.cards #[$[$(← blocks.mapM elabBlock)],*])

/-- The kind of a callout: `note` (default), `tip` or `warning`. -/
structure CalloutArgs where
  kind : String

meta instance : FromArgs CalloutArgs DocElabM where
  fromArgs := CalloutArgs.mk <$> .positional `kind .string

/-- An aside: `:::callout "tip"`. -/
@[directive]
meta def callout : DirectiveExpanderOf CalloutArgs
  | {kind}, blocks => do
    unless ["note", "tip", "warning"].contains kind do
      throwError "callout kind must be \"note\", \"tip\" or \"warning\", not {repr kind}"
    ``(Block.other (Block.callout $(quote kind)) #[$[$(← blocks.mapM elabBlock)],*])

/-- The argument of `moduleDoc`: the module's name. -/
structure ModuleDocArgs where
  name : Lean.Ident

meta instance : FromArgs ModuleDocArgs DocElabM where
  fromArgs := ModuleDocArgs.mk <$> .positional `name .ident "the module's name"

/-- A module's docstrings (`/-! … -/`, in order), as Markdown: `{moduleDoc Ideil.Project.Serve}`.
The module must be imported by the page. Headings become bold paragraphs (the page has its own
title), and code is elaborated as Lean where it can be, as in `{docstring}`. -/
@[block_command]
meta def moduleDoc : BlockCommandOf ModuleDocArgs
  | {name} => do
    let mod := name.getId
    let some docs := Lean.getModuleDoc? (← Lean.getEnv) mod
      | throwErrorAt name
          "No module docstring for {mod}: is the module imported, and does it have one?"
    let mut out : Array Lean.Term := #[]
    for d in docs do
      let some ast := MD4Lean.parse d.doc
        | throwErrorAt name "Failed to parse the module docstring of {mod} as Markdown"
      out := out ++ (← ast.blocks.mapM (blockFromMarkdownWithLean []))
    ``(Block.concat #[$out,*])

end IdeilManual
