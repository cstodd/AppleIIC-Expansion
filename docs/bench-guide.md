# Bench guide: measuring the //c for the memory + clock card

What to measure on a real //c before the schematic is drawn, in order. **Sections 1–8 need no card.** Section 9 uses the Apple and
a2heaven cards the owner has. Allow an evening; if time is
short, do the tests marked ★. The test loops were checked in a 65C02 emulator, but this guide hasn't been tried on a real //c.

The same tests work on a //c+, with the extras in section 8. **The //c+ has a mains power supply inside the case: read section 8 first.**

## Which machines, in what order

The owner has every //c variant. Keep a separate copy of the result tables for each machine measured.

1. **Memory-expansion //c (ROM 3 or 4): everything in sections 1–7.** This one unblocks the schematic.
2. **//c+: the mechanics (section 2) and section 8**, before the board outline is fixed. That decides whether one board can fit both.
3. **A second memory-expansion //c, if there is one: only the ★ tests in sections 4 and 5**, to see how much machines vary.

The original and UniDisk 3.5 //c (ROM 255 and 0) normally have no J13, so there is nothing to measure on them.

## 1. Before opening it

- **Check the model.** In BASIC: `PRINT PEEK(64447)`

  | Result | Machine |
  |---|---|
  | 255 or 0 | Early //c: normally no J13 |
  | **3 or 4** | Memory-expansion //c: what we need |
  | 5 | //c+ |

  ROMs can be swapped, so the real test is whether the board has J13 (logic board A2S4100).
- **Tools:** scope (the SDS1202X-E is fine), 10× probes with **ground springs**, meter, calipers, phone camera, USB stick for screenshots.
- **Parts:** one **2.2 kΩ** resistor, one **33 Ω, 2 W or larger** resistor, a few jumper wires.
- A **third 10× probe** makes the timing tests easier: it goes on the scope's EXT TRIG input.

## 2. Mechanics ★ (power off and unplugged)

Photograph each step of the disassembly. Then find J13 at the right-front of the logic board.

**Don't confuse J13 with J9, the keyboard connector: both are 2×17, 34 pins.** J13 is the one where the meter shows:
- pins **9, 10, 30, 32** connected to ground (the metal shell of the video jack)
- pins **27, 28, 34** connected to each other, and not to ground

Numbering zigzags: 1 is opposite 2, 3 opposite 4, up to 33 opposite 34.

| Measure or photograph | Result |
|---|---|
| J13: pins or socket? Any part number? | |
| J13: pin spacing; width of any gap or key near pins 17/18 | |
| J13: height above the board | |
| Pin 1 position relative to two board edges | |
| The four stand-off holes: diameter, and positions relative to J13 pin 1 | |
| Tallest parts under the card area | |
| **Clearance**: board surface to keyboard underside above J13 and the card area (press modelling clay in and close the case) | |
| Straight-down photo of the whole area with a ruler in shot | |

## 3. Setting up to run it open

- The keyboard normally covers J13. See whether its cable lets it sit to one side **on something non-conductive**. If not, stop and
  tell me; the loops can be started from a disk instead.
- A probe slip between pins 27/28 (+5 V) and a neighbour can damage the machine. **Connect and move probes with the power off.** J13 should be a
  **socket** (a2heaven's manual says the card's pins go into it), so short male jumper wires (under 10 cm) are safer than hand-held probes.
- Ground each probe with its spring to J13 GND: pin 30 is beside PH0, pin 9 is near D0.

| Signal | Pin | | Signal | Pin |
|---|---|---|---|---|
| D0 | 1 | | R/W | 26 |
| D7 | 8 | | +5 V | 27, 28, 34 |
| A0 | 11 | | PH0 | 29 |
| A10 | 19 | | 7M | 31 |
| A15 | 24 | | Q3 | 33 |
| /RESET | 25 | | GND | 9, 10, 30, 32 |

**Scope settings:** 10× on the probe and in the menu, 2 V/div, DC, both channels at the same offset, Normal trigger. Measure times
where the signal crosses **1.5 V**. For worst cases use Persistence for 30 s, or Measure with Statistics on.

**Trigger on A15 rising.** The loops run at `$0300`, so A15 is high only during the one access we care about.
- *Three probes:* CH1 = PH0, CH2 = the signal, EXT = A15. A 10× probe makes 5 V look like 0.5 V there, so set the EXT level to about 0.2 V.
- *Two probes:* CH1 = A15 (trigger), CH2 = PH0, and note when PH0 falls. Then move CH2 to the signal, note its time, and subtract.
  Good to a few ns.

**Test loops.** `CALL -151` for the `*` prompt, type the line, press Return, then `300G`. Ctrl-Reset stops it.

| Loop | Line to type | What it does |
|---|---|---|
| Read | `300:AD C3 C0 4C 00 03` | reads `$C0C3` over and over |
| Write | `300:A9 01 8D C3 C0 EA A9 00 8D C3 C0 A9 00 4C 00 03` | writes `$01`, then `$00`, to `$C0C3` |
| Enable | `300:AD 00 C4 4C 00 03` | reads `$C400`, the access that turns the card on |

## 4. Clock and reset

| Test | How | Expect | Result |
|---|---|---|---|
| ★ PH0 | CH1 = PH0, trigger on it, any time | ~1.02 MHz, ~490 ns high. One low phase in 65 is longer: normal | |
| ★ PH0 edges | Zoom to 10 ns/div on the rise, then the fall | One clean crossing, no bounce between 0.8 and 2.0 V. It clocks the CPLD | |
| /RESET | CH2 = pin 25, press Ctrl-Reset | Clean low pulse, well over 1 µs | |
| 7M, Q3 | One screenshot of each with PH0 | For the record; the design doesn't use them | |

## 5. Write timing ★ (Write loop)

This is the design's tightest point. In the PH0-high half of the access, zoom in on where **PH0 falls**. The two writes overlay, so D0 shows
both levels.

| Test | Signal | Design needs | Tell me if | Result |
|---|---|---|---|---|
| **★ Write-data hold** | D0: from PH0 fall until either level first moves | ≥ 10 ns | under 20 ns | |
| ★ Write data ready | D0: from valid until PH0 falls | ≥ 60 ns (expect hundreds) | under 100 ns | |
| ★ R/W | Low before PH0 rises; stays low after PH0 falls | settled before the rise; ≥ 10 ns after the fall | under 20 ns after | |
| ★ Address | A15 and A0: same two checks | same | under 20 ns after | |

- D0 may hold its level long after the CPU lets go, because nothing else drives the bus. That's good news, but it hides the moment of release. To
  see it, connect **2.2 kΩ from D0 (pin 1) to GND (pin 9)** and look for where the *high* level starts to sag. Record both numbers.
- For reference, the 65C02 data sheet in Apple's manual (NCR, 1 MHz) promises 20 ns of write-data hold. The simulation assumes only 10.
- A0 stays high through the whole access and into the next fetches, so also check A10 if A0 shows no edge.

## 6. Does the motherboard drive the data bus? ★ (no scope)

The card drives D0–D7 when `$C0C3` is read, so the motherboard mustn't. Apple's card did the same, so this should pass.

1. Power off. Connect 2.2 kΩ from D0 (pin 1) to GND (pin 9). Power on, `CALL -151`, type `C0C3` and Return five times.
2. Power off. Move the GND end to +5 V (pin 27). Repeat.
3. Do both again for D7 (pin 8).

| Bit | Resistor to GND | Resistor to +5 V |
|---|---|---|
| D0 (last hex digit odd = 1, even = 0) | | |
| D7 (first hex digit 8–F = 1, 0–7 = 0) | | |

**Pass:** the bit follows the resistor (0, then 1). If a bit ignores it, the motherboard is driving that line and the design must change.

## 7. Power ★

1. No load: measure +5 V at pin 28 against pin 30, at the prompt and while the disk runs (`CATALOG`).
2. Power off. Connect the **33 Ω** resistor from pin 27 to pin 32. It draws about 150 mA, more than we expect the card to. It gets hot: keep it off
   the board. Repeat the measurements, with an external drive attached if you use one.

| | At the prompt | Disk running |
|---|---|---|
| No load | | |
| 33 Ω load | | |

**Pass:** 4.75 V or more every time, and the machine runs normally.

## 8. Extras for a //c+

> **Danger:** the //c+ power supply is inside the case and carries mains voltage. Leave its cover on, keep hands and probes away from it, and unplug
> the machine before touching anything. If any mains wiring is exposed with the case open, don't run it open.

Background: [iic-plus.md](iic-plus.md). Run sections 2–7 at normal speed (4 MHz), then repeat the ★ timing tests at 1 MHz (hold **Esc** at power-on). Then:

| Test | How | What we want to know | Result |
|---|---|---|---|
| PH0 at J13 | Same as section 4, at both speeds | Should stay ~1 MHz at both (per Apple's schematic) | |
| **Extra accesses** | Read loop; show A15 and PH0 | Is A15 high for exactly **one** PH0 cycle each time? Extra cycles would make the RAM pointer skip | |
| Access rate | Read and Write loops; time between A15 pulses | Shorter than the //c's 7 µs (Read) shows the loop runs from cache | |
| **Card enable** | Enable loop; watch A15 | //c: a pulse every 7 µs. If the //c+ shows **none**, `$C400` comes from cache and our card would never be turned on | |
| Position | Photos and heights over the CPU | Can one board fit both machines? | |

## 9. Using the Apple and a2heaven cards

> **The a2heaven RamExpress II+ keeps its RAM on a battery.** Copy anything you want off its RAM disk first. Don't run `C40AG` on it: that test may overwrite the RAM.

### Measure the cards ★ (on the desk, no computer needed)

These may save opening a machine just for mechanics: Apple's card is known to fit the //c, and a2heaven sells theirs for the //c and //c+.

| Measure or photograph | Apple card | a2heaven card |
|---|---|---|
| Straight-down photos of both sides, with a ruler; chip and board markings readable | | |
| Board outline, length × width | | |
| Connector: pin length, thickness and spacing; any gap or key near pins 17/18; part number | | |
| Pin 1 position relative to two board edges | | |
| Stand-off holes: diameter, and positions relative to pin 1 | | |
| Height above the board and below it (**this is our height budget**) | | |

We only want the dimensions and the connector type, not a copy of anyone's design.

### Quick tests at the keyboard

Fit cards with the machine unplugged. **Don't force Apple's card into the //c+**: Apple says it doesn't work there. The schematics show the same pinout, but
check first that it lines up and touches nothing.

This program only reads the card's RAM. It turns the card on, sets the pointer to 0, reads 256 bytes and stops:

1. Press Ctrl-Reset, then `CALL -151`.
2. Type `C0C0.C0C2` and note the three bytes (is the card already on?).
3. Type `300:AD 00 C4 9C C0 C0 9C C1 C0 9C C2 C0 A2 00 AD C3 C0 CA D0 FA 60`
4. Type `300G`, then `C0C0.C0C2`, and note the three bytes.
5. Press Ctrl-Reset, `CALL -151`, `300G`, `C0C0.C0C2`. Do this three times. (The program survives the reset.)

| Result | Meaning |
|---|---|
| `00 01 F0` | Good: exactly 256 accesses, and the card is on |
| `00 02 F0`, or any other count | Extra or missing accesses |
| Three bytes that ignore the program | The card isn't being turned on |

The third byte may start with something other than `F` on the a2heaven card.

| Card and machine | Step 2 | Step 4 | Step 5 |
|---|---|---|---|
| Apple card, //c | | | |
| Apple card, //c+ | | | |
| Apple card, //c+ at 1 MHz (Esc at power-on) | | | |
| a2heaven card, //c | | | |
| a2heaven card, //c+ | | | |

How far to trust it: a failure on the //c+ is a strong warning for our card. A pass with *Apple's* card is good evidence. A pass with a2heaven's is weaker, because it may have
been designed around the problem. If step 2 already reads like a working card, the ROM turned it on and the enable question is still open: do the Enable loop in section 8.

## 10. What to send back

The filled-in tables, the photos, and screenshots of the write hold, the PH0 edges and anything that looks odd. That is enough to start the schematic.
