# WP7-TR3: web tabs fail closed — the press record, the limit, the queue, and the location shown

## Problem
SECURITY S-5 and S-6: a page in a web tab could make IDEiL act without a click. A `lean:` / `ideil:` link acted
whenever the native delegate judged the navigation the user's, and that judgement counted an unanswered question
as "yes"; a link to another site opened the system browser with no judgement at all, any number of times; and a
page's own navigations could fill the 64-entry event queue so that the tab's later loads and titles were dropped.
PLAN-7 TR3 asks for IDEiL's own record of a pointer press, with the decision in Lean and no new Objective-C.

Added by the owner: with TR1's path token every IDEiL site URL is `http://127.0.0.1:<port>/<32 hex>/…`, and the
toolbar showed it whole. For IDEiL's own sites the toolbar is to show just the page's path.

## The press record
- **Source** (chosen): the page's host view already reports every left press that lands in the page (`focus <id>
  page|host`, pushed from its `hitTest:` for a `LeftMouseDown`); Lean records its time on the shell clock
  (`State.nowMs`) in the tab (`WebTab.gate`). No Objective-C changes for this. The alternatives — a new event from
  the delegate with WebKit's flag attached, or a mouse monitor — need new Objective-C lines.
- **Window: 2 s** (chosen) from the press. A link acts on the release, so the window has to cover a slow click;
  SECURITY suggested "the last second", which a deliberate click with a pause can exceed. Shorter windows only
  narrow the time in which a page's script could ride on a press; the press is also used up (next point).
- **One press, one action** (chosen): an allowed jump or open uses the press up. Without that, one click on a page
  would let its script open any number of links for two seconds.
- **WebKit's judgement stays as a second check**: the delegate still reports a lean: navigation WebKit does not call
  the user's as `blocked`, and its fallback for an unanswered question changed from yes to no (a constant). Both
  checks must pass.
- **The detached window's `Lean` button** sends `jump` with the page's own address (not `lean:`); it is a native
  button, not the page, so it needs no press (`WebGate.pageLink` tells the two apart).
- **A tab that is gone** (id unknown) has no record: its jumps are refused.

## The limit on external opens
At most **3 per tab in any 10 s** (chosen), counted only for allowed opens; one over the limit uses the press up and
shows a message ("This page opened too many links in a short time; the last one was ignored"). Refusals for want of a
press are silent (a page must not be able to fill the message line either). Jumps have no limit beyond one per
press: they open files of the project in the editor, and a user clicking several links in a row is normal.

## The scripted runs
A GUI script's `web <id> click` / `clicktext` step runs `element.click()` through WebKit's script evaluation, with
no native press. It stands for the user's hand, so the script sends IDEiL a `press` event for the tab just before it
(`IdeilGui.Script`, `WebTest.pressVerb`); `web <id> eval` is a page script and sends none. This is how the existing
flows (and BP2's node view flow, whose `lean:` link is clicked with `web 1 click`) keep working while a page script
is refused. TR9 removes the script hook from the product build with the rest.

A real press does reach the page's view in a hidden background instance (an in-process tap through
`IDEIL_GUI_INJECT`: the `focus` event arrives), but WebKit does not follow a link on a press in a window that is
never key, so the flow `t1b.sh gate` shows the real press path by a page script clicking the link right after the
tap (with the record, it jumps). A real click on a real link end to end needs a foreground window: the owner's hand
check, or a run under the GUI lock.

## The event queue
Dropping a page's own navigations first when the queue is full needs logic in the queue; the queue was Objective-C
(`c/ideil_gui_webview.m`). Chosen: the queue moves to plain C (`c/ideil_gui_webq.c`, under 100 lines, in the ledger):
`ideil_webview_push` is now defined there, taking the `NSString`s as CoreFoundation strings (toll-free bridged, read
with CoreFoundation's C API), and `ideil_gui_webview_poll` with it; the Objective-C file only lost lines (85 → 76).
`nav`, `open` and `blocked` take at most 48 of the 64 places, so `done`, `hist`, `title`, `focus`, `jump`, `fail`,
`closed`, `dock` and `key` always have 16. Evicting queued `nav` lines instead was the alternative; a fixed share is
simpler and enough (Lean drains the queue every frame).

## The location shown
- **Which pages**: a tab opened on an IDEiL site remembers that site's base (`WebTab.site`, set by Blueprint: Open
  and Help ▸ Documentation); the served blueprint's current base counts too. A page whose address starts with one of
  those bases shows the rest of its address after `/`; any other page (a link followed in the tab, a file, an
  external site) shows its whole address. The match is on the whole base including the token, so another server or
  a look-alike path does not match.
- **What is shown**: just the path (chosen, as asked), with the query and fragment as they are (`/Dependency-Graph/#node=…`
  stays percent-encoded). Not chosen without the owner: a site name before it (`Blueprint › /Chapter-One/`), and
  decoding the percent-encoding for display (an open question in the hand-back).
- **Where**: the cell toolbar, the pixel toolbar, the dim line shown while an overlay hides the page, and the tab
  name of a page without a title. Messages ("Opening …", "Blueprint served at …") still show the full address
  (an open question in the hand-back). Open in Browser, reload and history use the real address. IDEiL has no
  Copy Link of its own; WebKit's context menu copies a link's real address.

## References
- `docs/research/round7/SECURITY.md` S-5, S-6; `docs/PLAN-7.md` TR3; `docs/decisions/WP7-TR1-path-token.md`.
- `Ideil/UI/WebPolicy.lean` (`WebGate`, `WebLocation`), `LeanTests/WebGate.lean`, `tests/gui/t1b_web_gate.txt`.
