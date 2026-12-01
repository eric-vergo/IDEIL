# Security

## Reporting a vulnerability

Please report a suspected vulnerability privately, through **GitHub private vulnerability reporting on
this repository** (the repository's *Security* tab, *Report a vulnerability*). Do not open a public issue
for it. Say what you did, what happened and what you expected, with the version line (`ideil --version`
or *Help ▸ About*) and, if you can, a small folder or file that shows it. You will get an answer there;
a fix is published before the details are made public.

## What IDEiL defends against

IDEiL is an editor for Lean. Checking a Lean file runs code the project supplies (its lakefile, its
`#eval`s and initializers, its native libraries), and IDEiL runs that code without a sandbox, so a folder
someone else wrote is treated as hostile until the user trusts it. In restricted mode IDEiL starts nothing the
folder chooses and loads none of its code (no Lake, no engine, no git in the folder, no blueprint build,
no site served from it); it still shows, highlights and searches the text, and what it reads of the folder
on its own (walks, the symbol index, ignore files, image manifests) it reads through bounded readers that
do not follow a link out of it; a file you open yourself is read wherever it points. Pages in web tabs act
on the editor only after a pointer press IDEiL itself saw, and the loopback server serves only files inside
its root, and only to requests that carry its token, name it as their host and come from no other site. A
mark of acceptance on a file is the recorded answer of a second checker about exactly the text shown (the
status bar's check item names the checker and how many declarations it accepted; the tab's hover says that
a second checker accepted this saved version), and is never inferred from the absence of errors.

Not defended: the same user's other processes. A program that can set the environment of a launch or
write the settings folder already has the user's rights; IDEiL adds defence in depth there (the shipped
programs honour no test hook) but treats it as no boundary.

## Where to read more

- [`docs/SECURITY.md`](docs/SECURITY.md): the threat model and, row by row, what IDEiL does, the test
  that keeps it and the theorem where there is one.
- [`docs/HARDENING.md`](docs/HARDENING.md): the bounds on IDEiL's parsers and readers, the random-input
  runs that check them, and what IDEiL does when a process ends badly.
- The manual, *Opening Projects You Did Not Write* (in the app: *Help ▸ Documentation*): what restricted
  mode does and how it is checked.
- `Ideil/Rt/Permit.lean`: the type that holds the rule, and `LeanTests/Reach.lean`: the check of the
  built program that nothing goes around it, with what that check does not establish.
