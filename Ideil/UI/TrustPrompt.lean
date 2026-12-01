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

The surfaces of workspace trust, drawn by IDEiL in both front ends (no native dialog).

**The prompt** (`trustDialog`, `State.openTrustPrompt?`) is a modal `Dialog` titled "Trust this
folder?".

* Its body says that the folder can run code when IDEiL checks it. It names each subject
  (`TrustSubject`: the Lake project, the Git repository, or the Lean file, by path).
* It has **Trust** (`Command.trustGrant`: the shell records exactly those subjects) and **Stay
  restricted**.
* The message line says the same in one line, so the message line of the terminal UI also asks.
* **Stay restricted** is remembered on disk for exactly those subjects (`AppJob.rememberRestricted`,
  `Ideil.Project.Trust.rememberRestricted`). The prompt does not show for them again, in this
  session or the next, but the banner still shows.
* Esc closes the prompt for this session only (`TrustView.asked`).
* When the choice for a subject is remembered, the prompt says so, and offers **Forget Choice**
  (`AppJob.forgetRestricted`). The prompt then opens from `Workspace: Manage Trust…`, the **Trust…**
  of the banner, or a refused action.

**The banner** (`Banner`) is a row under the command bar, across the window. It shows when a subject
of the workspace root or of the active Lean file is in restricted mode (`TrustView.bannerShown`). It
has these items:

* the restricted-mode notice;
* a **Trust…** button that opens the prompt;
* a `×` that closes the banner for those subjects for this session (the command
  `Workspace: Manage Trust…` still opens the prompt).

The cells are drawn here (`Banner.draw`). The GUI draws the same row in pixels (`Ideil.UI.PxTrust`),
with each control over its cells, so one mouse rule (`Banner.hitAt`) serves both.

The reducer side (the checks, the answers, the grant) is `Ideil/UI/RunTrust.lean`.

## References

* `docs/design/workspace-trust.md`;
* the workspace trust dialog of VS Code and its restricted-mode banner
  (`src/vs/workbench/contrib/workspace/browser/workspace.contribution.ts`).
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

/-- The subjects among `ts` for which **Stay restricted** is remembered. -/
def remembered (ts : Array TrustSubject) : Array TrustSubject := ts.filter (·.remembered)

/-- What `ts` are called in one line: the names, joined (`proj`, `proj, notes.lean`). -/
def names (ts : Array TrustSubject) : String := ", ".intercalate (ts.map (·.name)).toList

/-- What the prompt says will run after the folder is trusted, in addition to the check of a file:

* Lake elaborates the lakefile. It runs the `post_update` hooks of the project when it first
  resolves the dependencies, and it can download them from the network.
* The own commands of a file (`#eval`, `run_cmd`) and the `initialize` blocks of the modules that it
  imports run when it is checked. The native libraries and plugins of the project are loaded.
* A commit and a stash of the user from IDEiL run the git hooks of the repository, as `git` in a
  terminal does. -/
def afterTrust : Array String :=
  #["After Trust, IDEiL runs its lakefile and Lean files;",
    "Lake may run its update hooks and fetch dependencies;",
    "your commits and stashes run its git hooks."]

/-- The body of the prompt for subjects `ts`. `why` is optional first lines (what was refused).

* Each line fits the dialog of the GUI (480 points).
* The kind of a subject comes before its path, so a long path loses its end, not its kind.
* For a folder, the body says that its trust covers each folder inside it (a record covers all below
  it, `TrustStore.covers`). -/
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

/-- The prompt for subjects `ts` (`why`: see `body`). It has these buttons:

* **Trust**;
* **Forget Choice**, when the **Stay restricted** of a subject is remembered;
* **Stay restricted**, which remembers the choice for each named subject.

The selection starts on **Stay restricted**, so Enter alone never trusts. Esc closes the prompt for
this session only. -/
def trustDialog (ts : Array TrustSubject) (why : Array String := #[]) : Dialog :=
  let ps := ts.map (·.path)
  let forget := (remembered ts).map (·.path)
  let buttons := #[(trustLabel, DialogAction.run .trustGrant)] ++
    (if forget.isEmpty then #[] else #[(forgetLabel, .forgetRestricted forget)]) ++
    #[(stayLabel, .stayRestricted ps)]
  { title, body := body ts why, sel := buttons.size - 1, buttons }

/-- The title of `Workspace: Manage Trust…`'s dialog for a trusted folder. -/
def manageTitle : String := "Workspace Trust"

/-- The label of the **Stop Trusting** button. -/
def stopLabel : String := "Stop Trusting"

/-- The trust records that cover subjects `ts`, each one time, in order. -/
def records (ts : Array TrustSubject) : Array String :=
  ts.foldl (fun acc t => t.records.foldl (fun a r => if a.contains r then a else a.push r) acc) #[]

/-- The body of `Workspace: Manage Trust…` for trusted subjects `ts`. It gives their state, the
trusted folders that cover them, and what **Stop Trusting** does. The Manage Workspace Trust of VS
Code also lists the trusted folders. A shown record is a folder. `/` stands for each folder. -/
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
Trusting** (which removes `records ts`) and **Close**. **Close** is selected, so Enter alone changes
nothing. -/
def manageDialog (ts : Array TrustSubject) : Dialog :=
  { title := manageTitle, body := manageBody ts, sel := 1,
    buttons := #[(stopLabel, .revokeTrust (records ts)), ("Close", .cancel)] }

/-- The message line when the prompt is open (the terminal UI reads it as the question). -/
def question (ts : Array TrustSubject) : String :=
  s!"Trust {names ts}? Its code runs when IDEiL checks it ({trustLabel} / {stayLabel})"

end TrustPrompt

namespace State

/-- Opens the prompt for subjects `ts`, for any caller (`why`: its first lines). They count as
asked, and the **Trust** of the prompt records exactly them (`TrustView.prompting`). Another surface
that must have a trusted folder (a Library download, an automatic blueprint) asks for its subjects
(`AppJob.checkTrust`). It then calls this with the restricted subjects. The answer comes back as
`AppMsg.trustGranted` with their paths. -/
def openTrustPromptFor (s : State) (ts : Array TrustSubject) (why : Array String := #[]) : State :=
  let fresh := (ts.map fun (t : TrustSubject) => t.path).filter (!s.trust.asked.contains ·)
  let s := { s with trust := { s.trust with asked := s.trust.asked ++ fresh, prompting := ts } }
  { s.openDialog (TrustPrompt.trustDialog ts why) with message := TrustPrompt.question ts }

/-- Opens the trust prompt for the restricted subjects of the root and the active file (`why`: first
lines that say what was refused). The value is `none` when nothing is restricted. -/
def openTrustPrompt? (s : State) (why : Array String := #[]) : Option State :=
  let ts := s.trust.restricted
  if !s.trust.enabled || ts.isEmpty then none else some (s.openTrustPromptFor ts why)

/-- True if workspace trust refuses the blueprint site of this workspace: its Lake project is known
to be in restricted mode (`allowed` over `AppJob.serveSite`). With no answer yet, the chokepoint of
the shell decides. -/
def siteRefused (s : State) : Bool :=
  match s.trust.lakeLevel? with
  | some t => s.trust.enabled && !allowed t (.io (.serveSite s.blueprint.outDir))
  | none => false

/-- The first lines of the prompt a refused site opens. -/
def siteWhy : Array String :=
  #["IDEiL shows this folder's blueprint site", "only once you trust the folder."]

/-- A blueprint open (`o`) that workspace trust refused. It waits for the trust of the folder
(`SiteState.afterTrust?`), and the prompt opens. Thus the refusal is one press away from the site.
When there is nothing to ask (another window answered the prompt), IDEiL says the refusal. -/
def trustSiteRefused (s : State) (o : SiteOpen) : State × Array Cmd :=
  let s := { s with site := { s.site with pending? := none, afterTrust? := some o } }
  match s.openTrustPrompt? siteWhy with
  | some s => (s, #[])
  | none => s.say (Trust.refusal .site)

end State

namespace Banner

/-- The 8-bit value of an explicit color (`none` for the default and the ANSI colors). -/
private def rgb? : Color → Option Core.Color.Rgb
  | .rgb r g b => some ⟨r, g, b⟩
  | _ => none

/-- The contrast that the text of the banner must have on its background: the 4.5:1 of WCAG for
text. -/
def minContrast : Float := 4.5

/-- The contrast that the icon of the banner must have on its background: the 3:1 of WCAG for a
graphical object. -/
def minIconContrast : Float := 3.0

/-- The background and foreground of the banner in theme `th`. These come from the `banner` slot of
the theme (`banner.background`, `banner.foreground`). Each of its colors has the active selection of
the list as its default, as the banner of VS Code has. A theme that leaves that background default
gets the accent.

The foreground is kept when it reaches `minContrast` on the background. Otherwise, it is white or
black, whichever has more contrast. Thus the text stays readable in any theme. -/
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

/-- The color of the shield in theme `th`. This is the `bannerIcon` slot (`banner.iconForeground`)
when it is an explicit color that reaches `minIconContrast` on the background of the banner.
Otherwise, it is the text color of the banner. -/
def iconColor (th : Theme) : Color :=
  let (bg, fg) := colors th
  match (th.get .bannerIcon).fg, rgb? bg with
  | c@(.rgb r g b), some bb =>
    if Core.Color.contrast ⟨r, g, b⟩ bb ≥ minIconContrast then c else fg
  | _, _ => fg

/-- The terminal style of the banner: the colors of the banner slot when the theme sets its
background (readable by `colors`). Otherwise, it is the style of the panel header. -/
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

/-- Draws the banner of state `s` into its row of layout `l`, in the style of the panel header. The
notice is on the left, and ` Trust… ` and `×` are at the right. -/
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
