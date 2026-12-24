# //c clock software, rev 0.1

For the DS3234 clock on the card. Ported from the Laser rev 0.2 software. **Tested in emulation and against the CPLD
logic; never run on a real //c.**

| File | What |
|---|---|
| `clkdrv.s` | The ProDOS clock driver: **122 bytes**, inside ProDOS's own 125-byte clock slot. Never disables interrupts. 1,584 cycles (~1.6 ms) per call |
| `clocksys.s` → `CLOCK.SYSTEM` | Finds the card, installs the driver, starts BASIC.SYSTEM. Put it before BASIC.SYSTEM on the boot disk |
| `clockset.s` → `CLOCK.SET`, `basic/SET.CLOCK.bas` | Show and set the time (`RUN SET.CLOCK`) |
| `rtcspi.inc`, `defs.inc` | Clock access for the utilities; addresses |
| `dist/IICCLOCK.po` | ProDOS data disk with the three programs (not bootable) |

Changes from the Laser version: registers at `$C0C0`–`$C0C3`, enabled through `$C400`; messages; no write to the Laser's speed register
(`$C074`). There is no CARD.TEST: the //c has a RAM test in ROM (`CALL -151`, then `C40AG`).

One rule carries over: an interrupt handler must not use the expansion RAM while the driver runs.

## Build and test
```sh
python3 software/rev01/build.py     # needs ca65/ld65 (apt install cc65)
python3 software/rev01/test.py      # needs py65 (pip) and iverilog; -v lists every check; ~6 s
```
Set `PRODOS_DSK` to a ProDOS 2.4 disk image (the Laser repo has `software/prodos/ProDOS_2_4.dsk`) and `build.py` also writes a bootable
`dist/IICCLOCK.boot.po`. It's git-ignored because ProDOS isn't ours to publish.

`test.py` checks:
- **In emulation:** six dates and pointer positions, an interrupt at each of the 514 instruction boundaries, a reset at
  every seventh one, another clock already installed, no clock, and no card at all. The RAM disk must be unchanged each time.
- **Against the CPLD:** it records all 10,955 bus cycles of a session (install, read, set, read), then replays them into
  `cpld/rev01/iic_ramcard.v` and into the fitted equations. Every read must match.
