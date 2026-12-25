# Architecture overview (proposed)

Background and reasoning for the //c memory + clock card, built from the research in `docs/`. The **current design** (CPLD
choice, parts, connections, power, checks) is in [docs/preliminary-design.md](docs/preliminary-design.md); where the two differ, that
one is right. Nothing has been built yet. Sources for each fact are in the linked docs.

## 1. The big difference from the Laser card

| | Laser 128EX card (built, rev 0.2) | //c card (proposed) |
|---|---|---|
| Connector | J13, 2×15: a **DRAM port** | J13, 2×17: the **CPU bus** ([j13-memory-expansion-connector.md](docs/j13-memory-expansion-connector.md)) |
| Address registers (`$C0x0`–`$C0x3`) | On the motherboard (UDC/MMU gate arrays) | **On the card** (in the CPLD) |
| Address into the card | Multiplexed row/column ERA0–8 + /RASB + 4×/ECAS | CPU address A0, A1, A4–A15 (no A2/A3) |
| Card's job | Latch row/column, drive SRAM | Decode `$C0C0`–`$C0C3`, hold and increment a 20-bit pointer, read back registers, drive SRAM and the data bus |
| Slot / registers | Slot 5, `$C0D0`–`$C0D3` | Slot 4, `$C0C0`–`$C0C3` |
| Driver ROM | Laser motherboard ROM | //c motherboard ROM `$03`/`$04` (card has no ROM) |

The software view (Slinky-style registers, auto-increment, 1 MB) is the same on both. So the SRAM, RTC and power
approach carries over, but **the CPLD logic is a new design, not a port**.

## 2. Block diagram

```
          Apple //c J13 (2x17, CPU bus)
   D0-D7 ----------------+
   A0,A1,A4-A15 --+      |
   R/W, PH0 ------+      |
   /RESET --------+      |
   (Q3, 7M) ------+      |
                  v      v
            +-------------------+       +------------------+
            |       CPLD        |<----->| '245 data buffer |<---> J13 D0-D7
            | - $C0C0-3 decode  | ctrl  +------------------+
            | - 20-bit pointer  |                |
            |   + read-back     |          card data bus
            | - /RESET disable, |                |
            |   $C4xx enable    |       +------------------+
            | - SRAM strobes    |------>|  1 MB SRAM       |
            | - RTC unlock key  | A0-19 |  (2 x 512K x 8)  |
            |   + SPI port      | /CE..  +------------------+
            +-------------------+                ^
                  | CS, SCLK, DIO                |  VOUT (battery-backed, optional)
                  v                              |
            +-----------+   VBAT   +-------------------------+
            |  RTC      |<---------| supervisor / switchover |<-- CR2032
            | (DS3234)  |          | (MAX693A on the Laser)  |<-- +5V (J13)
            +-----------+          +-------------------------+
```

Whether the CPLD sits on the card-side data bus behind a '245 (as on the Laser card and Apple's card, which uses a
74HCT245) or drives J13 directly is open. It depends on whether the motherboard ever drives D0–D7 during a `$C0Cx` read
(open question).

## 3. CPLD functions

From [card-reference.md](docs/card-reference.md) and [firmware-analysis.md](docs/firmware-analysis.md) (confirmed in //c ROM
`$03`/`$04`):

1. **Decode:** select = A15–A4 = `$C0C` with PH0 high; A1:A0 picks the register. With no A2/A3 the registers mirror at
   `$C0C4`–`$C0CF`. The firmware never uses the mirrors, so that's harmless.
2. **Registers:** `$C0C0` low byte and `$C0C1` middle byte (8-bit read/write); `$C0C2` high nibble (write D3–D0, **read
   `{1111, A19..A16}`**); `$C0C3` data. All three address registers must **read back the live pointer**, including carries.
3. **Auto-increment:** every read or write of `$C0C3` accesses SRAM at the pointer, then adds 1. It is 20 bits wide and
   wraps `$FFFFF` → `$00000`.
4. **Bus behaviour:** reads of the address registers have no side effects, and writes just load them. The firmware does
   `DEC $C0C0` (a read-modify-write instruction), which must work on the //c's 65C02.
5. **Reset:** /RESET disables the registers until any access to `$C400`–`$C4FF` (Memory Expansion Card Tech Note #1).
6. **SRAM strobes:** access during PH0 high; a write ends at the PH0 fall with R/W low. /CE per 512K chip from A19.
7. **Size test safety:** the firmware sizes the card by writing `$A5` at each 64K step from the top down. With a full 1 MB
   that just works. If less is ever fitted, unfitted addresses must not alias, and must **drive a non-matching value**
   rather than float. A floating bus can hand back the `$A5` just written.
8. **RTC:** see section 4.

No refresh logic (SRAM). Apple's card uses a gate array + 16L8 PAL + 74HCT245 for all of this plus DRAM refresh.

**Size:** much bigger than the Laser CPLD in pins. It needs about 17 inputs (14 address, R/W, PH0, /RESET), 8 data,
20 SRAM address outputs, about 5 SRAM/'245 controls and 3 RTC pins: **about 50–55 I/O** (the fitted design uses 58, plus the 4 dedicated inputs). The Laser rev 0.2's ATF1504AS
(PLCC-44, 32 I/O) is too small. An **ATF1508AS TQFP-100** (80 I/O, active; the PLCC-84 is EOL) fits. Alternatively
external counters/latches could hold the pointer, but read-back makes that awkward. **Chosen: ATF1508AS TQFP-100**, 85 of 128 macrocells
in the first fit. A TQFP-100 ATF1504AS has enough pins but the logic fills it completely.

## 4. Real-time clock

From [rtc-dclock.md](docs/rtc-dclock.md):
- **Baseline: reuse the Laser rev 0.2 clock interface.** An 8-byte unlock key written through ordinary card accesses
  switches `$C0C3` to an SPI port for a DS3234. The **122-byte ProDOS driver** fits ProDOS's 125-byte clock slot and never
  disables interrupts. Retarget the driver from `$C0D0`–`$C0D3`/`$C500` to `$C0C0`–`$C0C3`/`$C400`.
- **Option: emulate AE's DClock**, the historical //c clock: a Dallas phantom-clock protocol on D0 at `$08xxxx`. Then
  existing DClock software (`DCLOCK.SYSTEM`, ClockWorks) works unchanged. It costs CPLD logic (a bit-order buffer, a
  sequencer, hundredths faked as `00`). Decision deferred.
- The RTC part itself is a separate choice (the DS3234 is the Laser's).

## 5. Power and battery

- +5 V from J13 (pins 27, 28, 34). GND on pins 9, 10, 30, 32.
- Battery (CR2032) for the RTC. **Battery-backing the SRAM as well** (as the Laser card does with a MAX693A, and as the
  a2heaven RamExpress II+ does) would make the RAM disk survive power-off. That's a product decision, and it needs a
  low-standby SRAM.

## 6. Mechanics (to be confirmed)

- The card mounts **component side down** on four nylon stand-offs, connector at the right, under the keyboard. Only the
  **A2S4100** logic board has J13 (the A2S4000 needs a board upgrade).
- Possible key or split at the J13 pin 17/18 row.
- **//c+ (A2S4500):** has the connector, but its card "bridged over the CPU". Height and position must be checked before
  assuming one board fits both machines.
- Prior art: the a2heaven **RamExpress II+** (1 MB SRAM + RTC + battery, works in the //c and //c+) shows a small board
  fits.

## 7. Timing (to be measured)

1 MHz //c: one access per CPU cycle, data valid in PH0 high. Unlike the Laser, there's no gate array in between, so the
card sees the raw CPU bus timing. Measure read data setup/hold and write data validity against PH0 on a real //c. On the
//c+ (4 MHz CPU with a cache), check what card accesses look like at J13; the schematic puts J13 on the 1 MHz side ([docs/iic-plus.md](docs/iic-plus.md)). Lesson from the 128EX:
don't trust 1 MHz assumptions in accelerated modes.

## 8. Software

- No new memory firmware: the //c ROM drives the card (RAM disk in slot 4, SmartPort, ProDOS, Pascal, DOS 3.3).
  Self-test: `CALL -151`, `C40AG`.
- Clock: a ProDOS driver (the retargeted Laser driver), or none if DClock-compatible.
