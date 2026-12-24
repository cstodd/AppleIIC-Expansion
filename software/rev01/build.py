#!/usr/bin/env python3
"""Assemble the //c clock software (needs ca65/ld65) into dist/, with a ProDOS data disk, IICCLOCK.po.

With PRODOS_DSK=/path/to/ProDOS_2_4.dsk (the Laser repo has one in software/prodos/) it also writes a bootable disk,
dist/IICCLOCK.boot.po, which is git-ignored because it contains ProDOS."""
import os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)); B = os.path.join(HERE, 'build'); DIST = os.path.join(HERE, 'dist')
sys.path.insert(0, os.path.join(HERE, '..'))
import mkdisk, prodisk

STARTUP = '''10 PRINT : PRINT "APPLE IIC MEMORY + CLOCK CARD"
20 PRINT : PRINT "  RUN SET.CLOCK   SHOW OR SET THE CLOCK"
30 PRINT : PRINT "RAM TEST: CALL -151, THEN C40AG"
40 PRINT : END
'''

def asm(src, out, seg, start, size):
    p = lambda ext: os.path.join(B, out + ext)
    open(p('.cfg'), 'w').write('MEMORY { M: start = $%04X, size = $%04X, fill = no; }\n'
                               'SEGMENTS { %s: load = M, type = rw; }\n' % (start, size, seg))
    subprocess.check_call(['ca65', '-l', p('.lst'), '-o', p('.o'), src], cwd=HERE)
    subprocess.check_call(['ld65', '-C', p('.cfg'), '-Ln', p('.lbl'), '-o', p(''), p('.o')])
    return open(p(''), 'rb').read()

def main():
    os.makedirs(B, exist_ok=True); os.makedirs(DIST, exist_ok=True)
    drv = asm('clkdrv.s', 'clkdrv.bin', 'DRV', 0xD742, 125)
    lbl = {l.split()[2].lstrip('.'): int(l.split()[1], 16) for l in open(os.path.join(B, 'clkdrv.bin.lbl'))}
    open(os.path.join(B, 'drvinfo.inc'), 'w').write('DRV_LEN = %d\nKEYOP_OFS = %d\nKEYREV_OFS = %d\n'
                                                    % (len(drv), lbl['KEYOP_OFS'], lbl['KEYREV_OFS']))
    clk = asm('clocksys.s', 'CLOCK.SYSTEM', 'SYS', 0x2000, 0x1000)
    cset = asm('clockset.s', 'CLOCK.SET', 'BIN', 0x6000, 0x1000)
    bas = prodisk.tokenize(open(os.path.join(HERE, 'basic', 'SET.CLOCK.bas')).read())
    sysf = [('CLOCK.SYSTEM', 0xFF, 0x2000, clk)]
    rest = [('CLOCK.SET', 0x06, 0x6000, cset), ('SET.CLOCK', 0xFC, 0x0801, bas)]
    for n, t, a, d in sysf + rest[:1]: open(os.path.join(DIST, n), 'wb').write(d)
    img = mkdisk.build_image('IICCLOCK', sysf + rest)
    back = mkdisk.read_image(img)
    for n, t, a, d in sysf + rest: assert back[n] == (t, a, d), n
    open(os.path.join(DIST, 'IICCLOCK.po'), 'wb').write(img)
    if prodisk.PRODOS_DSK:
        open(os.path.join(DIST, 'IICCLOCK.boot.po'), 'wb').write(
            prodisk.boot_image('IICCLOCK', rest, startup=STARTUP, sys_first=sysf))
    print('clock driver %d bytes (ProDOS slot: 125), CLOCK.SYSTEM %d, CLOCK.SET %d' % (len(drv), len(clk), len(cset)))

if __name__ == '__main__': main()
