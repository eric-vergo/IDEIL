# Checks by hand: the first save of a new file

What a person checks by hand in the app window when the first save of a new file meets a file that
another program made at the same path. The scripted tests (`tests/scenarios/save_new_file_appears_meanwhile.txt`,
`tests/gui/app-flows.sh saveappears`, `LeanTests/SafeSave.lean`) make that file at the exact moment
between the write of the text and the step that gives it the path's name, with a stand-in that only
the test build has. By hand, the file is made while the save's path prompt is open, which reaches
the same question.

## Set-up

1. Open IDEiL on a scratch folder, for example a new empty folder `~/scratch-save` (any folder you
   can delete afterwards).
2. Keep a terminal open in that folder. Answer by number.

## The checks

1. **A plain first save.** File > New File, type `def a := 1`, File > Save, type `a.lean`, Enter.
   Pass: the tab is named `a.lean` and is not modified; in the terminal, `ls -a` shows `a.lean` and
   no file whose name ends in `.save`; `cat a.lean` prints `def a := 1`.
2. **Save As onto a name taken while the prompt is open.** This exercises the look that the save
   makes when you press Enter (`Ideil.Rt.IO.writeChecked` finds a file where the untitled tab
   expects none). File > New File, type `def b := 2`, File > Save and type `b.lean`, but do not
   press Enter. In the terminal, run `echo theirs > b.lean`. Then press Enter. Pass: the dialog
   "“b.lean” already exists. Do you want to replace it?" with Replace and Cancel, Cancel selected.
3. **Cancel keeps both texts.** Press Enter (Cancel). Pass: the tab is still `untitled-…` and modified,
   it still shows `def b := 2`; `cat b.lean` prints `theirs`; `ls -a` shows no file ending in `.save`.
4. **Replace.** File > Save, `b.lean`, Enter, then click Replace. Pass: the tab is named `b.lean`, not
   modified; `cat b.lean` prints `def b := 2`.
5. **A file deleted and made again under an open tab.** This exercises the replace of a known file:
   the save finds another file than the one the tab read, before it writes anything. In the tab
   `a.lean`, type a new line (the tab is modified). In the terminal, run
   `rm a.lean; echo other > a.lean`. Press Cmd-S. Pass: the dialog "File Changed on Disk" with
   Overwrite, Revert and Cancel, Cancel selected; Cancel keeps `other` in the file (`cat a.lean`) and
   your text in the tab.
6. **A tab opened on a path with no file** (needs the terminal editor of a built checkout,
   `dist/ideil`, see `docs/hand-tests/bundled-terminal.md`). This exercises the first save of a tab
   that records no file. Run `dist/ideil ~/scratch-save/m.lean` (no such file yet). Type
   `def m := 3`. In a second terminal, run `echo theirs > ~/scratch-save/m.lean`. Press Ctrl-S. Pass:
   the save asks (Overwrite, Revert, Cancel, Cancel selected); Enter (Cancel) keeps `theirs` in the
   file and your text in the tab. Quit with Ctrl-Q and discard.

The moment between the write of the new text and the step that gives it the path's name is too
short to reach by hand; the scripted tests reach it with a stand-in.

Remove the scratch folder at the end.
