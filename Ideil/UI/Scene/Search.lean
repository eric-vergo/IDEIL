/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.Scene.Build
import Ideil.UI.Search

/-!
# The search scene

The search scene has these parts:

* the find bar, open on the theme sample, with its matches and the current match;
* the Search panel with find-in-files results (filled in as the answer of a finished search);
* the command palette, open over them, with a query typed.
-/

namespace Ideil.UI.Scene.Search

open Ideil.Core Ideil.Term

/-- The find-in-files results: three files, five matches of `greet`. -/
def hits : Array SearchHit :=
  let at_ (name : String) (l c : Nat) (text : String) : SearchHit :=
    { path := Build.root / name, pos := ⟨l, c⟩, len := 5, text }
  #[at_ "Basic.lean" 2 4 "def greet (n : Nat) : String := toString n",
    at_ "Sample.lean" 5 4 "def greet (name : String) : String :=",
    at_ "Sample.lean" 15 6 "#eval greet \"world\"",
    at_ "Sample/Util.lean" 0 10 "-- uses greet",
    at_ "Sample/Util.lean" 3 8 "#check greet"]

/-- The search scene at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" ThemeEditor.sampleText
  let s := Build.start #[sample] (Build.isPx sz)
  let s := Build.atSize s m sz
  -- a finished search's answer, as the search job returns it
  let (s, _) := s.startSearch "greet"
  let id := s.search.running.getD 0
  let s := match s.searchMsg (.searchDone id hits { count := hits.size }) with
    | some (s', _) => s'
    | none => s
  let s := { s with findLast := "greet" }.findOpen false
  let s := Build.settle s
  let s := Build.run s .palette
  -- a query typed into the palette
  let s := match s.overlay with
    | some (.quickPick q) =>
      let q := { q with query := "theme", selectAll := false }.refresh
      { s with overlay := some (.quickPick q) }
    | _ => s
  Build.settle s

end Ideil.UI.Scene.Search
