# WP6-X2: the theme gate against a vendored snapshot, not the installed VS Code

Package X2 of round 6. Status: `docs/status/WP6-X2.md`.

## Problem

`scripts/gen-theme-vscode.py --check` (qa stage `theme-sync`) regenerated `Ideil/UI/ThemeVsCode.lean`
from the VS Code installed on the Mac and diffed. VS Code updates itself; 1.145.2 became 1.146.0 on
2026-11-10, and the gate failed on every branch. The generator had the minified identifiers of
1.145.2 written into it (`et.white`, `Mi`, `th`, `Sb`, `u0`, `C_e`, `eP`, `new et(new ki(…))`), and
1.146.0 renamed every one of them (`nt`, `Li`, `lh`, `Hb`, `V0`, `_Ee`, `EP`, `_i`), so it stopped with
`ValueError: unknown variable nt.white`. Two faults in one gate:

1. **The product followed the machine.** A regenerate after an update would have taken whatever
   the new VS Code says, and the gate itself turned red without any change in the repository.
2. **The extractor broke on renames** with a traceback that did not say what had changed.

## Decision

Split the generator into a deterministic half and an extraction half, with a vendored snapshot in
between (the same pattern as `vendor/vscode-lean4-abbreviations.json` + `gen-abbrev.py --check`).

- **Snapshot** `vendor/vscode-theme/vscode-<version>.json`: for each of the five presets (file, theme
  name, kind) and each key the slot mapping uses (203 per preset: the fg, bg and base keys, `tm:` token
  scopes with their font style, `lean4:` and `alpha:` keys), the value as VS Code writes it and its
  source (theme file, `reg`, the winning TextMate rule, the null fallback). Plus the VS Code version,
  the extraction date, the origin (product.json commit) and the Lean 4 extension's version. One key
  per line, sorted, so two versions diff line by line. The slot mapping (`SLOTS`) and the blending
  stay in the script: the snapshot is VS Code's data, the mapping is IDEiL's.
- **Product** = the snapshot named by `PRODUCT` in the script. `--check` (the gate) builds the Lean
  file from it and diffs; it reads nothing outside the repository, so it is the same on every machine
  and after every update. Taking a new VS Code is a commit that changes `PRODUCT` (and the goldens
  when colours change), never a side effect.
- **Extractor** (`--refresh` writes `vscode-<installed version>.json`, `--diff-installed` only
  reports, `--diff A B` compares two snapshots): not part of the gate. It reports, slot by slot and
  preset by preset, the changes that alter the blended colour or the flags ("visible") and those that
  change only the raw value or the source.
- **Names resolved structurally** (class `Minified`): registerColor = the function called with at
  least three anchor keys (`foreground`, `focusBorder`, `editor.background`, …) as first argument;
  the Color class = the identifier most used as `X.fromHex("#…")`; its constants (`white`, `black`,
  `transparent`, …) and the RGBA class from the `static{this.white=new s(new R(255,255,255,1))}`
  blocks; the transform helpers from their bodies (`function X(a,b){return{op:N,value:a,factor:b}}`,
  arguments mapped by parameter name); the meaning of each `op` number from the evaluator's switch
  (`case N:return …?.darken(….factor)`, `case N:{let e=…(s.color,…)…mix(`, `…makeOpaque`, `…?.rgba`)
  or, for ops the switch does not name, the node's fields (`values` = oneOf, `if/then/else` =
  ifDefinedThenElse, `value/background` = opaque). Inline transform objects (`{op:7,color:…,with:…,
  ratio:.33}`, new in 1.146) are evaluated the same way. The property names are not minified, which
  is what makes this stable.
- **Errors are diagnoses.** Anything unknown stops with an `ExtractError` that names the theme, the
  key, its default expression and the construct (`unknown function Zq`, `colour transform not known
  … fields ['vals']`, `registerColor not found …`), printed as one line, no traceback.

## The 1.145.2 snapshot

There is no 1.145.2 install left on the Mac (VS Code replaced it; its update cache is VS Code's data
folder and was not touched). `--from-lean` rebuilds a snapshot from a generated `ThemeVsCode.lean`:
every row carries the key, value and source of its fg and bg, the font style is the row's flags minus
the slot's, and every base key of the mapping is also some row's fg or bg (checked: 0 bases were
missing). `vscode-1.145.2.json` is that rebuild of the file at `fc609b9`, and regenerating from it
reproduces all 940 rows (5 presets × 188 slots) byte for byte (only the header comment differs). It is kept as the record
of what the round-5 goldens were made against.

## Result for 1.146.0

`--diff vendor/vscode-theme/vscode-1.145.2.json vendor/vscode-theme/vscode-1.146.0.json`:
**0 visible changes, 0 raw-value or source changes**, over 5 presets × 188 slots; the 203 keys
per preset are identical (value, source, font style). 1.146 added theme keys IDEiL does not map
(`agentsPanel.*`, `modernActivityBar.*`, `surface.border`, … in `dark_vs.json`) and new transforms
(`mix`, `opacity`); none reaches a slot. The product therefore moved to the genuine 1.146.0 extraction
(`PRODUCT = vscode-1.146.0.json`): `ThemeVsCode.lean` changes in its header and `vsCodeVersion` only,
no colour, no golden.

## Self-test

`--self-test` (in the gate, `theme-sync` runs `--check --self-test`) extracts
`tests/fixtures/theme-vscode` — a miniature install: two theme files with an `include`, a git and a
Lean 4 `package.json`, and a 10-line bundle with the 1.145 shapes (literals, references,
transparent / darken / lighten / oneOf / ifDefinedThenElse / opaque helpers, the 1.146 inline mix
and opacity, `Color.fromHex(…).transparent(…)`, a constant `new Color(new RGBA(…))`, the ANSI map) —
and checks 23 values worked out by hand. It then renames every minified identifier (1.145 → 1.146
names) and permutes the op numbers of the evaluator: the same values. Six edits the extractor does not
know (an unknown helper, an unknown transform shape, an unknown variable, no registerColor, no Color
constants, no evaluator switch) must each end in an `ExtractError`, not a crash or a wrong value. And
the product snapshot must round-trip through the snapshot writer and diff empty with itself.

## Rejected

- *Re-pin the identifiers to 1.146.* Breaks again at the next release, and the gate stays tied to the
  machine.
- *Skip the gate when the installed version differs.* The product would still change silently on the
  next regenerate, and a skipped gate hides the real check (the Lean file matches its source).
- *Vendor the raw theme JSON files and the bundle's registry.* The bundle is 22 MB and the registry
  needs the evaluator anyway; the derived values with their sources are what IDEiL uses and what a
  version diff needs to show.
