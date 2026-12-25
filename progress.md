# Progress

_Last updated: 2026-12-25._

## Where we are now

**Phase: preliminary design, rev 0.1** ([docs/preliminary-design.md](docs/preliminary-design.md)). The logic and clock software pass in simulation.
**Nothing has been built or run on a real //c.** The project is waiting on the owner's measurements
([docs/bench-guide.md](docs/bench-guide.md)). The design started once the [Laser rev 0.2 card](https://github.com/cstodd/Laser128EX-Expansion) was working in a real machine (since 2026-11-29).

| Part | Status |
|---|---|
| CPLD (`cpld/rev01`) | Written and fitted: 85 of 128 macrocells. Passes simulation as Verilog and as fitted equations. **Bus timing is assumed, not measured** |
| Clock software (`software/rev01`) | 122-byte driver, CLOCK.SYSTEM and SET.CLOCK done. Pass in emulation and when replayed into the CPLD logic |
| Bench guide | Written; tests starting, no results yet |
| Schematic, board | Not started. Need the measurements |

All of this is on `main` (merged 2026-12-25, PR #1). The owner is starting the bench guide tests; results go on branch `claude/bench-results`.

### Decisions

| Decision | Who / when | Why |
|---|---|---|
| CPLD: ATF1508AS-10AU100, TQFP-100 | Owner asked for the most reasonable CPLD, 2026-12-24 | The smaller ATF1504AS came out full (65 of 64). [Details](docs/preliminary-design.md) §1 |
| JLCPCB fits the CPLD; it's programmed afterwards over JTAG | Owner, 2026-12-24 | 0.5 mm pitch. Stock at JLCPCB is thin, so it may need Global Sourcing or consignment |
| 1 MB SRAM, battery-backed | Owner, 2026-12-24 | Reuses the Laser card's proven battery circuit |
| Clock: DS3234 with the Laser rev 0.2 interface, moved to `$C0C0`/`$C400` | 2026-11-17 | Its driver fits ProDOS's clock slot. [Details](docs/rtc-dclock.md) |
| Most of the CPLD in reduced-power mode, 23 macrocells fast | Design, 2026-12-24 | About 100 mA (estimate) instead of 160–180 mA |
| Work on a branch; pull request only when the owner asks | Owner | Development has started |

**Not decided:**
- One board for both the //c and //c+, or two outlines. Waits for the measurements.
- Socketed or surface-mount for the other chips. Surface mount is recommended if JLCPCB assembles the board; waits for the clearance.
- DClock compatibility (deferred, optional).

### What we know
- **J13 pinout:** confirmed from three sources, and the same on the //c+. Pin 23 = A14 (one Apple table misprints it); no A2/A3.
  → [docs/j13-memory-expansion-connector.md](docs/j13-memory-expansion-connector.md)
- **The card is the memory controller:** it decodes `$C0C0`–`$C0C3` and holds a 20-bit auto-incrementing pointer. → [docs/card-reference.md](docs/card-reference.md)
- **What the ROM expects of the card:** confirmed byte-for-byte in //c ROM `$03` and `$04`. → [docs/firmware-analysis.md](docs/firmware-analysis.md)
- **//c+:** J13 is on the 1 MHz side of the accelerator, so the card should work with little or no logic change. → [docs/iic-plus.md](docs/iic-plus.md)

### Main risks
- **Write timing on the //c:** the design needs write data held at least 10 ns after PH0 falls.
- **//c+:** a cached `$C4xx` read might never turn the card on; the bus might repeat accesses; Apple's own card is listed as not working there, reason unknown.
- **CPLD supply:** thin stock at JLCPCB, and an unconfirmed end-of-life date in one distributor listing.

### Hardware the owner has
Every //c variant including a //c+, Apple's //c memory expansion card, an a2heaven RamExpress II+, and a Siglent SDS1202X-E scope.

### Next steps
1. **Owner:** measure and photograph the RamExpress II+ and Apple card (bench guide §9). No computer needed.
2. **Owner:** run the typed card test on the //c, then the //c+ (§9). Back up the RamExpress II+ RAM disk first.
3. **Owner:** scope the memory-expansion //c (§2–7), then the //c+ (§2 and §8).
4. Put the measured timing into the CPLD testbench and re-run it.
5. Confirm the CPLD's lifecycle status and how JLCPCB will get it.
6. Schematic, then board.

Full list of open questions: [docs/open-questions.md](docs/open-questions.md).

## Where we've been

| Date | What |
|---|---|
| 2026-11-17 | Started in the Laser repo with a J13 comparison, then moved the //c research here. Found the J13 pinout (and its misprint), Apple's tech notes, the dealer installation guide and IIc+ accelerator notes. Read the card's own technical reference (supplied by the owner). Disassembled the card firmware (IIe ROM 341-0344A), then confirmed it against //c ROM `$03`/`$04` (supplied by the owner). Applefritter research (//c+ conflict, "Tiger Tail Plus", floating-bus size-test failure). Found the a2heaven RamExpress II+ and worked out AE's DClock protocol from AE's source. Settled the RTC baseline on the Laser rev 0.2 interface. |
| 2026-11-25 | Added the fresh-start docs (`CLAUDE.md`, `architecture.md`, `building.md`, `progress.md`, `changelog.md`) and the research tools in `tools/`. |
| 2026-12-24 | Laser card validated, so design started. Chose the ATF1508AS by fitting both candidates; wrote, fitted and simulated the rev 0.1 CPLD logic. Ported the clock driver. Decided: battery-backed SRAM, CPLD fitted by JLCPCB. |
| 2026-12-25 | Wrote the bench guide. Read Apple's //c+ schematic: same J13 pinout, on the 1 MHz side of the accelerator. Learned which machines and cards the owner has, and added tests that use them. |

Details per change: [changelog.md](changelog.md).
