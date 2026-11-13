# WP7-FU1: wheel and web-tab follow-ups from the owner's choices

The owner answered FE5's and TR3's open questions (decisions 36/47 and 48). This package carries
them out. Status and evidence: `docs/status/WP7-FU1.md`.

## 1. The wheel over the editor group without the focus

VS Code scrolls the group under the pointer and leaves the focus where it is. Before, IDEiL focused
that group first and then scrolled it (`RunSplit.splitMouse`).

**Chosen:** handle the event on the swapped state (`State.swapped`: the other group becomes the
focused one, so the layout gives its rectangles to the editor), then swap back, restoring the
focus, the hover, the completion popup and its pending request. Every kind of tab in the other
group takes the wheel through its own arm unchanged (text, diff, Markdown preview, image zoom,
Welcome, its tab strip), and the remainder is keyed by that group's surface (`.editor g`).

**Not chosen:** a second editor wheel arm that addresses the other group's scroll directly. It
would duplicate every per-kind wheel arm for the unfocused group, and the swap is already how the
inactive group is drawn (`State.inactiveLook`).

A press in the other group still focuses it (VS Code does the same).

## 2. Option-wheel in the terminal

VS Code's terminal multiplies by `terminal.integrated.fastScrollSensitivity` (5) with Option.
**Chosen:** the terminal takes the wheel like every other surface (`fast` on), so the scrollback
moves five times as far and, in the alternate screen, five times the Up / Down keys are sent.
That xterm.js applies the modifier to the alternate screen's keys as well is our reading of its
wheel handling (the lines a wheel event scrolls are counted once, with the modifier, and become
keys there); it was not checked against a running VS Code.

## 3. Trackpad factor 1.25

**Chosen:** `Wheel.trackpadPct := 125`. The figure is inferred, not measured: Chromium reports a
trackpad's pixels, VS Code's scrollable element divides them by 40 and scrolls 50 pixels a unit.

**Units.** At 1/300 point a trackpad's tenth of a point at 1.25 is 37.5 units, not a whole number,
so either each event rounds (a drift of up to half a unit an event) or the unit shrinks. Chosen:
`Wheel.unitsPerPt := 600`; a notch (30,000), a terminal row (10,000), a terminal column (7,500)
and a trackpad's tenth of a point (75) are all whole, so nothing drifts and `advance_total` still
holds exactly. Every consumer already wrote its row height through `unitsPerPt`.

## 4. The location decoded for display

`WebLocation.shown` decodes the path and the fragment of a page of IDEiL's own sites
(`WebLocation.forDisplay`).

- **Query kept raw** (chosen): the brief names the path and the fragment; a query's `%26`, `%3D`
  decoded would change how it reads.
- **Escapes of `/`, `?`, `#`, `%` kept** (chosen): decoded, they would make the text name another
  page (`a%2Fb` is one segment, `a/b` two). Browsers' address bars keep these too.
- **Per part, raw on failure**: a malformed escape, bytes that are not UTF-8, or a decoded control
  character (C0, DEL, C1), line or paragraph separator, or direction-changing character (U+061C,
  U+200E, U+200F, U+202A to U+202E, U+2066 to U+2069) shows that part (path or fragment) raw.
  A part decodes as a whole or not at all, so a mixed text never hides where an escape was.
- **Other pages not decoded** (chosen): only IDEiL's own sites show a path; an external address is
  shown as WebKit gives it.

## 5. Status messages

One function, `State.siteShown`, gives every message the toolbar's form; it knows the served
blueprint, every web tab's site and a site named by the caller (the tab being opened). Changed:
"Opening …" (a new web tab, Open in Browser, Blueprint: Open in Browser, the terminal's viewers),
"Cannot load …" (both forms), "Blueprint served at …", "Documentation / Blueprint viewer open: …".
The "done" event clears the "Opening …" message it answers by comparing with the same text.
Links to other sites, Go to Documentation's external pages and Markdown links keep their full
address (they are not IDEiL's sites).

## Defaults taken, pending the owner's review

1. **"Blueprint served at /"**: the served blueprint's message names its first page by its path,
   as the toolbar would, so it reads `Blueprint served at /`. The alternative was the host and
   port without the token (`127.0.0.1:52011`), which is not what the toolbar shows.
2. **The terminal's viewers** follow the same rule: `Opening the documentation viewer: /`,
   `Documentation viewer open: /`, `Blueprint viewer open: /Chapter-One/#…`.
3. **Option-wheel in the alternate screen** sends five times the keys, as VS Code's terminal.
4. **Decoding** keeps the query and the escapes of `/ ? # %` raw, and also refuses line and
   paragraph separators (U+2028, U+2029) besides control and direction-changing characters.
5. **External pages** are not decoded in the toolbar.

## References

- `docs/decisions/WP7-FE5-wheel.md` (questions 2, 3, 4), `docs/decisions/WP7-TR3-web-gate.md`
  ("The location shown").
- Code-OSS `scrollableElement.ts` (`deltaY / 40`, `SCROLL_WHEEL_SENSITIVITY`); xterm.js's fast
  scroll modifier.
