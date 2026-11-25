# Progress

_Last updated: 2026-11-25._

## Where we are now

**Phase: research (paused at a natural stopping point).** The research needed before a design is largely done. The
remaining items need real hardware or decisions that should wait for the Laser card.

**Gate before any design work:** the Laser 128EX card (rev 0.2, [Laser repo](https://github.com/cstodd/Laser128EX-Expansion))
must be ordered, built and validated in a real machine.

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
- **Proposed architecture:** a bigger CPLD (about 50–55 I/O, likely ATF1508AS TQFP-100), 1 MB SRAM, '245, RTC,
  battery. → [architecture.md](architecture.md)
- **Prior art:** the a2heaven RamExpress II+ (1 MB SRAM + DClock-compatible RTC, //c and //c+).

### Open (full list: [docs/open-questions.md](docs/open-questions.md))
- Needs a real //c / //c+: J13 bus timing against PH0, whether the motherboard drives D0–D7 on `$C0Cx` reads,
  connector part, height and keying, the //c+ card position over the CPU, //c+ 4 MHz behaviour.
- Decisions for later: DClock compatibility, battery-backing the SRAM, //c+ support.
- Sources still missing: the IIe card schematic (670-0024) and PAL equations, the apple2 wiki's //c vs //c+ notes.
  Their hosts aren't reachable from the cloud environment.

### Next steps (when work resumes)
1. Wait for the Laser card validation (owner's call).
2. If the owner can reach them from a normal browser: the 670-0024 schematic (applelogic.org) and wiki.apple2.org *RAM Cards*.
3. With hardware: scope J13 on a //c (PH0, R/W, D0–D7, a `$C0C3` read and write), measure the connector and the space
   above it, and look inside a //c+.
4. Then: decisions (RTC compatibility, battery-backed SRAM, //c+), then CPLD Verilog + testbench, as on the Laser card.

## Where we've been

| Date | What |
|---|---|
| 2026-11-17 | Started in the Laser repo with a J13 comparison, then moved the //c research here. Found the J13 pinout (and its misprint), Apple's tech notes, the dealer installation guide and IIc+ accelerator notes. Read the card's own technical reference (supplied by the owner). Disassembled the card firmware (IIe ROM 341-0344A), then confirmed it against //c ROM `$03`/`$04` (supplied by the owner). Applefritter research (//c+ conflict, "Tiger Tail Plus", floating-bus size-test failure). Found the a2heaven RamExpress II+ and worked out AE's DClock protocol from AE's source. Settled the RTC baseline on the Laser rev 0.2 interface. |
| 2026-11-25 | Added the fresh-start docs (`CLAUDE.md`, `architecture.md`, `building.md`, `progress.md`, `changelog.md`) and the research tools in `tools/`. |

Details per change: [changelog.md](changelog.md).
