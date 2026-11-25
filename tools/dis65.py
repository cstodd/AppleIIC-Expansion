#!/usr/bin/env python3
"""Disassemble part of a 6502/65C02 binary (ROM image) with py65.

Usage:
  dis65.py FILE --offset 0x4000 --load 0xC000 --start 0xD800 --end 0xE000 [--nmos]

  --offset  where the bank starts in FILE (e.g. 0x4000 for the //c aux ROM bank)
  --load    the address that offset maps to (e.g. 0xC000)
  --start / --end  address range to disassemble (end exclusive)
  --nmos    use the NMOS 6502 opcode table instead of 65C02

Needs py65 (pip install py65). Output: "ADDR  BYTES  INSTRUCTION" per line.
Data areas disassemble as garbage; read around them.
"""
import argparse
import sys

from py65.disassembler import Disassembler


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("file")
    ap.add_argument("--offset", type=lambda x: int(x, 0), default=0)
    ap.add_argument("--load", type=lambda x: int(x, 0), required=True)
    ap.add_argument("--start", type=lambda x: int(x, 0), required=True)
    ap.add_argument("--end", type=lambda x: int(x, 0), required=True)
    ap.add_argument("--nmos", action="store_true")
    a = ap.parse_args()

    if a.nmos:
        from py65.devices.mpu6502 import MPU
    else:
        from py65.devices.mpu65c02 import MPU

    data = open(a.file, "rb").read()[a.offset:]
    data = data[: 0x10000 - a.load]
    mpu = MPU()
    mpu.memory[a.load:a.load + len(data)] = list(data)
    d = Disassembler(mpu)

    pc = a.start
    end = min(a.end, a.load + len(data), 0xFFFD)
    out = sys.stdout
    while pc < end:
        n, txt = d.instruction_at(pc)
        raw = " ".join("%02X" % mpu.memory[pc + i] for i in range(n))
        out.write("%04X  %-9s %s\n" % (pc, raw, txt))
        pc += n


if __name__ == "__main__":
    main()
