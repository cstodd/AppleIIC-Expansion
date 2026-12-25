# CLAUDE.md: working rules for this repo

## What this is
Research toward an **Apple //c (and maybe //c+) memory + clock card**: 1 MB SRAM, a CPLD and a battery-backed RTC on
the //c's internal memory-expansion connector (J13). It is the //c sibling of the Laser 128EX card in
[cstodd/Laser128EX-Expansion](https://github.com/cstodd/Laser128EX-Expansion).

**Status: preliminary design (since 2026-12-24).** The Laser rev 0.2 card works in a real machine, and the owner asked for
a preliminary design. The CPLD logic and clock software exist and pass in simulation; schematic and board wait for measurements on a real //c
(`docs/preliminary-design.md` §7).

## Starting a fresh session: read in this order
1. This file.
2. [`progress.md`](progress.md): where the project is, what's decided, what's next.
3. The newest entries of [`changelog.md`](changelog.md): what changed recently.
4. [`docs/preliminary-design.md`](docs/preliminary-design.md): the current design. [`architecture.md`](architecture.md) has the background.
5. [`docs/open-questions.md`](docs/open-questions.md): the working to-do list.
6. Only then, the specific `docs/*.md` you need. Don't read every doc up front. [`README.md`](README.md) indexes them.
7. [`building.md`](building.md) when you need the CPLD build or the research tools (disassembly, disk extraction, PDF crops).

## Keeping the hand-off docs current (required)
- **`changelog.md`: update it at least every couple of hours of work together**, and always before ending a session
  or switching to a different task. Add a dated entry (newest first) listing what changed, with commit hashes when you
  have them, and any decisions or corrections. Short bullets; enough for a fresh session to know what happened
  without the conversation.
- **`progress.md`:** update it whenever the status, a decision, the next steps or a blocker changes. Keep it a snapshot
  of *now* plus a short history, not a log (the log is `changelog.md`).
- **`docs/open-questions.md`:** tick items off (with a link to where they're answered) and add new ones as they come up.
- **`README.md`:** keep the contents table in step when docs are added or renamed.
- Commit and push these updates with the work they describe; don't leave them uncommitted.

## Git
- **Development phase: work on a branch, merge by pull request.** (Research went straight to `main`; the owner asked for
  the switch once development started.) Open a pull request only when the owner asks.
- Commit messages: a short imperative subject with a prefix (`CPLD:`, `Research:`, `Docs:`, `Tools:`), then a body saying what
  and why. No AI model names or IDs in commits or repo files.
- If a push from a shallow clone fails, try `git -c push.negotiate=true push -u origin <branch>`.
- **CPLD changes:** `cpld/rev01/fit/build.sh` must pass before committing; commit the new `.jed` and `.fit` with the source.
- **Clock software or port-protocol changes:** `software/rev01/build.py` and `test.py` must pass (ALL PASS; driver ≤ 125 bytes).

## Content rules
- **Copyright:** don't commit Apple/APDA manuals, ROM images, AE source code or other third-party files. Commit
  summaries, short quotes, short code excerpts and small figure crops (`docs/ref/`), with the source named.
- **Facts vs leads:** cite the source for every fact (document, page or figure, or URL). Mark forum posts and
  inferences as leads, not facts. When OCR text looks wrong, check the page image (this caught the J13 pin-23 misprint).
- Write in plain English; explain jargon the first time it appears in a doc.
- The Laser card's own docs live in the Laser repo. Link to them (its default branch is `main`; use
  `blob/HEAD/...` links), don't copy them. Changes to the Laser repo
  are handled in its own sessions, on a branch + PR, not from here unless the owner asks.

## Files the owner supplied (not in the repo)
These were uploaded in chat and aren't committed (copyright). A new session doesn't have them: ask the owner to
upload them again if they're needed.
- *Apple IIc Memory Expansion Card Technical Reference* (APDA A2G0047) PDF. Summarised in `docs/card-reference.md`.
- //c ROM `$03` and ROM `$04` images (32 KB each: main bank at `$0000`, aux bank at `$4000`). Analysed in
  `docs/firmware-analysis.md`.

## Network (cloud environment "Laser128EX-Expansion")
- Reachable and useful: `mirrors.apple2.org.za` (Asimov mirror; `site_files.txt` indexes it),
  `www.applefritter.com` (forums; search: `/search/node?keys=...`), `www.a2heaven.com`, `www.analog.com` (Maxim/Dallas
  data sheets).
- `archive.org` pages and metadata work, but file downloads redirect to per-item servers (`iaNNNNNN.us.archive.org`), each of which has to be
  allowed. Read `d1`/`d2`/`dir` from `https://archive.org/metadata/<item>` and fetch directly from those.
- Allowed but **not reachable** from here: `www.applelogic.org` (its HTTPS certificate chain fails), `wiki.apple2.org`
  (gateway can't connect), `web.archive.org` (connection dropped during the handshake).
- **When a host is blocked, ask the owner to allow it** (propose the environment change) before concluding something
  can't be found. Use `https://` URLs; plain `http://` doesn't go through the proxy.
