import Lakeproj.A

/-! Fixture module with a deliberate error (build-error navigation test). -/

theorem bad : Lakeproj.answer = 41 := by
  exact not_a_lemma
