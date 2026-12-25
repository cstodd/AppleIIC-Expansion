# Progress

_Last updated: 2026-12-25._

## Where we are now

**Phase: preliminary design, rev 0.1** ([docs/preliminary-design.md](docs/preliminary-design.md)). The gate is met: the
[Laser rev 0.2 card](https://github.com/cstodd/Laser128EX-Expansion) has worked in a real machine since 2026-11-29.

| Part | Status |
|---|---|
| CPLD (`cpld/rev01`) | Logic written and fitted: ATF1508AS TQFP-100, 85/128 macrocells. Passes simulation as Verilog and as fitted equations. **Bus timing assumed, not measured** |
| Schematic, board | Not started. Need //c measurements first |
| Clock software (`software/rev01`) | Driver (122 bytes), CLOCK.SYSTEM and SET.CLOCK done. Pass in emulation and when replayed into the CPLD logic. Not run on hardware |

### Settled (with where it's documented)
- **Connector:** the //c J13 pinout is confirmed from three sources. Pin 23 = A14; the IIc Technical Reference table
  misprints it as A15. No A2/A3. → [docs/j13-memory-expansion-connector.md](docs/j13-memory-expansion-connector.md)
- **The card is the memory controller:** the CPU bus comes in on J13, and the card decodes `$C0C0`–`$C0C3` and holds a
  20-bit auto-incrementing pointer. → [docs/card-reference.md](docs/card-reference.md)
- **Firmware requirements** (register read-back, `$C0C2` upper nibble reads 1s, 20-bit wrap, read-modify-write, size test,
  reset/`$C4xx` enable): from the IIe card ROM and confirmed byte-for-byte in //c ROM `$03` and `$04`.
  → [docs/firmware-analysis.md](docs/firmware-analysis.md)
- **RTC baseline:** reuse the Laser rev 0.2 clock interface (unlock key + SPI port + 122-byte ProDOS driver), retargeted
  to `$C0C0`/`$C400`. DClock emulation is an optional extra (deferred). → [docs/rtc-dclock.md](docs/rtc-dclock.md)
- **CPLD:** ATF1508AS TQFP-100, settled by fitting both candidates. The TQFP-100 ATF1504AS came out completely full.
  → [docs/preliminary-design.md](docs/preliminary-design.md) §1
- **Prior art:** the a2heaven RamExpress II+ (1 MB SRAM + DClock-compatible RTC, //c and //c+).

### Open (full list: [docs/open-questions.md](docs/open-questions.md))
- Needs a real //c / //c+: J13 bus timing against PH0, whether the motherboard drives D0–D7 on `$C0Cx` reads,
  connector part, height and keying, the //c+ card position over the CPU, //c+ 4 MHz behaviour.
- Decisions for later: DClock compatibility, whether one board serves both the //c and //c+ (the owner has both to measure; electrically it looks feasible: [docs/iic-plus.md](docs/iic-plus.md)).
- Sources still missing: the IIe card schematic (670-0024) and PAL equations, the apple2 wiki's //c vs //c+ notes.
  Their hosts aren't reachable from the cloud environment.

### Next steps
1. On a real //c: scope J13 (write-data hold after PH0 falls; does the motherboard drive D0–D7 on a `$C0Cx` read?), measure
   the connector, stand-offs and clearance, and the +5 V current. **Waiting on the owner**, step by step: [docs/bench-guide.md](docs/bench-guide.md).
2. Put the measured timing into the CPLD testbench and re-run it.
3. Confirm the CPLD's lifecycle status and how JLCPCB will get it (preliminary-design.md §1).
4. Schematic, then board. Decided: battery-backed SRAM; JLCPCB fits the CPLD.

## Where we've been

| Date | What |
|---|---|
| 2026-11-17 | Started in the Laser repo with a J13 comparison, then moved the //c research here. Found the J13 pinout (and its misprint), Apple's tech notes, the dealer installation guide and IIc+ accelerator notes. Read the card's own technical reference (supplied by the owner). Disassembled the card firmware (IIe ROM 341-0344A), then confirmed it against //c ROM `$03`/`$04` (supplied by the owner). Applefritter research (//c+ conflict, "Tiger Tail Plus", floating-bus size-test failure). Found the a2heaven RamExpress II+ and worked out AE's DClock protocol from AE's source. Settled the RTC baseline on the Laser rev 0.2 interface. |
| 2026-11-25 | Added the fresh-start docs (`CLAUDE.md`, `architecture.md`, `building.md`, `progress.md`, `changelog.md`) and the research tools in `tools/`. |
| 2026-12-24 | Laser card validated, so design started. Chose the ATF1508AS by fitting both candidates; wrote, fitted and simulated the rev 0.1 CPLD logic. Ported the clock driver. Decided: battery-backed SRAM, CPLD fitted by JLCPCB. |

Details per change: [changelog.md](changelog.md).
