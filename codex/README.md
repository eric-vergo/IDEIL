# Correspondence with an outside reviewer (Codex)

This directory holds everything exchanged between this project and OpenAI's Codex, which the project's
owner runs by hand as an outside reviewer of the code and documents. It is tracked in the private
repository and is left out of the published tree (`.claude/unpublished.txt`, read by
`scripts/release-tree.sh`).

## How a round works

1. The owner picks a brief from `outbound/` and sends it as the first message of a fresh Codex
   session, with the repository at the commit the brief names. For IDEiL the repository is the
   exported tree only: the brief names the tree's git hash, which the reviewer checks
   (`git rev-parse 'HEAD^{tree}'` in the folder), and the commit id of the export is filled in at
   sending time and given in the message. `outbound/CHECKLIST.md` is the sender's checklist: which
   heads to confirm, how the exported IDEiL tree is made, what to verify before sending.
2. The owner pastes Codex's answer into `inbound/`, one file per reply, as given.
3. A written response goes into `responses/`: every finding is marked **confirmed**, **not reproduced**
   or **declined**, with the reason and, for a fix, the commit that holds it.
4. One dated line per exchange goes into `LOG.md`, and the index below is updated.

## File names

- Briefs: `outbound/BRIEF-<repo>.md`; the checklist is `outbound/CHECKLIST.md`.
- Replies: `inbound/YYYY-MM-DD-<repo>-NN.md`, the date the reply was received and `NN` the reply's
  number for that repository on that day (`01`, `02`, ...).
- Responses: `responses/YYYY-MM-DD-<repo>-NN.md`, the same name as the reply it answers.

## Index

| Repository | Brief | Written for commit | Sent | Answered | Responded |
|---|---|---|---|---|---|
| LeAnTeX | `outbound/BRIEF-LeAnTeX.md` | `dd07b4d98b328872b31f770cb4d3bd2a7c7b1452` (`main`) | not yet | not yet | not yet |
| PILean | `outbound/BRIEF-PILean.md` | `e776bb20fbaaaf4a2a430a5dddfa8a88f0b2f44e` (`main`) | not yet | not yet | not yet |
| verso-blueprint (fork) | `outbound/BRIEF-verso-blueprint.md` | `08a5079dfc7967b6a01fa5f54b8809e203557185` (branch `v4.35.0`) | not yet | not yet | not yet |
| IDEiL | `outbound/BRIEF-IDEiL.md` | exported tree only: git tree `0aac22ac6131028bd40769349766f1fe2c12ee45`, from source commit `59011b9bd099e49a084483c6dc84fdd000c1a3dd`; the export's commit id is filled in at sending time (`outbound/CHECKLIST.md`, step 4) | not yet | not yet | not yet |

## Rules

- Nothing under embargo, and no report about a weakness in other people's software, is ever placed here
  or sent to the reviewer.
- The IDEiL repository goes to the reviewer only as the exported release tree
  (`scripts/release-tree.sh`), never the private repository or its history.
- Outbound files carry no personal details: no names, no mail addresses, no paths of a machine.
- This directory is never published; no published file refers to it.
