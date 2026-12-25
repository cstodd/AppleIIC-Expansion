# The //c+ and its accelerator

Question: would our card work in an Apple //c+ (A2S4500)? **Probably, with little or no logic change, but nothing here has been measured.** Two
specific risks can be checked with a scope. The bigger unknown may be whether one board fits both machines.

## How it differs from the Laser 128EX

| | Laser 128EX | Apple //c+ |
|---|---|---|
| Method | The CPU itself runs faster, directly on the machine's memory | A 4 MHz CPU runs from its own **8 KB cache**; the rest of the machine stays at 1 MHz |
| Hardware | Gate arrays | 4 MHz 65C02, two 8K SRAMs and an 84-pin gate array (the **CGGA**) licensed from Zip, with its own 16 MHz crystal [1] |
| Speed control | `$C074` | Firmware calls through `$C7C7`; Esc at power-on for 1 MHz [2] |
| Expansion accesses when fast | Up to 2.3 MHz (measured on the Laser card) | Expected at 1 MHz: *inferred, not measured* |

Apple's own description: the CPU and cache sit on one side of the gate array, and the rest of the machine (video, **I/O**, memory, disk, ROM) on the other,
"at the normal 1MHz rate". I/O is among the areas that aren't cached [1].

**Correction to our earlier notes.** We read "port 4 defaults to fast" as a hint that the card might be accessed at 4 MHz. What Appendix H says is that **the code** for ports 3, 4 and
7 can be cached and so run at up to 4 MHz [2]. It doesn't say card registers are accessed at 4 MHz.

## Why our design should cope

- It uses only PH0, the address, R/W and data. Apple's DRAM card also needed 7M and Q3 to run and refresh its RAM.
- The logic passes simulation on an assumed 4 MHz bus, so a 1 MHz bus with different edges is well inside its range.
- The a2heaven RamExpress II+ (SRAM + clock) is sold for both machines, so one card can serve both.

## What could still go wrong

Apple's own //c card is listed as **not working** in the //c+ [1][3]. We don't know why. (Wikipedia says "timing issues" without details; a forum seller claims it does
work.) Candidates that would affect us too:

1. **Card never enabled.** After a reset the card waits for an access to `$C4xx`. On the //c+ that ROM code can be cached. If the CPU reads it from cache, the
   bus never shows `$C4xx` and the card stays off. If this is real, a small CPLD change could fix it.
2. **Extra accesses.** While the CPU runs from cache, what does the 1 MHz bus show? If it repeats the last address, `$C0C3` could be seen twice and the pointer
   would skip a byte.
3. **Different edges.** Bus cycles come from the gate array, not the CPU. The Zip patent describes writes held in buffers and put on the bus in the next PH0 cycle [4].
   Setup and hold times may therefore differ from the //c's.
4. **Fit.** The //c+ card "bridged over the CPU" (forum lead), so connector position and height probably differ. That may mean a second board outline.

The [bench guide](bench-guide.md) section 8 tests all four.

**Clock driver:** no change expected. Its SPI timing comes from bus cycles, not from instruction timing, so a faster CPU shouldn't upset it.

## Sources

1. *Apple IIc Plus Technical Look* (HyperCard stack), Asimov mirror, `documentation/hardware/misc/`. Text extracted from the stack.
2. *Apple IIc Technical Reference*, Appendix H, Asimov mirror, `documentation/hardware/machines/IIcPlus_Zip_HWRefAppendixH.pdf`, pp. 625–634. Esc: the stack [1].
3. Apple IIc Technical Note #7; see [sources.md](sources.md).
4. U.S. Patent 4,794,523 (Zip), Table I. It describes the Zip design in general, not Apple's gate array.

Not read yet: *Apple IIc Plus Schematic*, 7 pages, `https://archive.org/details/AppleIIcPlusSchematic`. The host is blocked in this environment.
