#!/bin/bash
# Fit iic_ramcard.v for the ATF1508AS (TQFP-100) and check the result -> iic_ramcard.jed, iic_ramcard.fit
# Needs yosys, iverilog, python3, 32-bit wine, and github.com/hoglet67/atf15xx_yosys with fit1508.exe, aprim.lib and
# atmel.std in its vendor/ (from Microchip's ProChip5.0.1.zip). See ../../../building.md.
#   ATF15XX_YOSYS=/path/to/atf15xx_yosys ./build.sh
set -e
: "${ATF15XX_YOSYS:?set ATF15XX_YOSYS to your atf15xx_yosys checkout}"
HERE=$(cd "$(dirname "$0")" && pwd); OUT=$HERE/out; TB=$HERE/../tb_iic_ramcard.v
# macrocells that must be fast (write timing); all others run at reduced power
FAST="ph0_dly_o we0_n we1_n $(seq -f 'ma_%g' 0 19 | tr '\n' ' ')"
# a clean environment: some session variables crash wine
clean() { env -i HOME="$HOME" PATH="$PATH" WINEDEBUG=-all "$@"; }
sim() { iverilog -g2012 -o "$1.vvp" "$2" "$TB"; vvp -n "$1.vvp" > "$1.log"; tail -4 "$1.log" | sed "s/^/[$1] /"; grep -q '^PASS' "$1.log"; }

rm -rf "$OUT"; mkdir -p "$OUT"; cd "$OUT"
sim rtl "$HERE/../iic_ramcard.v"
fit() {  # name, MC_power options
    mkdir "$1"; cat "$HERE/pins.txt" "$HERE/../iic_ramcard.v" > "$1/iic_ramcard.v"
    ( cd "$1"; shift
      clean "$ATF15XX_YOSYS/run_yosys.sh" iic_ramcard > yosys.log 2>&1
      clean "$ATF15XX_YOSYS/run_fitter.sh" -d ATF1508AS -p TQFP100 -s 10 iic_ramcard -preassign keep \
          -strategy JTAG on -strategy pd1 off -strategy pd2 off -strategy TDI_pullup on -strategy TMS_pullup on \
          "$@" > fitter.log 2>&1
      grep -q 'TQFP100 fits; JTAG ON; Secure OFF' iic_ramcard.fit )
    python3 "$HERE/fit2v.py" "$1/iic_ramcard.fit" > "$1/fitted.v"
}
fit full
fit low  -strategy MC_power on
fit keep -strategy MC_power = $FAST
cmp full/fitted.v low/fitted.v; cmp full/fitted.v keep/fitted.v      # same logic, only the power bits differ
sim fitted low/fitted.v
python3 "$HERE/lowpower.py" full/iic_ramcard.jed low/iic_ramcard.jed keep/iic_ramcard.jed $(echo $FAST | wc -w) > iic_ramcard.jed
grep '^Total' low/iic_ramcard.fit
cp iic_ramcard.jed "$HERE/"; cp low/iic_ramcard.fit "$HERE/"
echo "OK: $HERE/iic_ramcard.jed"
