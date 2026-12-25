#!/usr/bin/env python3
"""Merge fits that differ only in macrocell power bits: everything reduced power except named pins.

The fitter's per-pin MC_power list can't name internal macrocells, so build.sh makes three fits of the same design:
  full.jed (all full power), low.jed (MC_power on) and keep.jed (reduced power for ONLY the pins to keep fast).
The fuses where keep differs from full are those pins' power bits; they go back to full power in low.jed.
Usage: lowpower.py full.jed low.jed keep.jed NPINS > out.jed"""
import re, sys

def load(p):
    t = open(p, 'rb').read().decode('latin1')
    n = int(re.search(r'QF(\d+)', t)[1])
    f = [int(re.search(r'\*\s*F([01])', t)[1])] * n
    for m in re.finditer(r'L(\d+)\s+([01\s]+)', t):
        b = re.sub(r'\s', '', m[2]); f[int(m[1]):int(m[1]) + len(b)] = map(int, b)
    assert int(re.search(r'\*\s*C([0-9A-Fa-f]{4})', t)[1], 16) == csum(f), p + ': bad checksum'
    return t, f
def csum(f): return sum(b << (i % 8) for i, b in enumerate(f)) & 0xFFFF

(_, full), (text, low), (_, keep) = map(load, sys.argv[1:4])
power = {i for i in range(len(full)) if full[i] != low[i]}
fast = {i for i in range(len(full)) if full[i] != keep[i]}
assert len(power) == 128 and all(low[i] == 1 for i in power), 'fits differ in more than the 128 power bits'
assert fast <= power and len(fast) == int(sys.argv[4]), 'unexpected power bits for the fast pins'

out = list(low)
for i in fast: out[i] = full[i]
def rewrite(m):
    pos, r = int(m[2]), []
    for c in m[3]:
        if c in '01': c = str(out[pos]); pos += 1
        r.append(c)
    return m[1] + m[2] + ''.join(r)
text = re.sub(r'(L)(\d+)(\s+[01\s]+)', rewrite, text)
text = re.sub(r'(\*\s*C)[0-9A-Fa-f]{4}', lambda m: m[1] + '%04X' % csum(out), text)
sys.stdout.buffer.write(text.encode('latin1'))
print('%d macrocells at full power, %d reduced; checksum %04X' % (len(fast), 128 - len(fast), csum(out)), file=sys.stderr)
