/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Color
import Ideil.UI.State.Nav
import Ideil.UI.State.Cmd
import Ideil.UI.State.Access
import Ideil.UI.State.Blueprint
import Ideil.UI.State.Record
import Ideil.UI.TrustPolicy

/-!
# The trust prompt and the restricted-mode banner

The surfaces of workspace trust, drawn by IDEiL in both front ends (no native dialog):

* **The prompt** (`trustDialog`, `State.openTrustPrompt`): a modal `Dialog` titled
  "Trust this folder?" whose body says that the folder can run code when IDEiL checks it and names
  each subject (`TrustSubject`: the Lake project, the Git repository, or the Lean file, by path),
  with **Trust** (`Command.trustGrant`: the shell records exactly those subjects) and **Stay
  restricted**. The message line says the same in one line, so the terminal UI's message line asks
  as well. **Stay restricted** is remembered on disk for exactly those subjects
  (`AppJob.rememberRestricted`, `Ideil.Project.Trust.rememberRestricted`): the prompt is not shown
  for them again, in this session or the next, while the banner still is. Esc closes the prompt for
  this session only (`TrustView.asked`). When a subject's choice is remembered, the prompt (opened
  by `Workspace: Manage Trust…`, the banner's **Trust…** or a refused action) says so and offers
  **Forget Choice** (`AppJob.forgetRestricted`).
* **The banner** (`Banner`): a row under the command bar, across the window, while a subject of
  the workspace root or of the active Lean file is in restricted mode (`TrustView.bannerShown`):
  the restricted-mode notice, a **Trust…** button that opens the prompt, and a `×` that closes
  the banner for those subjects for this session (the command `Workspace: Manage Trust…` still
  opens the prompt). The cells are drawn here (`Banner.draw`); the GUI draws the same row in
  pixels (`Ideil.UI.PxTrust`), each control over its cells, so one mouse rule (`Banner.hitAt`)
  serves both.

The reducer side (the checks, the answers, the grant) is `Ideil/UI/RunTrust.lean`.

## References

* `docs/decisions/WP7-TR7-trust-prompt.md`; VS Code's workspace trust dialog and its
  restricted-mode banner (`src/vs/workbench/contrib/workspace/browser/workspace.contribution.ts`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace TrustPrompt

/-- The prompt's title. -/
def title : String := "Trust this folder?"

/-- The **Trust** button's label. -/
def trustLabel : String := "Trust"

/-- The **Stay restricted** button's label. -/
def stayLabel : String := "Stay restricted"

/-- The **Forget Choice** button's label: forget a remembered **Stay restricted**. -/
def forgetLabel : String := "Forget Choice"

/-- The subjects among `ts` whose **Stay restricted** is remembered. -/
def remembered (ts : Array TrustSubject) : Array TrustSubject := ts.filter (·.remembered)

/-- What `ts` are called in one line: the names, joined (`proj`, `proj, notes.lean`). -/
def names (ts : Array TrustSubject) : String := ", ".intercalate (ts.map (·.name)).toList

/-- What the prompt says will run once the folder is trusted, beyond checking a file: Lake
elaborates the lakefile, runs the project's `post_update` hooks when it first resolves the
dependencies and may fetch them from the network; a file's own commands (`#eval`, `run_cmd`) and
the `initialize` blocks of the modules it imports run as it is checked, and the project's native
libraries and plugins are loaded; and the user's commit and stash from IDEiL run the repository's
git hooks, as `git` in a terminal would. -/
def afterTrust : Array String :=
  #["After Trust, IDEiL runs its lakefile and Lean files;",
    "Lake may run its update hooks and fetch dependencies;",
    "your commits and stashes run its git hooks."]

/-- The body of the prompt for subjects `ts`; `why` are optional first lines (what was refused).
Each line fits the GUI's dialog (480 points); a subject's kind comes before its path, so a long path
loses its end, not its kind. For a folder the body says that its trust covers every folder inside
it (a record covers everything below it, `TrustStore.covers`). -/
def body (ts : Array TrustSubject) (why : Array String := #[]) : Array String :=
  let one := ts.size == 1
  let what := if ts.all (·.kind == .file) then (if one then "This file" else "These files")
    else if one then "This folder" else "These folders"
  let head := if why.isEmpty then #[] else why.push ""
  head ++ #[s!"{what} can run code when IDEiL checks {if one then "it" else "them"}:"] ++
    ts.map (fun t => s!"  {t.kind.noun}: {t.path}") ++
    #["", s!"Trust {if one then "it" else "them"} only if you trust the authors."] ++
    afterTrust ++
    (if ts.all (·.kind == .file) then #[]
     else #["Trusting a folder also trusts every folder inside it."]) ++
    #["Restricted mode: you can read, search and edit;",
      "Lean, Lake, Git and the blueprint site stay off."] ++
    (if (remembered ts).isEmpty then #[]
     else #["", s!"You chose {stayLabel} for {names (remembered ts)}:",
       "IDEiL does not ask again until you forget the choice."])

/-- The prompt for subjects `ts` (`why`: see `body`): **Trust**, **Forget Choice** when a
subject's **Stay restricted** is remembered, and **Stay restricted**, which remembers the choice
for every subject named. The selection starts on **Stay restricted**, so Enter alone never trusts;
Esc closes the prompt for this session only. -/
def trustDialog (ts : Array TrustSubject) (why : Array String := #[]) : Dialog :=
  let ps := ts.map (·.path)
  let forget := (remembered ts).map (·.path)
  let buttons := #[(trustLabel, DialogAction.run .trustGrant)] ++
    (if forget.isEmpty then #[] else #[(forgetLabel, .forgetRestricted forget)]) ++
    #[(stayLabel, .stayRestricted ps)]
  { title, body := body ts why, sel := buttons.size - 1, buttons }

/-- The title of `Workspace: Manage Trust…`'s dialog for a trusted folder. -/
def manageTitle : String := "Workspace Trust"

/-- The **Stop Trusting** button's label. -/
def stopLabel : String := "Stop Trusting"

/-- The trust records that cover subjects `ts`, each once, in order. -/
def records (ts : Array TrustSubject) : Array String :=
  ts.foldl (fun acc t => t.records.foldl (fun a r => if a.contains r then a else a.push r) acc) #[]

/-- The body of `Workspace: Manage Trust…` for trusted subjects `ts`: their state, the trusted
folders that cover them (VS Code's Manage Workspace Trust lists the trusted folders), and what
**Stop Trusting** does. A record shown is a folder `/` stands for every folder. -/
def manageBody (ts : Array TrustSubject) : Array String :=
  let rs := records ts
  #["Trusted: Lean, Lake, Git and the blueprint site are on for"] ++
    ts.map (fun t => s!"  {t.kind.noun}: {t.path}") ++
    #["", if rs.size == 1 then "The trusted folder that covers it:"
      else "The trusted folders that cover it:"] ++
    rs.map (fun r => s!"  {if r.isEmpty then "/" else r}") ++
    #["", "Stop Trusting removes these records: the folder's engines,",
      "builds and sites stop, and it is in restricted mode."]

/-- `Workspace: Manage Trust…` for trusted subjects `ts`: their state and records, with **Stop
Trusting** (it removes `records ts`) and **Close**, selected, so Enter alone changes nothing. -/
def manageDialog (ts : Array TrustSubject) : Dialog :=
  { title := manageTitle, body := manageBody ts, sel := 1,
    buttons := #[(stopLabel, .revokeTrust (records ts)), ("Close", .cancel)] }

/-- The message line while the prompt is up (the terminal UI reads it as the question). -/
def question (ts : Array TrustSubject) : String :=
  s!"Trust {names ts}? Its code runs when IDEiL checks it ({trustLabel} / {stayLabel})"

end TrustPrompt

namespace State

/-- Open the prompt for subjects `ts`, whatever asked (`why`: its first lines). They count as
asked, and the prompt's **Trust** records exactly them (`TrustView.prompting`). Another surface
that needs a folder trusted (a Library download, an automatic blueprint) asks for its subjects
(`AppJob.checkTrust`) and calls this with the restricted ones; the answer comes back as
`AppMsg.trustGranted` with their paths. -/
def openTrustPromptFor (s : State) (ts : Array TrustSubject) (why : Array String := #[]) : State :=
  let fresh := (ts.map fun (t : TrustSubject) => t.path).filter (!s.trust.asked.contains ·)
  let s := { s with trust := { s.trust with asked := s.trust.asked ++ fresh, prompting := ts } }
  { s.openDialog (TrustPrompt.trustDialog ts why) with message := TrustPrompt.question ts }

/-- Open the trust prompt for the restricted subjects of the root and the active file (`why`: first
lines saying what was refused). `none` when nothing is restricted. -/
def openTrustPrompt? (s : State) (why : Array String := #[]) : Option State :=
  let ts := s.trust.restricted
  if !s.trust.enabled || ts.isEmpty then none else some (s.openTrustPromptFor ts why)

/-- The blueprint site of this workspace is refused by workspace trust: its Lake project is known
to be in restricted mode (`allowed` over `AppJob.serveSite`). With no answer yet the shell's
chokepoint decides. -/
def siteRefused (s : State) : Bool :=
  match s.trust.lakeLevel? with
  | some t => s.trust.enabled && !allowed t (.io (.serveSite s.blueprint.outDir))
  | none => false

/-- The first lines of the prompt a refused site opens. -/
def siteWhy : Array String :=
  #["IDEiL shows this folder's blueprint site", "only once you trust the folder."]

/-- A blueprint open (`o`) refused by workspace trust: it waits for the folder's trust
(`SiteState.afterTrust?`) and the prompt opens, so the refusal is one press away from the site;
with nothing to ask (the prompt was answered by another window) the refusal is said. -/
def trustSiteRefused (s : State) (o : SiteOpen) : State × Array Cmd :=
  let s := { s with site := { s.site with pending? := none, afterTrust? := some o } }
  match s.openTrustPrompt? siteWhy with
  | some s => (s, #[])
  | none => s.say (Trust.refusal .site)

end State

namespace Banner

/-- An explicit colour's 8-bit value (`none` for the default and the ANSI colours). -/
private def rgb? : Color → Option Core.Color.Rgb
  | .rgb r g b => some ⟨r, g, b⟩
  | _ => none

/-- The contrast the banner's text needs on its background: WCAG's 4.5:1 for text. -/
def minContrast : Float := 4.5

/-- The contrast the banner's icon needs on its background: WCAG's 3:1 for a graphical object. -/
def minIconContrast : Float := 3.0

/-- The banner's background and foreground in theme `th`: the theme's `banner` slot
(`banner.background`, `banner.foreground`), each of its colours defaulting to the list's active
selection as VS Code's banner does (a theme that leaves that background default gets the accent).
The foreground is kept when it reaches `minContrast` on the background, else white or black,
whichever contrasts more, so the text stays readable in any theme. -/
def colors (th : Theme) : Color × Color :=
  let accent := match th.accent.fg with | .default => th.tabUnderline | c => c
  let bg := th.bgOr .banner (th.bgOr .listActiveSel accent)
  let fg := th.fgOr .banner (th.fgOr .listActiveSel th.editor.fg)
  match rgb? bg with
  | none => (bg, fg)
  | some b =>
    if (rgb? fg).any (Core.Color.contrast · b ≥ minContrast) then (bg, fg)
    else if Core.Color.contrast Core.Color.Rgb.white b ≥
        Core.Color.contrast Core.Color.Rgb.black b then
      (bg, .rgb 255 255 255)
    else (bg, .rgb 0 0 0)

/-- The shield's colour in theme `th`: the `bannerIcon` slot (`banner.iconForeground`) when it
is an explicit colour that reaches `minIconContrast` on the banner's background, else the
banner's text colour. -/
def iconColor (th : Theme) : Color :=
  let (bg, fg) := colors th
  match (th.get .bannerIcon).fg, rgb? bg with
  | c@(.rgb r g b), some bb =>
    if Core.Color.contrast ⟨r, g, b⟩ bb ≥ minIconContrast then c else fg
  | _, _ => fg

/-- The banner's terminal style: the banner slot's colours when the theme sets its background
(readable by `colors`), else the panel header's style. -/
def style (th : Theme) : Style :=
  match (th.get .banner).bg with
  | .default => th.panelHeader
  | _ => let (bg, fg) := colors th; { fg, bg, bold := th.panelHeader.bold }

/-- The banner's text for subjects `ts`. -/
def text (ts : Array TrustSubject) : String :=
  s!"Restricted mode: Lean, Lake, Git and the blueprint site are off for {TrustPrompt.names ts}"

/-- The **Trust…** button's label. -/
def trustLabel : String := "Trust…"

/-- A control of the banner. -/
inductive Hit
  /-- **Trust…**: open the prompt. -/
  | trust
  /-- `×`: close the banner for this session. -/
  | close
deriving Repr, BEq, Inhabited

/-- The cells of the controls on a banner row `r`: (**Trust…**'s first column, its width, the
`×`'s column). -/
def cols (r : Rect) : Nat × Nat × Nat :=
  let w := trustLabel.length + 2
  let close := r.x + r.w - min (r.x + r.w) 3
  (close - min close (w + 2), w, close)

/-- The control under cell (col, row) of layout `l`. -/
def hitAt (l : Layout) (col row : Nat) : Option Hit :=
  let r := l.banner
  if r.isEmpty || row != r.y then none else
  let (tx, tw, cx) := cols r
  if tx ≤ col && col < tx + tw then some .trust
  else if cx ≤ col && col < cx + 2 then some .close else none

/-- Draw the banner of state `s` into its row of layout `l`: the notice on the left, ` Trust… `
and `×` at the right, in the panel header's style. -/
def draw (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let r := l.banner
  if r.isEmpty then return scr
  let st := style s.theme
  let mut scr := scr.fill r.y r.x r.w { ch := ' ', style := st }
  let (tx, tw, cx) := cols r
  scr := scr.putStr r.y (r.x + 1) (ellipsize (text s.trust.bannerSubjects) (tx - min tx (r.x + 2)))
    st
  scr := scr.putStr r.y tx s!" {trustLabel} " { st with underline := true } tw
  scr := scr.putStr r.y cx "×" st
  return scr

end Banner

end Ideil.UI
