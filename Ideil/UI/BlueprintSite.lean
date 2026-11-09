import Ideil.Project.Html

/-!
# The blueprint site as the UI sees it (round 4 B2)

The data half of the reader (`Ideil/UI/Blueprint.lean` holds the layout): statuses, nodes,
chapters, the site. It imports only `Ideil.Project.Html` (plain strings, no `Lean.*`), so
`Ideil.UI.AppMsg` can carry a `UIBlueprintSite` (`AppMsg.blueprintRead`) without the
`Infoview → Term.Input → AppMsg` cycle the layout module would close.
-/

namespace Ideil.UI

open Ideil.Project.Html

/-- Status of a node or of one of its Lean declarations. -/
inductive BpStatus where
  | proved
  /-- The declaration (or one of them) contains `sorry`. -/
  | sorry
  /-- Not in the environment (not yet written). -/
  | missing
  /-- Proved from an axiom beyond the standard ones. -/
  | axiom
  | unknown
deriving Repr, BEq, Inhabited

namespace BpStatus

def glyph : BpStatus → String
  | .proved => "✓" | .sorry => "?" | .missing => "○" | .axiom => "✓ᵃ" | .unknown => "·"

def word : BpStatus → String
  | .proved => "proved" | .sorry => "sorry" | .missing => "missing" | .axiom => "axiom" | .unknown => "unknown"

/-- The worse of two statuses (`sorry` and `missing` beat `proved`; `unknown` only when both are). -/
def join : BpStatus → BpStatus → BpStatus
  | .sorry, _ | _, .sorry => .sorry
  | .missing, _ | _, .missing => .missing
  | .axiom, _ | _, .axiom => .axiom
  | .unknown, b => b
  | a, .unknown => a
  | .proved, .proved => .proved

end BpStatus

/-- A Lean declaration of a node: its name, status and, when the manifest knows it, where it is
(`line?` is 0-based). -/
structure BpDecl where
  name : String
  status : BpStatus := .unknown
  path? : Option String := none
  line? : Option Nat := none
deriving Repr, BEq, Inhabited

/-- A blueprint node (a manifest statement entry). -/
structure BpNode where
  label : String
  /-- `theorem`, `lemma`, `definition`, `proposition`, `corollary` (as the manifest spells it). -/
  kind : String := "theorem"
  /-- `Theorem 2.3`. -/
  title : String := ""
  /-- The `#fragment` of its href and the directory before it (`Chapter/Sub` → the chapter is
  the first segment). -/
  anchor : String := ""
  chapter : String := ""
  status : BpStatus := .unknown
  decls : Array BpDecl := #[]
  /-- `(label, title)` of the nodes this one uses / that use it. -/
  uses : Array (String × String) := #[]
  usedBy : Array (String × String) := #[]
  statementHtml : Array HBlock := #[]
  proofHtml : Array HBlock := #[]
  /-- The graph's `blocked | ready | formalized | mathlib`. -/
  statementStatus : String := ""
  /-- The graph's `none | ready | incomplete | formalized | formalizedWithAncestors`. -/
  proofStatus : String := ""
  foldProof : Bool := false
deriving Repr, BEq, Inhabited

/-- A chapter: its directory under the site root, its title, the blocks of its pages. -/
structure BpChapter where
  dir : String
  title : String
  blocks : Array HBlock := #[]
deriving Repr, BEq, Inhabited

/-- The site as the reader shows it. -/
structure UIBlueprintSite where
  title : String := ""
  chapters : Array BpChapter := #[]
  nodes : Array BpNode := #[]
  /-- The build time the index page states (`Compiled …`), else the manifest's mtime. -/
  builtAt : String := ""
deriving Repr, BEq, Inhabited

/-- `AppMsg.blueprintRead` carries an `Except` (the message type derives `BEq`). -/
instance : BEq (Except String UIBlueprintSite) where
  beq
    | .ok a, .ok b => a == b
    | .error a, .error b => a == b
    | _, _ => false

namespace UIBlueprintSite

/-- The index of the node labelled `label`. -/
def nodeIdx? (site : UIBlueprintSite) (label : String) : Option Nat := site.nodes.findIdx? (·.label == label)

def node? (site : UIBlueprintSite) (label : String) : Option BpNode := site.nodes.find? (·.label == label)

/-- The nodes of chapter directory `dir`. -/
def nodesOf (site : UIBlueprintSite) (dir : String) : Array BpNode := site.nodes.filter (·.chapter == dir)

/-- The chapter index of a node. -/
def chapterOf? (site : UIBlueprintSite) (n : BpNode) : Option Nat := site.chapters.findIdx? (·.dir == n.chapter)

/-- `(proved, sorry, missing)` counts (axiom counts as proved). -/
def counts (ns : Array BpNode) : Nat × Nat × Nat :=
  ns.foldl (init := (0, 0, 0)) fun (p, s, m) n => match n.status with
    | .proved | .axiom => (p + 1, s, m)
    | .sorry => (p, s + 1, m)
    | .missing => (p, s, m + 1)
    | .unknown => (p, s, m)

end UIBlueprintSite

end Ideil.UI
