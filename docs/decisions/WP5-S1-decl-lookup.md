# WP5-S1: how a declaration name maps to a command (and what was left out)

2026-11-09, S1. Code: `eric-vergo/subverso` `feat/declaration-source` (`d94447b`).

## Finding: what `defines` contains

I extracted a probe module with `subverso-extract-mod` (toolchain `v4.29.0-rc7`):

- structure → the structure and its fields (`Point`, `Point.x`, `Point.y`), **not** `Point.mk`
  unless written (`mk' ::`), and not `rec`/`casesOn`;
- class → the class and its methods; inductive → the type and its constructors;
- `mutual` → one item (kind `Lean.Parser.Command.mutual`) defining every member;
- `where` → parent and auxiliary (`withAux`, `withAux.go`; from Lean 4.7);
- named instance → its name; **anonymous instance → nothing**; `deriving` clauses and
  `deriving instance … for` → nothing;
- private def → `_private.0.Q.hidden`. The extractor elaborates without a main module name, so the
  private prefix differs from the one in a real environment (`_private.Mod.0.Q.hidden`);
- before Lean 4.8, many definition sites in namespaces and sections are not marked at all (seen on
  4.3.0: `def`, `theorem`, named instance and `mutual` all have empty `defines`).

## Decision: three-step lookup, generic

`Module.findDecl? mod n (pos? := none)`:

1. `defines` contains `n`, with private names compared by `privateToUserName?`;
2. otherwise, when `pos?` is given, the item whose range contains it. Lean's recorded declaration
   ranges put anonymous instances in their `instance` command, derived instances in the `deriving`
   clause (inside the structure command) or in the `deriving instance` command, and constructors and
   recursors in the structure;
3. otherwise, the nearest proper prefix of `n` that some item defines. This covers `Point.mk`,
   `Point.rec` and `f.eq_1`, mapped to the command that produced them.

The position step comes before the prefix step because it is ground truth whenever the caller has an
environment: on old toolchains a theorem `Point.add_x` without a `defines` entry would otherwise be
attributed to `structure Point`. `owner?` records which entry matched (`none` when matched by position),
so a consumer can tell an exact match from an attribution.

Auto-generated names therefore map to the command that generated them: structure projections,
constructors, recursors and derived instances to the structure command; equation lemmas and `match_`
auxiliaries to their definition; a whole `mutual` block for each of its members.

## Left out on purpose

- **No change to `defines` or the JSON format.** One alternative was to have the extractor add every
  constant a command creates, by diffing environments or reading `declRangeExt`. That would change the
  meaning of `defines` (Verso uses it for definition-site links), and subverso can't rely on it across
  4.0–4.35. The position parameter gives the same coverage to callers that have an environment, and
  verso-blueprint does.
- **No `<mod>.decls.json` index**: measured lookups take 7–64 µs, against 0.1–0.7 s to load the module
  JSON (`docs/status/WP5-S1.md`).
- **No new inductive** for the match kind: `owner? : Option Name` carries the same information.
- **Known limitation**: Lean 4.3.0 records a placeholder range (1:0–1:0) for implicit constructors, so a
  position lookup of `Point.mk` on such data lands on the first command. Without a position, the prefix
  rule finds it correctly. This is not special-cased.
- Branch name `feat/declaration-source` as in PLAN-5 (the brief's example `feat/decl-source-by-name` was
  only an example).
