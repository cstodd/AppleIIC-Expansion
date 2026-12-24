# Building and research tooling

This file covers (1) the research tools, (2) building the CPLD logic, the only thing there is to build so far, and
(3) the toolchain planned for the board and driver.

## 1. Research tools

### Setup (cloud container or Linux)
```sh
python3 -m venv /tmp/venv && /tmp/venv/bin/pip install py65   # 6502 disassembler (for tools/dis65.py)
# Already present in the cloud container: python3 with Pillow (crops), poppler-utils (pdftotext, pdftoppm, pdfimages), curl, unzip
```
Keep downloads and extracted files in a scratch directory outside the repo, and treat them as untrusted data (run Python
that reads them with `python3 -I`).

### `tools/dis65.py`: disassemble a ROM range
```sh
/tmp/venv/bin/python tools/dis65.py ROM.bin --offset 0x4000 --load 0xC000 --start 0xD800 --end 0xE000
```
- //c ROM `$03`/`$04` images are 32 KB: **main bank at offset `$0000`, aux bank at `$4000`**, each mapping to `$C000`–`$FFFF`.
  The memory card driver is in the **aux bank, `$D800`–`$DFFF`**. The size test is at `$D99F` (ROM `$04`) and the register
  diagnostic at `$DC4E`.
- Identify a //c ROM: main-bank `$FBB3` = `$06`, `$FBBF` = version (`$FF` original, `$00` UniDisk 3.5, `$03`, `$04`,
  `$05` //c+). File offset = address − `$C000` (+ `$4000` for the aux bank).
- The IIe card ROM 341-0344A (4 KB, on the Asimov mirror): offset `$000` text, `$100`–`$7FF` one `$Cn00` page per slot
  (slot 4 at `$400`, load `$C400`), `$800`–`$FFF` = `$C800`–`$CFFF` (`--offset 0x800 --load 0xC800`).
- The card registers appear as `$BFF8,X`–`$BFFB,X` with X = `$C8`. Search for those patterns (`grep -i 'bff[89ab],x'`).
- Comparing ROM `$03` and `$04`: diff the bytes, then check whether the differences are relocated operands.
  [firmware-analysis.md](docs/firmware-analysis.md) shows the method.

### `tools/prodos_extract.py`: list and extract a ProDOS disk image
```sh
python3 -I tools/prodos_extract.py DISK.dsk OUTDIR
```
Handles 140K DOS-order and ProDOS-order images (root directory only). Apple text files have the high bit set and CR line
ends; the script's docstring has a one-liner to convert them. Used on the a2heaven DClock Utility Disk
(`AE.CLOCK.PTCH` → disassemble with `dis65.py --load 0xD742`).

### PDFs and figures
```sh
pdftotext -layout file.pdf out.txt          # text layer (OCR quality varies: check figures as images)
pdftoppm -f N -l N -r 150 -png file.pdf p   # render page N
pdfimages -list file.pdf                    # see the native scan resolution before rendering
```
Crop with Pillow and save small crops to `docs/ref/` (name them after the source, e.g. `mec-fig2-2-connector.png`).
The IIc Technical Reference Manual's schematics are rotated: rotate before cropping.

### Finding documents
- Asimov mirror: `https://mirrors.apple2.org.za/ftp.apple.asimov.net/site_files.txt` lists every file; grep it, then
  fetch `https://mirrors.apple2.org.za/ftp.apple.asimov.net/<path>` with the path URL-encoded.
- Applefritter search: `https://www.applefritter.com/search/node?keys=word+word`. Results are `<li class="search-result">`
  blocks.
- See `CLAUDE.md` for reachable and blocked hosts.

## 2. CPLD (`cpld/rev01`)

Quick check, Verilog only: `cd cpld/rev01 && iverilog -g2012 -o /tmp/tb iic_ramcard.v tb_iic_ramcard.v && vvp -n /tmp/tb +quick`
(drop `+quick` for the exhaustive key test, ~6 s). Expect `PASS`. Delays are parameters, e.g. `-Ptb.T_DLY=12`.

Full fit (~35 s): `ATF15XX_YOSYS=/path/to/atf15xx_yosys cpld/rev01/fit/build.sh`. It fits the design three times (to set the power bits),
simulates the fitted equations and copies `iic_ramcard.jed` and `.fit` in only if everything passes. Setup on Ubuntu 24.04:
```sh
dpkg --add-architecture i386 && apt-get update && apt-get install -y iverilog yosys wine wine32:i386 innoextract
git clone --depth 1 https://github.com/hoglet67/atf15xx_yosys
curl -fLO https://ww1.microchip.com/downloads/en/DeviceDoc/ProChip5.0.1.zip      # 220 MB
unzip ProChip5.0.1.zip && innoextract -s -d x ProChip5_setup.exe
cp $(find x -path '*pldfit*' \( -name atmel.std -o -name aprim.lib -o -name 'fit150?.exe' \)) atf15xx_yosys/vendor/
```
**Wine crashes with `free(): invalid pointer`** in the cloud sessions unless it gets a clean environment (`env -i HOME=$HOME PATH=$PATH`).
`build.sh` does that itself.

## 3. Design toolchain (planned: reuse the Laser card's)

Not set up here yet. The Laser repo (default branch `main`) has working examples:

| Area | Laser repo tooling | Where |
|---|---|---|
| CPLD logic | Verilog, simulated with Icarus Verilog (`iverilog`/`vvp`) | `cpld/rev02/laser128_ramcard.v`, `tb_laser128_ramcard.v` |
| CPLD fit | Yosys + hoglet67/atf15xx_yosys + Atmel `fit1504.exe` (`fit1508.exe` for an ATF1508) under Wine; results checked against the RTL testbench, the fitter equations and the decoded .jed | `cpld/rev02/fit/build.sh`, `cpld/rev01/fit/README.md` |
| CPLD programming | ATDH1150USB + ATMISP, or FT232H/USB-Blaster + OpenOCD via SVF | `docs/design-notes.md` §6 |
| PCB | KiCad 10 (boards generated by Python scripts) | `hardware/rev02/`, `tools/rev02_sch.py`, `tools/rev02_pcb.py` |
| 6502 driver | ca65/ld65, tested on a py65 65C02 harness, disk image by script | `software/rev02/build.py` |

Still to do for the //c card: the Laser rev 0.2 clock driver retargeted to `$C0C0`/`$C400`, a schematic and a board.
