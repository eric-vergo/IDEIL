/-! Lexer fixture (WP-L1): every construct `Ideil.Lang.Lex` knows.
  /- a nested comment -/ still the module doc -/
import Init

/-- A doc comment
spanning two lines. -/
@[simp,
  inline] def «weird name» (h h' : Nat) : Nat := h + h' + 0x1F + 0b101 + 0o17 + 1_000

def s₁ : String := "esc \" \\ \n \t \x41 \u{3b1} and a literal newline
continued here" ++ "line continuation \
  ends here"

def greet (name : String) : String := s!"hi {name}, {{braces}} and {String.length s!"x"} {1 + {x := 2}.x}"

def raw : String := r#"a "quoted" raw string"# ++ r"plain raw"

def chars : List Char := ['a', '\n', '\x41', '\u{3b1}', '\'']

theorem t (x : Nat) : x = x ∧ 1.5e3 = 1500 := by
  have h : ∀ y, y = y := fun y => rfl  -- a line comment
  exact sorry

#eval Nat.succ 1 -- `#eval` at line start, `#[1]` is not: #[1].size
