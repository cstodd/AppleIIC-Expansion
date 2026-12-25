# AppleIIC-Expansion

Apple //c variant of the [Laser 128EX memory + clock card](https://github.com/cstodd/Laser128EX-Expansion)
(SRAM in place of DRAM, a CPLD, DS3234 RTC).

## Status: preliminary design

The Laser card works in a real machine, so design has started. The CPLD logic is written, fitted (ATF1508AS, TQFP-100) and
simulated. No schematic or board yet: those wait for measurements on a real //c. The repo also holds the research on the
memory-expandable //c (ROM `$03`/`$04`) and the //c+.

## Start here

| File | What |
|---|---|
| [CLAUDE.md](CLAUDE.md) | Working rules and the reading order for a fresh session |
| [progress.md](progress.md) | Where the project is now, decisions, next steps, history |
| [changelog.md](changelog.md) | Dated log of changes |
| [docs/preliminary-design.md](docs/preliminary-design.md) | **The current design**: CPLD choice, parts, connections, power, what was checked |
| [cpld/rev01/](cpld/rev01/) | CPLD Verilog, testbench, pins and fit (`.jed`) |
| [docs/bench-guide.md](docs/bench-guide.md) | Step-by-step measurements on a real //c (or //c+), with result tables |
| [docs/iic-plus.md](docs/iic-plus.md) | How the //c+ accelerator works and what it means for the card |
| [software/rev01/](software/rev01/) | ProDOS clock driver, installer and SET.CLOCK, with tests |
| [architecture.md](architecture.md) | Background and reasoning (CPLD, SRAM, RTC, power, mechanics) |
| [building.md](building.md) | Research tools (`tools/`), CPLD build, planned board/driver toolchain |

## Research docs

| File | What |
|---|---|
| [docs/j13-memory-expansion-connector.md](docs/j13-memory-expansion-connector.md) | //c J13 (2×17) pinout from the IIc Technical Reference Manual and schematic 050-0180, compared with the Laser's J13, and what it means for the card |
| [docs/card-reference.md](docs/card-reference.md) | Apple's card: registers, gate array/PAL/'245, refresh, layout, firmware map (from the card's technical reference) |
| [docs/firmware-analysis.md](docs/firmware-analysis.md) | What the card firmware needs from the hardware (register read-back, wrap, size test), from a disassembly |
| [docs/rtc-dclock.md](docs/rtc-dclock.md) | RTC options: port the Laser rev 0.2 interface (baseline) or emulate AE's DClock (the //c clock convention); the DClock protocol; the a2heaven RamExpress II+ (existing SRAM + RTC card) |
| [docs/sources.md](docs/sources.md) | Documents found (and where), key facts from each, and what's still missing or blocked |
| [docs/open-questions.md](docs/open-questions.md) | Things still to find out or measure |
| [docs/ref/](docs/ref/) | Crops of the source pages |
| [tools/](tools/) | `dis65.py` (6502 disassembly of ROM ranges), `prodos_extract.py` (ProDOS disk images) |

## Key finding so far

The Laser's J13 is a **DRAM port**: the motherboard gate arrays hold the address registers and generate
RAS/CAS/refresh. The //c J13 is a **CPU-bus port** (D0–7, A0/A1/A4–A15, R/W, PH0, Q3, 7M, /RESET): the card
must decode `$C0C0–$C0C3`, hold the auto-incrementing address register and drive the data bus itself. The
SRAM/RTC approach carries over; the CPLD logic has to be redesigned, not ported.
