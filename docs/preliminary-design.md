# Preliminary design, rev 0.1

Started 2026-12-24 at the owner's request, after the Laser rev 0.2 card worked in a real machine. **Status: CPLD logic
written, fitted and simulated. No schematic, board or real //c measurement yet.** Every bus-timing number below is
a data-sheet or assumed value until J13 has been scoped.

## 1. CPLD choice: ATF1508AS-10AU100 (TQFP-100)

The same logic was fitted to both candidates with Atmel's fitter:

| | ATF1504AS, TQFP-100 | **ATF1508AS, TQFP-100** |
|---|---|---|
| Macrocells | **65 of 64** as the fitter counts them: completely full, with free pin choice | **85 of 128** (66%), pins locked |
| I/O pins | 60 of 64 | 58 of 80 |
| Room for changes (DClock emulation, timing fixes) | None | 43 macrocells, 22 pins |
| Supply current, data-sheet typical | not compared | 160–180 mA full power, 65–85 mA reduced |

- The Laser's 44-pin ATF1504AS is ruled out by pins alone (32 I/O).
- The ATF1508AS in PLCC-84 would be socketable but is end-of-life. **The TQFP-100 can't be socketed**: 0.5 mm pitch,
  soldered, programmed in place over JTAG.

**Decision (2026-12-24): order the boards from JLCPCB with the CPLD fitted.**
- JLCPCB stocks almost none: LCSC part C31179 shows 5–11 pieces at about $23. DigiKey (~1.8k in Nov 2026) and Mouser (180, about
  $14–18) have it. These are listing snapshots; check before ordering.
- If LCSC has too few, JLCPCB can buy it (*Global Sourcing*: 9–15 days, non-refundable, and it must arrive before the assembly order
  can be placed) or accept parts we ship (*consignment*). Sources: JLCPCB help pages on both services.
- A distributor listing shows a projected end-of-life date for this part. **Not confirmed**: check Microchip's status before
  committing to a board.
- It arrives **blank**. Program it through J2 with the ATDH1150USB, as on the Laser card. So J2 must work with the board on the
  bench, powered from a supply.
- Once a board is being assembled anyway, surface-mount versions of the other chips cost little extra and keep the card low, which
  helps under the keyboard. Recommended; decide with the clearance measurement. Keep all assembled parts on one side.

## 2. Parts

| Ref | Part | Job |
|---|---|---|
| U1 | ATF1508AS-10AU100 | Registers, 20-bit pointer, SRAM strobes, clock port |
| U2 | 74AHCT245 | Data buffer, J13 D0–D7 to the card bus XD0–7 |
| U3, U4 | 2 × AS6C4008-55 (512K × 8) | 1 MB SRAM |
| U5 | MAX693A | Battery switchover, SRAM chip-enable gate, power reset |
| U6 | DS3234 | Clock, 3-wire SPI |
| BT1 | CR2032 | Battery |
| R1, C1 | 0 Ω; C1 not fitted | PH0 delay loop (section 4) |
| J1, J2 | 2×17 mate for J13; 2×5 JTAG | |

U2–U6 and the battery circuit are the ones proven on the Laser rev 0.2 card, which draws 3.63 µA from the battery when off.
**The SRAM is battery-backed** (owner's decision, 2026-12-24). Package choice (DIP sockets or surface mount) waits for the
clearance under the keyboard.

## 3. Connections

| From | To |
|---|---|
| J13 D0–D7 (pins 1–8) | U2 B side |
| J13 A0, A1, A4–A15 (11–24), R/W (26), PH0 (29), /RESET (25) | U1 |
| J13 R/W | also U2 DIR (high = card to //c) |
| J13 7M (31), Q3 (33) | U1 spare pins 84 and 83 through **unfitted** links: not used, available if scoping shows a need |
| J13 +5 V (27, 28, 34), GND (9, 10, 30, 32) | card supply |
| U1 XD0–7 | U2 A side, both SRAMs' DQ |
| U1 MA0–MA18 | both SRAMs' address pins. MA19 picks the chip inside U1; bring it to a test pad |
| U1 `ram_ce_n` | U5 CE IN; U5 CE OUT to CE# of both SRAMs |
| U1 `oe0_n`/`we0_n`, `oe1_n`/`we1_n` | U3, U4 |
| U1 `buf_oe_n` | U2 /OE |
| U1 `rtc_cs_n`, `rtc_sclk`, `rtc_dio` | U6, with DIN and DOUT joined and the pull-down as on the Laser card |
| U5 /RESET | U1 `pwr_rst_n` |
| U5 VOUT | SRAM supply |

U1 pin numbers are in [`cpld/rev01/fit/pins.txt`](../cpld/rev01/fit/pins.txt), grouped by function: address and control inputs on
pins 5–23, data and strobes on 29–50, SRAM address on 52–77, clock and resets on the dedicated inputs 87–90. They
**can still move** to suit the board layout; re-run the fit if they do.

## 4. How the CPLD works

Source: [`cpld/rev01/iic_ramcard.v`](../cpld/rev01/iic_ramcard.v). PH0 is the only clock.

- **PH0 high:** the access itself. Strobes go to the SRAM, or a register is driven onto the bus.
- **PH0 falls:** `/WE` ends. The CPLD captures what the access was, and the write data.
- **PH0 rises:** the pointer changes, using the captured copy.

So the SRAM address holds still for half a cycle after a write ends. The one place that needed care is the start of the next
access, because the address moves just as PH0 rises. `/WE` therefore waits for a **delayed copy of PH0** that leaves U1 on
pin 85 and returns on pin 88. The same copy keeps read data on the bus a little after PH0 falls. R1/C1 in that loop
allow adjustment without a new board. The loop is about 10 ns as built, and **4 to 12 ns passes every check**. At 15 ns the
SRAM chip-enable stays on slightly past the test's 45 ns limit after PH0 falls (RAM and bus timing are still clean); at 20 ns
the clock chip's SPI pulse is too short on a 4 MHz bus.

Other behaviour, all from [firmware-analysis.md](firmware-analysis.md): `$C0C2` reads back with D7–D4 = 1, the pointer wraps at 20 bits, and
/RESET turns the registers off until a `$C4xx` access. /RESET also locks the clock port. It doesn't clear the pointer; whether
Apple's card does is unknown.

**Clock port:** the Laser rev 0.2 protocol unchanged (same 8-byte key, same control bits). The 122-byte ProDOS driver
needed only new addresses. It passes in emulation, and its recorded bus cycles replay correctly into this logic:
[`software/rev01`](../software/rev01/README.md).

## 5. Power

The //c's internal converter supplies **1.5 A at +5 V in total**, including an external drive (IIc Technical Reference, Table 11-4).
How much of that a //c already uses is not known yet. An ATF1508AS at full power would take 160–180 mA, so the design runs
most of it in reduced-power mode, which adds 11 ns to each pass:

- **Full speed (23 macrocells):** `/WE` ×2, MA0–19 and the PH0 loop. With `/WE` in reduced-power mode, writes fail in simulation: the
  strobe would end after the CPU may have removed its data.
- **Reduced power (105):** everything else.
- Estimate: **about 100 mA** for U1, interpolated from the data-sheet typicals. Measure it on the first board.

## 6. What was checked

`cpld/rev01/fit/build.sh` runs the testbench on the Verilog and again on the fitter's own equations. Both pass:

- Apple's register diagnostic, rollover, `DEC $C0C0` and size test (reports 1024K), as sequences taken from the ROM disassembly
- RAM at random addresses and across the 64K, 256K, 512K and 1 MB boundaries; back-to-back accesses
- No response to nearby addresses, or before a `$C4xx` access after reset
- Unlock key (every state × every byte), clock reads and writes, lock, both resets
- SRAM and DS3234 data-sheet timing, at 1 MHz and at an assumed 4 MHz, with delays skewed between outputs
- Eleven deliberately broken versions (nine logic, two timing) all fail, so the tests do catch faults

Read data is ready about 390 ns before PH0 falls at 1 MHz (assumed 4 MHz bus: 27 ns). SRAM speed isn't a concern on a stock //c.

**Limits of these checks**
- The bus model isn't measured. The tightest point is the **end of a write**: `/WE` ends up to 10 ns after PH0 falls, and the CPU is only
  guaranteed to hold its data 10 ns. The '245's own delay is the margin.
- Register read-back paths have no delay modelled (there is ample time at 1 MHz).
- The Laser card's third check, decoding the `.jed` fuses independently, **isn't possible**: the open fuse database doesn't cover the
  ATF1508AS. The final `.jed` is also patched by our script (`lowpower.py`) to set the power bits; the script confirms that only
  those bits differ from the fitter's output.

## 7. Before a schematic or board

How to do 1–3: [bench-guide.md](bench-guide.md).

1. **Scope J13 on the real //c:** PH0, R/W, an address line and D0 on `$C0C3` reads and writes. Most wanted: write-data hold after PH0
   falls, and whether the motherboard drives D0–D7 during a `$C0Cx` read (if it does, U2 would fight it).
2. **Measure the mechanics:** connector type, height, keying at pins 17/18, stand-off holes, clearance under the keyboard.
3. **Measure the //c's +5 V current** without the card.
4. **Check the CPLD's lifecycle status and stock** (section 1).
