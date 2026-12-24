"""65C02 emulation (py65) of a //c with the memory + clock card: enough machine and ProDOS to run the real binaries.

The card model mirrors cpld/rev01/iic_ramcard.v. Machine.trace, when set to a list, records every bus cycle the CPU
makes, so cpld/rev01/tb_iic_ramcard.v can replay it into the real CPLD logic (test.py does that).
(ProDOS and DS3234 models adapted from the Laser card's harness.)"""
import random
from py65.devices.mpu65c02 import MPU

KEY = [0x8E, 0x27, 0xD1, 0x5B, 0x3F, 0xC4, 0x72, 0xA9]
SLOT, SENTINEL = 0xD742, 0xFFF0
bcd = lambda v: ((v // 10) << 4) | (v % 10)

class DS3234:
    """SPI mode 3, one clock per call. BCD time in registers 00h-06h."""
    def __init__(self, y, mo, d, h, mi, s, dow=1):
        self.regs = [bcd(s), bcd(mi), bcd(h), dow, bcd(d), bcd(mo), bcd(y % 100)] + [0] * 0x19
        self.selected, self.clocks = False, 0
    def select(self, on):
        if on and not self.selected: self.nbit, self.sh, self.addr, self.rmode, self.dout = 0, 0, None, False, None
        if not on: self.dout = None
        self.selected = on
    def clock(self, din):
        self.clocks += 1
        if self.addr is not None and self.rmode: self.dout = (self.regs[self.addr & 31] >> (7 - self.nbit)) & 1
        else: self.sh = ((self.sh << 1) | din) & 0xFF
        self.nbit += 1
        if self.nbit == 8:
            self.nbit = 0
            if self.addr is None: self.addr, self.rmode = self.sh & 0x7F, not self.sh & 0x80
            else:
                if not self.rmode: self.regs[self.addr & 31] = self.sh
                self.addr += 1
        return self.dout

class Card:
    def __init__(self, rtc, present=True, has_rtc=True):
        self.ram = bytearray(random.randbytes(1 << 20))
        self.rtc, self.present, self.has_rtc = rtc, present, has_rtc
        self.addr = random.getrandbits(20); self.contention = 0
        self.reset()
    def reset(self):                                    # /RESET: registers off, clock port locked, pointer kept
        self.on = self.rtc_mode = False
        self.matched = self.cs = self.oe = self.mosi = 0; self.rtc.select(False)
    def bump(self): self.addr = (self.addr + 1) & 0xFFFFF
    def read(self, r):
        """None = the card doesn't drive the bus."""
        if not (self.present and self.on): return None
        if r < 3: return [self.addr & 255, self.addr >> 8 & 255, 0xF0 | self.addr >> 16][r]
        v = self.ram[self.addr]
        if self.rtc_mode:
            dio = 0                                     # board pull-down
            if self.cs:
                dout = self.rtc.clock(self.mosi if self.oe else 0)
                if self.oe and dout is not None: self.contention += 1
                dio = self.mosi if self.oe else (dout or 0)
            v = 0xB4 | self.cs << 1 | dio
        self.bump(); return v
    def write(self, r, v):
        if not (self.present and self.on): return
        if r == 0: self.addr = self.addr & 0xFFF00 | v
        elif r == 1: self.addr = self.addr & 0xF00FF | v << 8
        elif r == 2: self.addr = self.addr & 0x0FFFF | (v & 15) << 16
        else:
            if self.rtc_mode:
                if v & 0x80: self.rtc_mode, self.cs, self.oe = False, 0, 0
                elif v & 0x40: self.cs, self.oe = v & 1, v >> 1 & 1
                else: self.mosi = v & 1
                self.rtc.select(bool(self.cs))
            else:
                self.ram[self.addr] = v
                if self.has_rtc and v == KEY[self.matched]:
                    self.rtc_mode = self.matched == 7; self.matched = (self.matched + 1) & 7
                else: self.matched = int(v == KEY[0])
            self.bump()

class IIc:
    """Main memory, language card, soft switches the software uses, and the card. ROM reads as RTS."""
    def __init__(self, card):
        self.main, self.lc1, self.lc2, self.lchi = bytearray(65536), bytearray(4096), bytearray(4096), bytearray(8192)
        self.lc_read, self.lc_write, self.bank1, self.pre = False, False, True, 0
        self.card, self.trace, self.other_io = card, None, set()
    def __len__(self): return 65536
    def _io(self, a, v=None):
        if 0xC0C0 <= a <= 0xC0CF:
            if v is not None: return self.card.write(a & 3, v)
            r = self.card.read(a & 3); self.driven = r is not None
            return random.getrandbits(8) if r is None else r          # nobody drives: floating bus
        if a >> 8 == 0xC4: self.card.on = True; return 0x60
        if 0xC080 <= a <= 0xC08F:
            self.bank1, self.lc_read = bool(a & 8), a & 3 in (0, 3)
            self.pre = self.pre + 1 if a & 1 and v is None else 0
            self.lc_write = bool(a & 1) and (self.lc_write or self.pre >= 2)
            return 0
        self.other_io.add(a); return 0
    def __getitem__(self, a):
        self.driven = False
        if a < 0xC000: v = self.main[a]
        elif a < 0xD000: v = self._io(a)
        elif not self.lc_read: v = 0x60
        elif a < 0xE000: v = (self.lc1 if self.bank1 else self.lc2)[a - 0xD000]
        else: v = self.lchi[a - 0xE000]
        if self.trace is not None: self.trace.append(('R', a, v if self.driven else None))
        return v
    def __setitem__(self, a, v):
        if self.trace is not None: self.trace.append(('W', a, v))
        if a < 0xC000: self.main[a] = v
        elif a < 0xD000: self._io(a, v)
        elif self.lc_write:
            if a < 0xE000: (self.lc1 if self.bank1 else self.lc2)[a - 0xD000] = v
            else: self.lchi[a - 0xE000] = v

class Machine:
    def __init__(self, t=(2026, 11, 15, 21, 47, 33), seed=1, **kw):
        random.seed(seed)
        self.rtc = DS3234(*t); self.card = Card(self.rtc, **kw); self.mem = IIc(self.card)
        self.mpu = MPU(memory=self.mem); self.mpu.sp = 0xF0
        self.out, self.loaded, self.quit = '', None, False
        g = self.mem.main
        g[0xBF00] = 0x4C; g[0xBF06:0xBF09] = bytes([0x60, SLOT & 255, SLOT >> 8]); g[0xBF98] = 0xB2
    def _pull(self):
        m, s = self.mem.main, self.mpu.sp
        self.mpu.sp = (s + 2) & 255
        return m[0x100 + (s + 1 & 255)] | m[0x100 + (s + 2 & 255)] << 8
    def _mli(self):
        m, mpu = self.mem.main, self.mpu
        ret = self._pull(); cmd, p = m[ret + 1], m[ret + 2] | m[ret + 3] << 8
        if cmd == 0xC8:
            n = m[p + 1] | m[p + 2] << 8
            assert m[n + 1:n + 1 + m[n]] == b'BASIC.SYSTEM'; m[p + 5] = 1
        elif cmd == 0xCA: self.loaded = m[p + 2] | m[p + 3] << 8; m[self.loaded:self.loaded + 300] = bytes([0xEA] * 300)
        elif cmd == 0x65: self.quit = True
        mpu.pc, mpu.a, mpu.p = ret + 4, 0, mpu.p & ~1 | 2
    def run(self, pc, stop=None, irq_at=None, limit=2_000_000):
        """JSR pc and run until it returns (or reaches `stop` again). irq_at = n: take an interrupt after n instructions.
        Returns (cycles, instructions, longest interrupts-off run in cycles)."""
        mpu, m = self.mpu, self.mem
        for b in (SENTINEL - 1 >> 8, SENTINEL - 1 & 255): m.main[0x100 + mpu.sp] = b; mpu.sp = mpu.sp - 1 & 255
        mpu.pc, mpu.p = pc, mpu.p & ~4
        c0, off, worst = mpu.processorCycles, 0, 0
        for n in range(limit):
            if mpu.pc == SENTINEL or (n and mpu.pc == stop): return mpu.processorCycles - c0, n, worst
            if mpu.pc == 0xFDED: self.out += chr(mpu.a & 127); mpu.pc = self._pull() + 1; continue
            if mpu.pc == 0xBF00: self._mli(); continue
            if n == irq_at and not mpu.p & 4:       # a handler that uses A, X, Y, the stack and I/O, not the card
                sv = mpu.a, mpu.x, mpu.y, mpu.p, mpu.sp, mpu.pc
                for k in range(6): m[0x100 + (mpu.sp - k & 255)] = 0xEE
                m[0xC019]; m[0xC0A9]; m[0xC0B9]
                mpu.a, mpu.x, mpu.y, mpu.p, mpu.sp, mpu.pc = sv
            c, k = mpu.processorCycles, len(m.trace) if m.trace is not None else 0
            mpu.step(); c = mpu.processorCycles - c
            if m.trace is not None:                 # cycles py65 doesn't put on the bus: pad so timing stays real
                m.trace += [('R', 0xFFFF, None)] * max(0, c - (len(m.trace) - k))
            off = off + c if mpu.p & 4 else 0; worst = max(worst, off)
        raise RuntimeError('runaway at $%04X' % mpu.pc)
    def clock_call(self, **kw):
        m = self.mem; m.lc_read = m.lc_write = m.bank1 = True     # as the MLI leaves the language card
        return self.run(0xBF06, **kw)
    def date(self):
        d, t = self.mem.main[0xBF90] | self.mem.main[0xBF91] << 8, self.mem.main[0xBF92:0xBF94]
        return d >> 9, d >> 5 & 15, d & 31, t[1], t[0]
