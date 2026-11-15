# WP8-R8-I1: how the flicker instrument drags and records

The owner sees three things while dragging IDEiL's window edge: text that jumps, text that blurs and
sharpens, panes that jitter. None of the existing checks sees them: the parity row reads the app's own
layout on hidden windows, `tests/gui/a4_live_check.sh` drags in-process and takes sparse captures of
the window's surface. The instrument had to drag the way a hand does and record what the screen shows.
Three choices were between real alternatives.

## The drag: through the HID event stream, for this one verb

- **Posted to the pid** (`CGEventPostToPid`, what every other `mac-drive.sh` verb does): tried first. A
  left press 2 points inside the right edge, drags and a release, all posted to the frontmost IDEiL
  process: no live frame, the window kept its size. AppKit starts a resize only for a press that comes
  through the window server (the docs already noted that pid-posted presses do not reach the GL view).
- **In-process** (`IDEIL_GUI_INJECT` `drag` lines, `c/ideil_gui_inject3.m`): enters AppKit's live
  resize, but it is a test hook (the product does not honour it), and the window server never sees a
  pointer: the drag the owner makes is not the drag measured.
- **The HID event stream** (`CGEventPost` at the HID tap): the window server routes the press as it
  routes a hand's, and the pointer moves on screen. Chosen, for `edgedrag` only, with guards stronger
  than the other verbs': only inside `gui-lock.sh run` (the lock's token), only after 2 s without mouse
  or keyboard use, the pinned pid frontmost before every event, the topmost window of any layer at the
  press the pid's (banners, menus and other apps' windows refuse it; the Dock's click-through backdrop
  and the cursor's own window are skipped), at most 10 s and 1500 points from the press, mouse events
  only, the release posted on every exit path (the helper's `finally`, the script's EXIT trap after a
  kill or an interrupt, the helper stopped after 15 s), the pointer put back. `mac-drive.sh selftest`
  checks the dry run, the refusals and the release after an interrupted drag. `docs/QA-GUI.md` "Safety"
  item 7 records the exception.

## The recording: the display's region, not the window's surface

ScreenCaptureKit offers both. The single-window filter records the window's own surface, which is
exactly what the app drew; the display filter with only the app's windows included records what the
window server composed onto the screen, where a surface drawn for one size can be shown scaled into a
frame of another size. The symptoms live in the composition, so `tests/tools/wincap` records the
display's region around the window by default (every other pixel magenta, so the window's rectangle is
found in each frame); `--mode window` records the surface, for comparison. `screencapture -l` in a loop
(the older checks) is the surface too, and too slow for every refresh.

## The measure: numpy

Following dozens of text patches through hundreds of frames to a tenth of a pixel is cross-correlation
over millions of pixel products per frame; in pure Python a recording takes hours. numpy is installed
with the system's `python3` on this machine and is the one addition to what the repository's Python
tooling uses (Pillow already); `flicker_measure.py` says so when it is missing.

## Not chosen

- A Lean or C recorder: ScreenCaptureKit has no C interface; the tool is test-only and never linked
  into the product, so Swift (the framework's language) is the smallest code.
- Judging inside the runner: the runner records, the measure reports, and the pass bar of the fix batches
  (text never more than 1 px between frames, no reversal, no stretched frame, edges monotonic) is applied
  by whoever reads the summary.
