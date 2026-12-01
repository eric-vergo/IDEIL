/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-! A Verso blueprint's TeX prelude, as a project writes it (this fixture is never built). -/

tex_prelude r#"
\newcommand{\Q}{\mathbb{Q}}
\newcommand{\hull}[1]{\mathsf{Co}(#1)}
"#

tex_prelude "\\providecommand{\\tr}{\\mathrm{tr}}"
