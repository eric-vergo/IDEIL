# WP6-B5j: splitting the four largest UI modules

Decision for B5j (`docs/PLAN-6.md` "B5j", corrected by `docs/review/ROUND6-REVIEW.md` §4, which
governs the names; `docs/decisions/WP6-B5-view-models.md` §0: the view-model unification stopped after
the pilot, these splits are the remaining structural work). Status: `docs/status/WP6-B5j.md`.

## 0. Rules

- **Pure moves.** A declaration changes file, not text: same name, same namespace, same body, same
  docstring. The parts of a file keep the old file's namespace (`Ideil.UI`, `Ideil.UI.State`,
  `Ideil.UI.EngineBridge`), so no call site, test or manual reference changes. The exceptions are listed
  in §5 and are the only edits to moved code.
- **Seams that exist.** Each file is cut where it already changes subject (its `/-! ##` sections, the
  begin/end markers, the per-subsystem runs of `State.*` functions); a declaration only moves away from
  its neighbours when its subject says so (§1–§4 list those).
- **The old module stays, as the top.** `Ideil.UI.State` becomes a re-export (its parts only);
  `EngineBridge`, `View` and `App` keep the declarations that assemble their parts (the hooks, the frame
  composition, the terminal front end) and import every part. So every existing `import` keeps working;
  a module that needs one part may import just that part from now on (the style pass and later work can
  narrow imports; nothing here does). Rejected: updating the 66 importers now — a ripple through tests,
  the GUI shell and the manual for no reader gain while the umbrella names exist.
- **Imports are minimal and form a DAG.** Each part imports exactly the modules whose constants its
  declarations use (computed from the built environment, then reduced to the ones another import does not
  already bring), so the parts form a tree below the old module, not a chain. Dependency direction
  inside each family is given below; there is no cycle (the build would refuse one) and no import of the
  old module from a part.
- **Long functions move whole** unless the cut is a pure extraction. `EngineBridge.poll` (300 lines)
  threads one `loc`/`out` pair and a dozen locals (`switching`, `busy`, `err`, `opBusy`) through all
  its numbered steps; cutting it into `pollSwitch`/`pollRestart`/… would mean passing or returning that
  state, a rewrite rather than an extraction, so it moves whole into `EngineBridge/Poll.lean`.
  `App.runCmd`'s 49 `.io` arms are a pure extraction (they share nothing with the other arms but
  `sh`, and none returns early): they become `runJob`, verbatim (§4).
- **Layers.** `Ideil.UI.State.*` and `Ideil.UI.View.*` are UI core (the existing `Ideil.UI.*` row);
  `Ideil.UI.EngineBridge.*` and `Ideil.UI.App.*` get one `module … Shell` row each in
  `scripts/layers.txt`. No `allow` rows.

## 1. `Ideil/UI/State.lean` (1,969 lines) → 13 parts + re-export

The review's names (§4), with three merges (its `Jobs` is `Cmd`, the module that defines `Cmd`; the
modes and small records join the record that holds them; title and the gutter accessors join their
subjects). PLAN-6's `Panels` and `Selection` are not used: State holds neither (panels are
`Ideil/UI/Panel.lean`, selection is `Buffer`'s).

| Part | Holds |
|---|---|
| `State/Cmd` | `AppJob`, `BlueprintOp`, `Cmd` |
| `State/Nav` | `NavKind`, `UIGoalTermHover`, `UICodeAction`, `CodeActionTrack`, `NavRequest`, `NavAnswer` |
| `State/Blueprint` | `BlueprintUpdate`, `BlueprintPending`, `BlueprintState` |
| `State/Doc` | `EngineUpdate`, `EditorDoc`, `EditorDoc.isUntitled`, `EditorGroup` |
| `State/Record` | `Mode`, `Drag`, `SidebarState`, `Popup`, `Overlay`, `WebState`, `SiteOpen`, `SiteState`, `TreeOp`, `SorryState`, `State` |
| `State/Access` | the active document's accessors and setters, `ofDoc`, dialogs, the message line, `selection?`, `gutterWidth`, `textLeft`, `docCount`, `showGoals` |
| `State/Math` | the math preview: spans, bitmaps, the display map |
| `State/Groups` | editor groups (`isSplit` … `inactiveLook`), `EditorDoc.tabName`/`withLang`/`isBlank`, `anyDirty`, `title` |
| `State/TabStrip` | `tabLabel`, the `pxTab*` metrics, `tabBarItems` |
| `State/Layout` | `layout`, `syncPanePts`, `savedPanes`, `hitAt`, `tabAt`, editor rows/columns, `ensureVisible`, `resize`, `popupRect` |
| `State/Engine` | the infoview state, `applyInfoUpdate`, `queueNavAnswers`, `applyEngineUpdate`, `diagsOnLine`, `mapPos`, `shiftDiags` |
| `State/Frame` | find and abbreviation decorations, enclosing symbols, `prepareFrame` |
| `State/Problems` | `problemLabel`, `problems`, `outlineEmptyText` |

Direction: `Cmd`, `Nav`, `Blueprint` are leaves (UI modules only); `Doc` → `Nav`, `Blueprint`;
`Record` → `Doc`; `Access` → `Record`, `Cmd`; `Math`, `Groups` → `Access`; `TabStrip` → `Groups`;
`Layout` → `Math`, `TabStrip`; `Engine`, `Frame` → `Layout`; `Problems` → `Groups`. Moved against
the file order (their subject; none of the names is used between the old and the new place, and the
declaration dump of §7 shows no change): the modes and small records (`Mode` … `Overlay`) after `Doc`;
`title` and the four gutter/infoview accessors from after the tab strip to `Groups`/`Access`;
`popupRect` from between the engine functions to `Layout`. Dropped: one stale comment line
(`Diag` and `wrapLine` "moved to Infoview").

## 2. `Ideil/UI/EngineBridge.lean` (1,578) → 8 parts + `hooks`

| Part | Holds |
|---|---|
| `EngineBridge/Config` | `EngineKind`, the guards, `Config`, `kindFor`, `createEngine`, `supervisedFallbackMessage`, `realOr` |
| `EngineBridge/Convert` | `convertDiag`, the goal and span conversions, `semKindOf`, `semLinesOf`, `uiCodeActionOf`, `NavKind.tag`, `uiPos`, `uiRange`, `symbolKindName`, `uiCompletion` |
| `EngineBridge/Types` | `BpRun`, `Shared`, `Local`, `Bridge` |
| `EngineBridge/Ops` | `textOf` … `onSaved` (open, switch, `new`, the document hooks), `onRestart`, `onQuit` |
| `EngineBridge/Kernel` | `startCheck`, `startRoute`, the kernel merge and declaration-status mirrors, `startDeclStatus` |
| `EngineBridge/Build` | `onBuild`, the blueprint operations, `buildData`, `pollBuild`, `pollBlueprint` |
| `EngineBridge/Requests` | `startGoals`, `startSemTokens`, `isUnder`, `readOnlyTarget`, `uiLocation`, `unavailableAnswer`, `startNav` |
| `EngineBridge/Poll` | `pollNoEngine`, the label helpers, `poll` (whole) |

`EngineBridge.lean` keeps its overview (threading, cursor moves, kernel checks, Lake projects), a
module list, and `hooks`, `pollOff`, `offHooks`. Direction: `Config`, `Convert` are leaves; `Types` →
`Config`; `Ops`, `Kernel`, `Build` → `Types`; `Requests` → `Convert`, `Kernel`; `Poll` → `Build`,
`Ops`, `Requests`. The review's `Guard` is `Config` (the guards are a third of it; the module is what
decides and creates the engine); its `Hooks` part is the old module itself.

## 3. `Ideil/UI/View.lean` (1,318) → 5 parts + the composition

| Part | Holds |
|---|---|
| `View/StatusBar` | `statusText` and its pieces, `drawStatus`, `drawMessage`, `maxMessageRows`, `messageFg`, `Diag.covers`, `severityMarker` |
| `View/Editor` | the editor rows (`drawEditorLine`, math rows, lenses), diff, image (`images`, `splitImages`), Markdown, `drawEditor` |
| `View/Bars` | `drawTabBar`, `drawBreadcrumbs`, `barAnchor`, `quickPickRect`, `drawCommandBar` |
| `View/Panes` | `borderGlyph`, `drawInfoview`, `drawSidebar`, the panel, `drawDragHighlight`, `drawSplit` |
| `View/Overlays` | find bar, key reference box, dialog, popups, hover, completion, context menu, `clipDecos` |

`View.lean` keeps `tabDecos`, `decorations`, `renderCells`, `render` and its overview. The review's
`View/EditorRow` and `View/Compose`: the editor rows cannot leave `drawEditor` (they are `private` and
`drawEditor` is their only caller), so the part is the whole editor area; the composition is the old
module. Direction: `StatusBar`, `Bars`, `Overlays` are leaves; `Editor` → `StatusBar` (for
`Diag.covers`, which the message line shares); `Panes` → `Editor`, `Bars`.

## 4. `Ideil/UI/App.lean` (1,083) → 6 parts + the terminal front end

| Part | Holds |
|---|---|
| `App/Shell` | `Hooks`, `Platform`, `TermConn`, `Shell`, `scaleCols`, `zoomPanes`, `multiClickMs`, `pushEvent` |
| `App/Files` | `recoveryPath`, `diskText`, `probeImage`, `openUrl`, `openMessage`, `docDiskText`, `clearRecovery`, `syncRecovery`, `checkDisk`, `sameOpenFile` |
| `App/Terminal` | the terminal panel's process: `termEnv`, `termCommand`, `spawnTermPty`, `closeTerminal`, `drainTerminal` |
| `App/Jobs` | `runJob`: the `.io` arms of `runCmd` |
| `App/Commands` | `runCmd` (private), `runCmds` |
| `App/Loop` | `stampClicks`, `applyEvents`, `afterTick`, `drainJobs`, `tickOnce`, `runWith` |

`App.lean` keeps `termSize`, `tuiPlatform`, `initialState`, `run` and its overview. The extraction:
`runCmd`'s arms `| .io (.listDir p) => …` … `| .io _ => pure ()` become `runJob pf sh job`'s arms
`| .listDir p => …` … `| _ => pure ()`, text unchanged (checked by a diff of the arm bodies), and
`runCmd` gets `| .io job => sh ← runJob pf sh job`. Effects and their order are the same: the arm ran
inside `runCmd` with `sh` and now runs inside `runJob` with the same `sh`, which `runCmd` takes back
before its `return sh`. `runJob` takes no `hooks` (no job arm uses them). Not done: one function per
`Cmd` family or `Cmd` sub-inductives (the review's preference) — that changes `Cmd`, a type the reducer,
the GUI and the tests match on. Direction: `Shell` is the leaf; `Files`, `Terminal` → `Shell`; `Jobs`
→ `Files`, `Terminal`; `Commands` → `Jobs`; `Loop` → `Commands`.

## 5. The edits to moved code

- `private` dropped where a helper is now used by two parts: `EngineBridge.realOr` (`Build`,
  `Requests`), `startGoals`, `startSemTokens`, `startNav` (`Requests` → `Poll`), `pushEvent` (`Terminal`,
  `Jobs`). Each already has a docstring. Their compiled names lose the `_private.<module>` prefix; nothing
  refers to those names.
- `runJob` (§4), the one new declaration.
- `open Ideil.Core` dropped from parts whose imports never reach the namespace (`State/Blueprint`): an
  `open` of a namespace that does not exist is an error and can resolve nothing.

## 6. Not split

- `Ideil/UI/Reduce.lean` (782), `Ideil/UI/ThemeEditor.lean` (773): under 800 lines, each one subsystem
  in sections (the review agrees for `ThemeEditor`; `Reduce`'s mouse part belongs with `RunMouse` if it
  ever moves, which is a logic change, not a split).
- Generated: `Ideil/Lang/AbbrevTable.lean`, `Ideil/UI/ThemeVsCode.lean` (their generators own them).
- Outside `Ideil/UI` nothing hand-written is over 800 lines (`Term/Vt.lean` 794).
- `EngineBridge.poll`, moved whole (§0).

## 7. Verification

Besides the merge condition (`docs/status/WP6-B5j.md`): a declaration dump of `Ideil` and
`IdeilGui.Main` before and after (every constant's kind, type hash and value hash, names normalised for
private prefixes, macro scopes and universe names, matcher auxiliaries compared by content, plus the
first three components of the defining module, so a declaration must stay in its family). After
`State`, `EngineBridge` and `View`: identical. After `App`: identical except `runCmd`'s value and the new
`runJob`.
