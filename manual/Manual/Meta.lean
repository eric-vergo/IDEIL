/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
module
public import VersoManual
public meta import VersoManual
public import Manual.Meta.Roles
public meta import Manual.Meta.Roles
public import Manual.Meta.Excerpt
public meta import Manual.Meta.Excerpt

/-!
# The manual's markup extensions

The IDEiL manual adds a few elements to the Manual genre of Verso. With them, each page writes keys,
menus and commands in the same way, and the stylesheet (`Manual.Style`) gives them one look:

* `{kbd}[Cmd-Shift-P]`: a key or key chord, drawn as key caps (`Cmd-K Cmd-P` is two chords).
* `{menu}[Help ▸ Documentation]`: a menu path, as the menu bar shows it.
* `{cmd}[Help: Documentation]`: a command as the command palette lists it.
* `:::hero` … `:::`: the banner of the landing page (the logo, the title line, the tagline).
* `:::cards` … `:::`: a grid of cards, one for each block in it, for the landing page and the part
  overviews. Each block usually has a first paragraph like a heading, and a sentence.
* `:::callout "note"` … `:::` (also `"tip"`, `"warning"`): an aside that stands out from the text.
* `{api}` with the module name in backticks: a module name linked to its page in the API reference.
  A module without a page makes the build fail.
* `{buildIdentity}`: the build identity of the app that shows the page (filled in when the app is
  bundled).
* `{moduleDoc Ideil.Project.Serve}`: the docstring of a module (`/-! … -/`), rendered as Markdown
  in the same way as `{docstring}` renders the docstring of a declaration. The API reference opens
  the page of each module with it.
* `{declSource N}` and `{declSig N}` (also `{declSig}` with the name in backticks): the source or
  the signature of a declaration, highlighted with hovers, from the code that the docs build
  compiles (`Manual.Meta.Excerpt`).
* `{file}`, `{env}` and `{cfun}` with a path, an `IDEIL_*` variable or the name of a C function in
  backticks: names that the build checks against the repository when it builds the page
  (`Manual.Meta.Roles`).

Use these instead of plain backticks. Then a renamed declaration, file, variable or C function makes
the docs build fail. `scripts/docs-ratchet.py` counts the plain spans that could be one of these
roles.

Each element is an inline or block extension with an HTML rendering and a plain TeX rendering. Thus
the manual still builds for print.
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
    let caps := (keysOf c).toArray.map fun k => html%{<kbd>{.text k}</kbd>}
    html%{<kbd class="ideil-chord">{caps}</kbd>}
  html%{<span class="ideil-kbd">{chords.toArray.map one}</span>}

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
      pure html%{<span class="ideil-menu">{← content.mapM go}</span>}

inline_extension Inline.cmd where
  traverse _ _ _ := pure none
  toTeX := some fun go _ _ content => content.mapM go
  toHtml :=
    open Verso.Output.Html in
    some fun go _ _ content => do
      pure html%{<span class="ideil-cmd">{← content.mapM go}</span>}

/-- The text of a role's argument (its plain text and code pieces). -/
meta def roleText (args : Array Lean.Syntax) : DocElabM String := do
  return inlineToString (← Lean.getEnv) (mkNullNode args)

/-- A key or key chord: `{kbd}[Cmd-Shift-P]`. -/
@[role]
meta def kbd : RoleExpanderOf Unit
  | (), args => do
    let label ← roleText args
    ``(Inline.other (Inline.kbd $(quote label)) #[Inline.code $(quote label)])

/-- A module name linked to the module's page in the API reference (tag `api-<module>`, the pages
`scripts/api-coverage.sh` writes): `{api}` followed by the name in backticks. -/
@[role]
meta def api : RoleExpanderOf Unit
  | (), args => do
    let name ← roleText args
    ``(Inline.other (Verso.Genre.Manual.Inline.ref $(quote ("api-" ++ name)) none none)
        #[Inline.code $(quote name)])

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
  open Verso.Output.Html in html%{<div class={cls}>{body}</div>}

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

block_extension Block.buildIdentity where
  traverse _ _ _ := pure none
  toTeX := some fun _ _ _ _ _ => pure (.text "development build")
  toHtml := some fun _ _ _ _ _ => do
    return .raw ("<p class=\"ideil-identity-line\"><code><!--ideil-identity-->" ++
      "development build, not stamped<!--/ideil-identity--></code></p>")

/-- The build identity of the app that shows the page: `{buildIdentity}` (the "This Build" page).
The manual is built unstamped; `scripts/bundle-app.sh` writes the identity between the HTML
comment markers when it copies the manual into the app (`scripts/identity.sh html`). -/
@[block_command]
meta def buildIdentity : BlockCommandOf Unit
  | () => ``(Block.other Block.buildIdentity #[])

/-- The HTML of a screenshot: a figure with one picture, or a dark and a light one of which the
stylesheet shows the one that matches the page's theme (`shots/<name>-dark.png`,
`shots/<name>-light.png`), and the caption. Every picture is loaded lazily: the variant of the
other theme, hidden, is fetched only once its theme is on (the flow `docs` checks both themes). -/
def shotHtml (name : String) (pair : Bool) (alt : String) (caption : Verso.Output.Html) :
    Verso.Output.Html :=
  open Verso.Output.Html in
  let img (file cls : String) : Verso.Output.Html :=
    html%{<img src={"shots/" ++ file} alt={alt} class={cls} loading="lazy"/>}
  let pics : Verso.Output.Html :=
    if pair then
      .seq #[img s!"{name}-dark.png" "ideil-shot-dark", img s!"{name}-light.png" "ideil-shot-light"]
    else img s!"{name}.png" "ideil-shot-one"
  html%{<figure class="ideil-shot">{pics}<figcaption>{caption}</figcaption></figure>}

block_extension Block.shot (name : String) (pair : Bool) (alt : String) where
  data := Json.arr #[Json.str name, Json.bool pair, Json.str alt]
  traverse _ _ _ := pure none
  toTeX := some fun _ go _ _ content => content.mapM go
  toHtml := some fun _ go _ data content => do
    match data with
    | .arr #[.str n, .bool p, .str a] => return shotHtml n p a (← content.mapM go)
    | _ => return .empty

/-- The arguments of `shot`: the screenshot's name (`manual/static/shots/<name>.png`, or a dark
and a light file `<name>-dark.png` / `<name>-light.png`) and its alternative text. -/
structure ShotArgs where
  name : String
  alt : String

meta instance : FromArgs ShotArgs DocElabM where
  fromArgs := ShotArgs.mk <$> .positional `name .string <*> .positional `alt .string

/-- Whether a screenshot file exists (the manual builds in `manual/`; the shots live in
`static/shots/`, written by `scripts/docs-shots.sh`). -/
meta def shotExists (file : String) : IO Bool := do
  for d in ["static/shots", "manual/static/shots"] do
    if ← System.FilePath.pathExists (System.FilePath.mk d / file) then return true
  return false

/-- A screenshot with its caption (the blocks inside): `:::shot "editing" "The editor"`. With
both `<name>-dark.png` and `<name>-light.png` present the page shows the one of its theme. A
missing file fails the build. -/
@[directive]
meta def shot : DirectiveExpanderOf ShotArgs
  | {name, alt}, blocks => do
    let pair ← shotExists s!"{name}-dark.png" <&&> shotExists s!"{name}-light.png"
    unless pair || (← shotExists s!"{name}.png") do
      throwError "screenshot {name}: neither static/shots/{name}.png nor the -dark / -light \
        pair exists (run bash scripts/docs-shots.sh)"
    ``(Block.other (Block.shot $(quote name) $(quote pair) $(quote alt))
        #[$[$(← blocks.mapM elabBlock)],*])

end IdeilManual
