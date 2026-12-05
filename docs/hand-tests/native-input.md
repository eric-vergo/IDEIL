# Checks by hand of the input method in the editor

What a person checks by hand on the product build of the GUI, `ideil-gui-product`: the text an input
method composes (macOS calls it marked text), shown in the editor at the caret, and the input method's
candidate window placed there (`docs/design/native-view.md`, "Marked text"). The scripted checks
(`tests/gui/inline_ime_check.sh`, `tests/gui/native_view.sh`, the stub unit
`LeanTests/InlineCompose.lean` and the goldens `ime_composition` and `ime_composition_over`) make the
calls an input method makes; only a real input source shows its own candidate window and conversion,
so these checks need one.

## Set-up

1. In a terminal, in the IDEiL checkout on this branch (`cd` into it), build the product:
   `lake build ideil-gui-product`.
2. Make a scratch copy to work on, so that nothing in the checkout changes:
   `rm -rf /tmp/ideil-hand-ime && cp -R tests/fixtures/review /tmp/ideil-hand-ime`.
3. Add an input source: System Settings > Keyboard > Input Sources > Edit… > the + button, then
   Japanese > Hiragana (or Chinese, Simplified > Pinyin – Simplified). Keep your usual source (ABC or
   U.S.) too. Switch between them with Control-Space or the input menu in the menu bar. Remove the
   added source afterwards the same way (the − button) if you do not want to keep it.
4. Start the build on the copy, from the checkout:
   `.lake/build/bin/ideil-gui-product /tmp/ideil-hand-ime /tmp/ideil-hand-ime/Review/Basic.lean`.
   Quit with Command-Q (answer Don't Save if it asks).

The product build reads and writes your usual IDEiL settings, as the installed app does. For each
check: what to do, what to look for, and what "pass" means. Answer by number. VS Code is the
reference: when unsure, try the same keys in VS Code and compare.

## The checks

1. **Inline text.** Switch to Hiragana (or Pinyin). Click in the editor in the middle of a line and
   type `nihon` (Pinyin: `zhongwen`). Look at the editor. Pass: the composed text (にほん, or the
   pinyin letters) shows at the caret inside the line, the rest of the line moves right to make room,
   a thin line is under the composed text, and the caret is at its end. Nothing is in the file yet:
   the title has no unsaved-changes dot from this text alone.
2. **The candidate window.** With the text of check 1 still composed, press Space (Japanese: convert;
   Pinyin: the candidates show while you type). Look at where the candidate list opens. Pass: it opens
   just under the composed text (or the part being converted), not at the top-left corner of the
   window or of the screen. Move the window to another place on the screen and repeat: it follows.
3. **The converted part.** In Japanese, type `kyouhaiitenki` and press Space; the input method splits
   it into parts. Press Right Arrow and Left Arrow to move between the parts. Pass: the part being
   converted has a thicker line under it than the other parts, the thick line moves with the arrows,
   and the arrows do not move the editor's caret in the file.
4. **Commit with Return.** Convert something (check 1 or 3) and press Return. Pass: the converted text
   is in the line once, at the place of the caret, with no line break after it, and the underline is
   gone. Press Return again: now a new line starts (no text is composed, so Return is the editor's).
5. **Cancel with Escape.** Type `nihon` again and press Escape (in Japanese, press it until the
   composed text is gone). Pass: the composed text disappears, the line is as it was before you typed,
   and nothing else reacts to that Escape (an open find widget, for example, stays open: try it with
   Command-F first, then click back in the editor).
6. **Keys while composing.** Type `nihon`, then press Backspace twice, then Tab. Pass: Backspace
   deletes composed letters (not characters of the file), and Tab or the arrows act on the composition
   (as the input method does it), never on the file or on the editor's commands.
7. **A click while composing.** With text composed (`nihon`, not converted), click in another
   line of the file. Pass: the composed text is committed where it was composed (as VS Code does: the
   text stays in the line, without the underline), and then the caret is at the place you clicked. No
   stray underline stays behind.
8. **Option-E, then E.** Switch back to ABC or U.S. In the editor, press Option-E, then E. Pass: `é`
   appears once. While only Option-E is pressed, an accent `´` may show underlined at the caret; it is
   replaced by `é`.
9. **A dead key with a vowel.** Press Option-U, then O (gives `ö`), and Option-` , then A (gives `à`).
   Pass: each gives the accented letter once, and no other command runs. Option-` alone still shows and
   hides the terminal panel, as before.
10. **Pressing and holding.** In ABC or U.S., press and hold the E key. Pass: the accent menu of
   macOS opens next to the caret (not at the corner of the window). Then choose `é` (its number, 2).
   Pass: the line shows one `é` in place of the `e`, as in VS Code; `eé` (the `e` kept) is a fail.
   Then press Command-Z once. Pass: the line shows the `e` again (one undo step takes back the
   choice); a second Command-Z removes the `e`. A fail: the first Command-Z leaves neither letter.
   Hold E again until the menu opens, then press Escape. Pass: the menu closes and the `e` stays.
11. **Command-S while composing.** Switch to Hiragana, type `nihon` (do not press Return), then press
   Command-S. Pass: the composed text is committed (in the line, without the underline) and the file
   is saved with it: the unsaved-changes dot goes away, and the text is in the file when you open it
   again (or look at it with `cat` in a terminal). VS Code does the same. A fail: the composed text is
   lost, or saved without it.
12. **Command-Tab away while composing.** Type `nihon` (do not press Return), press Command-Tab to go
   to another app, then Command-Tab back. Pass: the composed text was committed once when you left
   (it is in the line once, without the underline), and the next keys you type work. A fail: the
   text is gone, or it is in the line twice.
13. **A dead key, then Return.** Switch to ABC or U.S. Press Option-E (the accent `´` shows
   underlined), then Return. Pass: the accent `´` is committed into the line, and then the line breaks
   (the caret is at the start of a new line), as in VS Code. A fail: the line breaks first and the
   accent is at the start of the new line.
14. **Other inputs.** With Hiragana on, open the quick pick (Command-P) and type `nihon`; then the
   find widget (Command-F) the same way; then switch to ABC, open the terminal panel (Option-`),
   switch back to Hiragana and type `nihon` in it. Pass: in each, the candidate
   window opens at that input's caret (in the terminal: at the terminal's cursor). The composed text
   is not drawn inline there (only in the editor): it appears in the input when you commit it with
   Return. A fail: the candidate window opens at the editor's caret or at a corner. Press and hold E
   in the quick pick, the find widget or the terminal: Lean's text there is empty, so the accent
   menu's range erases nothing and the letter goes in beside the `e` (`eé`) when the menu opens at
   all; that is the known cost, not a fail.
15. **A reconversion, then Escape.** This needs an input source that converts committed text again
   (Japanese does: with Hiragana on, type `nihon`, press Space and Return to commit 日本). Press
   Command-S first, so that the title shows no unsaved-changes dot. With the caret still right
   after 日本, press Control-Shift-R, the Japanese input source's Reconvert key (再変換; on a Japanese
   keyboard the 変換 key does the same); if nothing happens, select 日本 with Shift-Left Arrow twice
   and press it again. If the input source starts a reconversion, the 日本 shows underlined as
   composed text and the candidate window opens. Press Escape until the underline is gone. Pass:
   the line shows 日本 as before, nothing was deleted, and the title has no unsaved-changes dot. A
   fail: 日本 (or a part of it) is gone, or the dot shows. If no reconversion starts (the input
   source or IDEiL does not offer it on the selection), write "no reconversion" for this check.
16. **Pressing and holding after Command-K.** Switch to ABC or U.S. On an empty line, type `ab`, press
   Command-K (VS Code's first key of a two-key command; the status bar shows that it waits for the
   second key), then press and hold the E key. The E ends the two-key command with no command bound
   to it, so the editor drops the `e`, as VS Code does. If the accent menu opens, choose `é`. Pass:
   the `b` stays: the line shows `abé` (accent menu opened and `é` chosen) or `ab` (no accent menu:
   macOS can decline to open it when the letter before the caret is not the E). A fail: the
   line shows `aé`, or the `a` or the `b` is gone; if the accent menu showed the `b` marked (boxed)
   before you chose, say so.
17. **Pressing and holding, then a click.** Switch to ABC or U.S. Type two lines, `abc` and `abcd`.
   Put the caret at the end of the first line, then press and hold the E key until the accent menu
   opens. The first line is now `abce`: as many letters before the caret as the second line has.
   Keep the menu open and click at the end of the second line. If the menu is still open, choose
   `é`. Pass: the second line has `é` at the new caret and nothing is erased on either line (`abce`
   and `abcdé`), or the menu is gone after the click. A fail: a letter of either line is gone
   (`abcé` on the second line: the `d` is gone), or the `é` went in at the old caret.
   Then the same with the caret out of view: make a file of more than a screen of lines whose first
   line is `abc` (or use a long file of the copy and type `abc` on its first line), save it, put the
   caret at the end of `abc`, hold E until the menu opens, scroll down with the trackpad or the wheel
   until the first line is out of view, and choose File > Revert File. If the menu is still open,
   choose `é`. Pass: the first line is `abcé` or `abc` (nothing erased). A fail: `abé` (the `c` is
   gone).
18. **The accent menu's keys.** Switch to ABC or U.S. On a new line, type two spaces and `ab`, then
   press and hold the E key until the accent menu opens. Press Return. Pass: the line is `  abé` (the
   letter the menu had selected, often the first, in place of the `e`), the caret stays on that line
   after the `é`, and no new line was made. If no letter is highlighted when you press Return, compare
   with TextEdit: a new line there is a new line here. Hold E again, press the Right arrow twice in the menu,
   then Return. Pass: the letter you moved to replaces the `e`, the caret stays at the end of the
   line, and nothing else changes. Hold E once more and press a digit (3). Pass: the third letter
   replaces the `e`. A fail in any of the three: a new line, a caret that moved (left or right, or
   to another line), a space of the indent or another letter gone, or the chosen letter beside the
   `e` (`eé`). If an IDEiL completion list was open when you pressed Return, say whether it took the
   Return.
19. **Symbols from the Character Viewer, then replacements.** Three parts; each names the defect it
   catches.
   Part 1, symbols inserted without a key: switch to ABC or U.S. On a new line, type `x`, then open
   Edit > Emoji & Symbols (Control-Command-Space), search for `green circle` and click 🟢; then
   search for `heavy equals` and click 🟰. Pass: the line is `x🟢🟰`. A fail: a symbol does not
   appear. This catches a filter that takes such symbols (U+1F7E2, U+1F7F0) for AppKit's function
   keys (U+F700-U+F7FF).
   Part 2, a symbol typed over a selection: type `A`, select it (Shift-Left Arrow) and click 🟢 in the
   viewer again. Pass: the line is `x🟢🟰🟢`: the `A` is gone and 🟢 is in its place. A fail: the `A`
   stays, or the 🟢 does not appear. The viewer sends no replacement range here: the editor replaces
   its own selection with typed text. So this catches a defect in typing over a selection with a
   symbol, not in the replacement path of the input method.
   Part 3, a replacement by the input method: on a new line, type `xa`, then press and hold the A key
   until the accent menu opens, and choose `à`. Pass: the line is `xà`. A fail: `xaà` (the text
   came without its erase), `x` or less (the erase came without its text, or erased too much). Then,
   if you use Japanese, commit 日本 as in check 15, reconvert it the same way, choose another
   candidate in the candidate window (for example 二本) and press Return. Pass: the chosen word is in
   place of 日本, once, and the text before it stays. A fail: 日本 stays beside the new word (the
   erase was lost), or the new word is missing with 日本 gone (the erase came alone). If no
   reconversion starts, write "no reconversion" for that half. If an input source you use offers a
   symbol as a candidate (some Japanese and Chinese sources offer emoji), convert a word to it.
   Pass: the symbol goes in and the text before the word stays.
20. **Dictation: a spoken new line.** Turn on dictation (System Settings > Keyboard > Dictation) if it
   is off. In the editor, put the caret at the end of an indented line, such as `  constructor` in
   `Review/Basic.lean` or any line that starts with spaces. Start dictation (press the dictation key, or
   Fn twice) and say "hello new line world", then stop dictation. Pass: the line ends with `hello`, the
   next line holds `world`, and that line starts with the same indentation that Return gives on the
   line (press Return at the end of the same line to compare, then undo). No beep. A fail: `helloworld`
   on one line (the break was lost), a beep, `world` at column 1 where Return indents, or the two
   words in the wrong order. Then, on an empty line, dictate "tab key" (macOS dictation's tab command). Pass: the
   line gets the indentation that the Tab key gives. If dictation types the words instead, write "tab
   typed as words". If dictation does not start or types nothing, write "no
   dictation" for this check.
   Part 2, with the completion popup open: in a Lean file with a running engine, on a new line inside
   a proof, type `Nat.su` and wait for the completion popup (it lists `sub`, `succ` and more). Then
   dictate "new line". Pass: the popup closes, the line still ends with `Nat.su` (no suggestion is
   inserted), and the caret is at the start of a new line with the editor's indentation. A fail:
   `Nat.sub` or another suggestion goes in (the break acted as the Return key), or the popup stays
   open. If no popup opens, write "no popup" for this part.
   Part 3, a correction after the break: dictate "hello new line world", then, before you stop
   dictation, select `world` with dictation's own correction ("replace world with planet", or the
   correction that your dictation version offers). Pass: the second line holds `planet` in the place
   of `world`, once. A fail: `worldplanet` or `world planet` (the correction was refused). If your
   dictation has no spoken correction, write "no correction" for this part.
21. **A modifier released in another app.** Part 1: in the editor, press Command-Space to open
   Spotlight, then press Escape to close it, so that the release of Command goes to Spotlight. Open
   the Character Viewer (Edit > Emoji & Symbols, or Control-Command-Space) and double-click a symbol,
   such as 🟢 or `→`. Pass: the symbol goes in at the caret, with no beep. A fail: nothing goes in,
   or a beep. Part 2: press Control-Command-Space in the editor (the macOS shortcut for the Character
   Viewer), then double-click a symbol in the viewer. What should happen: the viewer opens, and the
   symbol goes in at the caret, once, with no beep. Report three things: whether the viewer opened;
   whether the symbol arrived (or nothing, or a beep); and anything else that the key press did in
   IDEiL (a completion popup, a message in the status bar, a moved caret). If the viewer does not
   open from the key, write "no viewer from the key" and open it from the Edit menu for this part.
22. **A commit by a Control chord.** Switch to Hiragana. On an empty line, type `nihon` (do not press
   Return), so that にほん shows as composed text. Press Control-K: the Japanese input source converts
   the composed text to katakana (ニホン). Press Control-J: it goes back to hiragana (にほん). Press
   Control-L: it converts to full-width letters (ｎｉｈｏｎ). Press Control-K again, then Control-M,
   which commits as Return does. Pass: after each chord the composed text shows the conversion; after
   Control-M the line holds ニホン once, with no composed text left; no letter is typed twice (such as
   `kニホン` or ニホンニホン), nothing is lost, and no Control chord did an IDEiL command (a popup, a
   moved caret, a new line). If your version converts a chord to something else, write the chord and
   what the line then held.
