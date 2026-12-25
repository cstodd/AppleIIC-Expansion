# Changelog

Newest first. Update at least every couple of hours of work and before ending a session (see `CLAUDE.md`).

## 2026-12-25
- Wrote [docs/bench-guide.md](docs/bench-guide.md): mechanics, timing, bus-drive and power tests for a real //c, plus //c+ extras.
- Wrote [docs/iic-plus.md](docs/iic-plus.md). Correction: "port 4 fast" means its ROM code is cacheable, not that card registers are accessed at 4 MHz.
- Read Apple's //c+ schematic (owner allowed archive.org): J13 has the //c pinout and sits on the 1 MHz side of the accelerator.
- The owner has every //c variant, including a //c+. Added a machine order to the bench guide: memory-expansion //c first, then //c+.
- The owner also has Apple's //c memory card and an a2heaven RamExpress II+. Added bench guide §9: card dimensions, and a typed test that shows extra accesses
  or a card that never turns on (checked in emulation). J13 is a socket, per a2heaven's manual.
- Rewrote `progress.md` as a summary: status, decisions with reasons, risks, the owner's hardware, next steps.
- PR #1 merged the preliminary design into `main`. Bench results go on branch `claude/bench-results`.
- New risk: a cached `$C4xx` read would never enable the card.

## 2026-12-24
- **Preliminary design started** at the owner's request; the Laser rev 0.2 card is working, so the gate is met. Work moved
  from `main` to a branch. New: `docs/preliminary-design.md`.
- **CPLD chosen: ATF1508AS-10AU100 (TQFP-100).** The same logic fits at 85/128 macrocells; a TQFP-100 ATF1504AS came out full (65/64).
- **`cpld/rev01/`:** Verilog, testbench (Apple's ROM diagnostics, RAM, clock port, SRAM/DS3234 timing), locked pins, fit scripts,
  `.jed`. Passes as RTL and as fitted equations. //c bus timing is assumed, not measured.
- **Power:** the part draws 160–180 mA at full power, so 105 of 128 macrocells run in reduced-power mode. `/WE`, MA and the PH0 delay loop
  stay fast; with `/WE` slow, writes fail in simulation.
- **Clock software ported** (`software/rev01`): 122-byte driver, CLOCK.SYSTEM, SET.CLOCK, data disk. `test.py` emulates it, then
  replays its bus cycles into the CPLD Verilog and the fitted equations: all reads match.
- **Owner decisions:** battery-back the SRAM; have JLCPCB fit the CPLD (LCSC stock is thin, so it may need Global Sourcing or
  consignment).
- No independent fuse check as on the Laser card: the open fuse database lacks the ATF1508AS.
- Corrected: the Laser repo's default branch is now `main`.

## 2026-11-25
- `7e9d71c` **Added fresh-start docs:** `CLAUDE.md` (working rules, reading order, changelog rule, git, copyright, network notes,
  owner-supplied files), `architecture.md` (proposed card design), `building.md` (research tooling + planned design
  toolchain), `progress.md` (status snapshot and history), and this changelog.
- **Added `tools/`:** `dis65.py` (py65-based 6502/65C02 disassembler for ROM ranges) and `prodos_extract.py` (lists and
  extracts ProDOS disk images). Both re-tested against the //c ROM `$04` image and the DClock disk.
- README: links to the new docs and tools.

## 2026-11-17
- `59dbee6` **RTC baseline changed** to the Laser rev 0.2 clock interface (its driver is 122 bytes and fits ProDOS's
  clock slot, with no stub, aux body or swap). DClock emulation is optional. This corrected an earlier reading that was
  based on the Laser repo's stale rev 0.1 notes; the Laser notes were marked superseded there (Laser PR #2).
- `4f4a54d` DClock compatibility clarified: emulate the *protocol* in the CPLD; no DS1215/DS1315 fitted. Data-sheet check deferred.
- `50bfb31` `docs/rtc-dclock.md`: the a2heaven RamExpress II+ (prior art); the AE DClock protocol from AE's `SOURCE.UTIL`
  and the disassembled `AE.CLOCK.PTCH` (unlock `C5 3A A3 5C ×2` on D0 at `$08xxxx`; the ProDOS patch leaves `$C0C1` unset).
- `5642b1f` Applefritter findings: //c+ compatibility conflict, the //c+ card bridges over the CPU ("Tiger Tail Plus"),
  a floating bus fools the size test (so absent memory must drive a non-matching value).
- `fed3e37` Confirmed the card driver in //c ROM `$03`/`$04` matches the IIe card ROM byte-for-byte. ROM `$04` changes only
  the STATUS reply.
- `d9b0106` `docs/firmware-analysis.md`: hardware requirements from disassembling the IIe card ROM 341-0344A.
- `18e2bc5` `docs/card-reference.md`: from the *Apple IIc Memory Expansion Card Technical Reference* (20-bit pointer, gate
  array + PAL + '245, refresh, layout, ROM map). Pin 23 = A14 confirmed.
- `fa42bdc` `docs/sources.md`: Apple tech notes, dealer installation guide, IIc+ accelerator appendix.
- `3cb5634` Research start: README, `docs/j13-memory-expansion-connector.md`, `docs/open-questions.md`, reference crops.
- `cfa035b` Initial commit (README).
