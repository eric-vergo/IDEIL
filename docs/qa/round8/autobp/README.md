# Auto-blueprint on the two test projects (BP3)

The extraction of `ideil-engine --auto-blueprint` (`Ideil/Project/AutoBlueprint.lean`, through a
worker started for it) on APFS copies of `/tmp/rok5` (Rokicki) and `/tmp/noper5` (Noperthedron),
against the counts of the research experiment (`docs/research/round7/AUTO-BLUEPRINT.md` §2: 81
declarations / 232 edges and 180 / 489). `compare.py` sorts every difference by its cause; it exits 0
when none is unexplained.

    IDEIL_AUTOBP=off .lake/build/bin/ideil-engine --auto-blueprint /tmp/rok5-bp3 --compat --dump rok.json
    python3 -I docs/qa/round8/autobp/compare.py rok.json RokickiConstant
    IDEIL_AUTOBP=off .lake/build/bin/ideil-engine --auto-blueprint /tmp/noper5-bp3 --compat --dump noper.json
    python3 -I docs/qa/round8/autobp/compare.py noper.json Noperthedron.

## The research's counts, reproduced

The extractor computes the research's view beside its own (`--compat`: every constant of a module
that is not an internal detail, and its uses of such constants). Over the modules the research read
it gives exactly the research's numbers:

| Project | Modules the research read | Research view | Product (same modules) |
|---|---|---|---|
| Rokicki | `RokickiConstant.*` (7) | 81 / 232 | 85 / 242 |
| Noperthedron | `Noperthedron.*` (16) | 180 / 489 | 114 / 274 |

## Why the product's numbers differ

Rokicki (`compare.py` output):

```
modules 7
research view: 81 declarations, 232 edges
product:       85 declarations, 242 edges
declarations in the product only: 4
     4  private declaration (the research left private names out)
declarations in the research view only: 0
edges in the product only: 10
    10  an end is a private declaration
edges in the research view only: 0
```

Noperthedron:

```
modules 16
research view: 180 declarations, 489 edges
product:       114 declarations, 274 edges
declarations in the product only: 0
declarations in the research view only: 66
    53  companion Lean generates for an inductive type (folded into the type)
    13  structure field or generated declaration without a source range of its own
edges in the product only: 12
    12  through an auxiliary lemma or companion (the product walks helpers)
edges in the research view only: 227
   227  an end is not a declaration of the product (companion or field: folded)
```

- **Private declarations** are declarations: the research's filter (`Name.isInternalDetail`) took
  the `_private` prefix for an internal name and dropped them (4 on Rokicki, with their 10 edges).
- **Companions of inductive types** (constructors, recursors, `casesOn`, `recOn`, `noConfusion`,
  `ctorIdx`, `injEq`, `sizeOf_spec`, a generated `congr_simp`) and **structure fields** are not
  declarations of their own: an edge to one is an edge to the type (53 + 13 on Noperthedron, and
  the 227 research edges with such an end; several of them become one edge to the type).
- **Edges through helpers**: an edge reached only through an auxiliary lemma, a matcher or a
  companion (12 on Noperthedron) is found; the research dropped such edges.

## The whole projects

The product reads every built module of the project's own code, not only the research's prefix:

| Project | Modules read | Declarations | Edges (statement / proof) | Documents left out | Not built |
|---|---|---|---|---|---|
| Rokicki | 8 (`RokickiConstant.*`, `Comparator.Solution`) | 87 | 252 (75 / 177) | 8 (the blueprint chapters) | `Comparator.Challenge` (not a default target) |
| Noperthedron | 47 (the path package `Noperthedron`: `Noperthedron.*`, `Cayley.*`) | 805 | 3679 (1647 / 2032) | 16 (the blueprint package) | `Noperthedron` (its root module) |

Every declaration of both is `proved` with the standard axioms only. Rokicki: 73 theorems, 14
definitions, 334 recorded uses of its declarations. Noperthedron: 480 theorems, 285 definitions, 20
instances, 17 structures, 2 inductive types, 1 class; 6083 recorded uses; 513 declarations without a
docstring.

## Time

Under the machine-wide timing lock, load average 11–14, the copies' files not in the page cache for
the first run of each (two runs each, `IDEIL_AUTOBP=off` so both read everything):

| Project | Import (first / second) | Extraction | Whole request (first / second) |
|---|---|---|---|
| Rokicki | 27.3 s / 8.0 s | 0.16 s | 27.9 s / 8.6 s |
| Noperthedron | 18.1 s / 8.4 s | 1.4 s | 20.0 s / 10.2 s |

With the cache on, a second request over an unchanged build reads nothing and starts no process
(22 ms on Rokicki). The research measured 4.0 s (Rokicki, warm) and 12.9 s (Noperthedron, cold) for
the import alone on a quieter machine; the end-of-round batch measures again.
