#!/usr/bin/env python3
"""Tests for the //c clock software. Needs py65; the last part also needs iverilog.
Emulates the CPU, the card and enough ProDOS to run the built binaries, then replays the recorded bus cycles into the
CPLD Verilog, so the software and the logic are checked against each other and not just against the Python model."""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); B = os.path.join(HERE, 'build'); CPLD = os.path.join(HERE, '..', '..', 'cpld', 'rev01')
import harness as H
from harness import Machine
fails = 0
def ck(ok, what):
    global fails
    fails += not ok
    if not ok or '-v' in sys.argv: print(' %s %s' % ('ok  ' if ok else 'FAIL', what))

rd = lambda n: open(os.path.join(B, n), 'rb').read()
drv, SYS, SET = rd('clkdrv.bin'), rd('CLOCK.SYSTEM'), rd('CLOCK.SET')
info = {l.split(' = ')[0]: int(l.split(' = ')[1]) for l in open(os.path.join(B, 'drvinfo.inc'))}

def patched(slot):
    d = bytearray(drv); k = slot + info['KEYREV_OFS']; o = info['KEYOP_OFS']; d[o:o + 2] = bytes([k & 255, k >> 8]); return bytes(d)
def install(M, slot=H.SLOT):
    M.mem.lc1[slot - 0xD000:slot - 0xD000 + len(drv)] = patched(slot)
    M.mem.main[0xBF06:0xBF09] = bytes([0x4C, slot & 255, slot >> 8])
def load(M, data, a): M.mem.main[a:a + len(data)] = data
def snap(M): return bytes(M.card.ram), M.card.addr
def idle(M): return not (M.card.rtc_mode or M.card.cs or M.rtc.selected or M.card.contention)
def run_system(M): load(M, SYS, 0x2000); M.run(0x2000, stop=0x2000)

# ---- driver
ck(len(drv) <= 125, 'driver fits the ProDOS clock slot (%d bytes)' % len(drv))
SCRATCH = set(range(0x3B, 0x3E)) | set(range(0x100, 0x208)) | set(range(0xBF90, 0xBF94))
for t, addr in [((2026, 11, 15, 21, 47, 33), 0x3ABCD), ((2027, 1, 2, 7, 9, 5), 0xFFFFC), ((2099, 12, 31, 23, 59, 59), 0x7FFFF),
                ((2030, 8, 1, 0, 0, 0), 0x00000), ((2031, 10, 9, 12, 30, 0), 0x80000), ((2040, 9, 30, 13, 1, 2), 0xABCFF)]:
    M = Machine(t, seed=addr); install(M); M.card.addr = addr           # registers still off, as after a reset
    ram, main = bytes(M.card.ram), bytes(M.mem.main)
    cyc, ninst, off = M.clock_call()
    want = (t[0] % 100,) + t[1:5]
    ck(M.date() == want, '%s at pointer $%05X -> %s, %d cycles' % (t, addr, M.date(), cyc))
    ck(bytes(M.card.ram) == ram and M.card.addr >> 8 == addr >> 8 and idle(M), 'RAM disk, pointer mid/high and clock port left as found')
    ck(off == 0, 'interrupts never disabled')
    ck(not [a for a in range(65536) if a not in SCRATCH and M.mem.main[a] != main[a]], 'main memory untouched outside the scratch areas')
# an interrupt at every instruction boundary; and a /RESET at every one, after which the next call must work
for n in range(ninst):
    M = Machine(seed=5); install(M); ram = bytes(M.card.ram)
    M.clock_call(irq_at=n)
    ck(M.date() == (26, 11, 15, 21, 47) and bytes(M.card.ram) == ram, 'interrupt at instruction %d' % n)
for n in range(0, ninst, 7):
    M = Machine(seed=6); install(M)
    try: M.clock_call(limit=n + 1)
    except RuntimeError: pass
    M.card.reset(); M.mpu.sp = 0xF0; M.mem.main[0xBF90:0xBF94] = bytes(4); M.clock_call()
    ck(M.date() == (26, 11, 15, 21, 47) and idle(M), 'reset at instruction %d, next call reads the time' % n)

# ---- CLOCK.SYSTEM
M = Machine(seed=11); s0 = snap(M); run_system(M)
ck('INSTALLED' in M.out and 'NOT' not in M.out and M.loaded == 0x2000, 'installs and chains to BASIC.SYSTEM: %r' % M.out.strip())
ck(bytes(M.mem.lc1[0x742:0x742 + len(drv)]) == patched(H.SLOT) and M.mem.main[0xBF06] == 0x4C and M.mem.main[0xBF98] & 1, 'driver, vector and clock bit in place')
ck(snap(M) == s0 and idle(M), 'RAM disk and pointer unchanged by the probe')
M.clock_call(); ck(M.date() == (26, 11, 15, 21, 47), 'clock call after installing')
ck(all(0xC080 <= a <= 0xC08F for a in M.mem.other_io), 'touches no other soft switches: %s' % sorted(map(hex, M.mem.other_io)))
M = Machine(seed=12); M.mem.main[0xBF98] |= 1; run_system(M)
ck('ALREADY' in M.out and M.mem.main[0xBF06] == 0x60 and M.loaded, 'stands aside for another clock')
for kw, what in (({'has_rtc': False}, 'memory card without this clock'), ({'present': False}, 'no card (floating bus)')):
    M = Machine(seed=13, **kw); s0 = snap(M); run_system(M)
    ck('NOT FOUND' in M.out and M.mem.main[0xBF06] == 0x60 and M.loaded and snap(M) == s0, what + ': NOT FOUND, nothing changed')

# ---- CLOCK.SET
M = Machine(seed=14); install(M); load(M, SET, 0x6000); s0 = snap(M); P = M.mem.main; R = M.rtc.regs
R[0x0F], R[0x11], R[0x12] = 0x88, 0xF6, 0xC0; before = list(R)
P[0x300:0x30A] = bytes([0] * 9 + [1]); M.run(0x6000)
ck(P[0x307] == 0 and list(P[0x310:0x323]) == before[:0x13] and R == before and snap(M) == s0, 'read mode copies 00h-12h and writes nothing')
P[0x300:0x30A] = bytes([28, 10, 9, 13, 7, 0, 2, 0, 1, 0]); M.run(0x6000)
ck(P[0x307] == 0 and R[:7] == [0, 7, 0x13, 2, 9, 0x10, 0x28] and R[0x0F] == 0 and R[0x13] == 1, 'set mode writes the time, 0Fh and 13h')
ck(snap(M) == s0 and idle(M), 'RAM disk and pointer unchanged')
M.clock_call(); ck(M.date() == (28, 10, 9, 13, 7), 'driver reads the new time')
for mode in (0, 1):
    M = Machine(seed=15, has_rtc=False); load(M, SET, 0x6000); s0 = snap(M); M.mem.main[0x309] = mode; M.run(0x6000)
    ck(M.mem.main[0x307] == 0xFF and snap(M) == s0, 'no clock, mode %d: $FF, nothing changed' % mode)
print('emulation: driver %d bytes, %d cycles per call, %d instruction boundaries interrupted' % (len(drv), cyc, ninst))

# ---- replay into the CPLD logic: install, clock call, set the clock, clock call, with the RAM page checked at the end
M = Machine(seed=21); M.card.addr = 0x7FE5A; M.mem.trace = T = []
def cpu(op, a, v=0):
    if op == 'W': M.mem[a] = v
    else: M.mem[a]
def pointer(p):
    for r, v in enumerate((p & 255, p >> 8 & 255, p >> 16)): cpu('W', 0xC0C0 + r, v)
page = bytes(M.card.ram[0x7FE00:0x7FF00])
cpu('R', 0xC400); pointer(0x7FE00)                                     # give the simulated SRAM the same page
for b in page: cpu('W', 0xC0C3, b)
pointer(0x7FE5A)
run_system(M); M.clock_call(); d1 = M.date()
M.mem.lc_read = M.mem.lc_write = False
load(M, SET, 0x6000); M.mem.main[0x300:0x30A] = bytes([31, 2, 28, 6, 5, 4, 6, 0, 0, 0]); M.run(0x6000)
M.clock_call(); ck(d1 == (26, 11, 15, 21, 47) and M.date() == (31, 2, 28, 6, 5), 'traced run: %s then %s' % (d1, M.date()))
pointer(0x7FE00)
for b in page: cpu('R', 0xC0C3)
ck(bytes(M.card.ram[0x7FE00:0x7FF00]) == page, 'traced run leaves the RAM page intact')
fitted = os.path.join(CPLD, 'fit', 'out', 'low', 'fitted.v')
with tempfile.TemporaryDirectory() as tmp:
    tf = os.path.join(tmp, 'trace.txt')
    open(tf, 'w').write(''.join('%d %04x %s\n' % (o == 'W', a, 'zz' if v is None else '%02x' % v) for o, a, v in T))
    for name, src in (('Verilog', os.path.join(CPLD, 'iic_ramcard.v')), ('fitted equations', fitted)):
        if not os.path.exists(src): print('replay, %s: skipped (run cpld/rev01/fit/build.sh first)' % name); continue
        vvp = os.path.join(tmp, 'tb.vvp')
        subprocess.check_call(['iverilog', '-g2012', '-o', vvp, src, os.path.join(CPLD, 'tb_iic_ramcard.v')])
        out = subprocess.run(['vvp', '-n', vvp, '+trace=' + tf], capture_output=True, text=True).stdout
        ok = '\nPASS' in out; ck(ok, 'replay into the CPLD %s\n%s' % (name, '' if ok else out[-1500:]))
        print('replay, %s: %s' % (name, [l for l in out.split('\n') if l.startswith('trace')][-1]))
print('ALL PASS' if not fails else '%d FAILED' % fails)
sys.exit(bool(fails))
