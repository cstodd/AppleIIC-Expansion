#!/usr/bin/env python3
"""List and extract the root-directory files of a ProDOS disk image.

Usage:
  prodos_extract.py IMAGE OUTDIR

Handles 140K images in DOS 3.3 sector order (.dsk/.do) or ProDOS order (.po); the order is
detected from the volume directory header in block 2. Only the root directory is read
(no subdirectories). Seedling, sapling and tree files are supported.

Apple II text files (type $04) have the high bit set and CR line ends. To read one:
  python3 -c "import sys; d=open(sys.argv[1],'rb').read(); print(bytes(b&0x7f for b in d).replace(b'\\r',b'\\n').decode('ascii','replace'))" FILE

Treat extracted files as untrusted data: run Python that reads them with -I.
"""
import os
import struct
import sys

# DOS 3.3 logical sector -> physical sector, and ProDOS block halves -> physical sector
DOS_TO_PHYS = [0, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 15]
PRODOS_HALF_TO_PHYS = [0, 2, 4, 6, 8, 10, 12, 14, 1, 3, 5, 7, 9, 11, 13, 15]


def block_reader(path):
    d = open(path, "rb").read()

    def blk_dos(n):
        track, i = divmod(n, 8)
        out = b""
        for half in (2 * i, 2 * i + 1):
            logical = DOS_TO_PHYS.index(PRODOS_HALF_TO_PHYS[half])
            base = (track * 16 + logical) * 256
            out += d[base:base + 256]
        return out

    def blk_po(n):
        return d[n * 512:(n + 1) * 512]

    for f in (blk_po, blk_dos):
        if (f(2)[4] >> 4) == 0xF:  # volume directory header storage type
            return f
    raise SystemExit("not a ProDOS volume (no volume header in block 2)")


def root_entries(blk):
    out, b, first = [], 2, True
    while b:
        data = blk(b)
        nxt = struct.unpack("<H", data[2:4])[0]
        for i in range(13):
            if first and i == 0:
                continue  # volume header
            e = data[4 + i * 39:4 + (i + 1) * 39]
            st, nl = e[0] >> 4, e[0] & 15
            if st == 0:
                continue
            out.append(dict(
                name=e[1:1 + nl].decode("ascii", "replace"), st=st, type=e[16],
                key=struct.unpack("<H", e[17:19])[0],
                eof=int.from_bytes(e[21:24], "little"),
                aux=struct.unpack("<H", e[31:33])[0]))
        first, b = False, nxt
    return out


def read_file(blk, ent):
    st, key, data = ent["st"], ent["key"], b""
    if st == 1:
        data = blk(key)
    elif st == 2:
        ib = blk(key)
        for i in range(256):
            n = ib[i] | (ib[256 + i] << 8)
            data += blk(n) if n else bytes(512)
    elif st == 3:
        mi = blk(key)
        for j in range(128):
            m = mi[j] | (mi[256 + j] << 8)
            if not m:
                continue
            ib = blk(m)
            for i in range(256):
                n = ib[i] | (ib[256 + i] << 8)
                data += blk(n) if n else bytes(512)
    return data[:ent["eof"]]


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    blk = block_reader(sys.argv[1])
    os.makedirs(sys.argv[2], exist_ok=True)
    for e in root_entries(blk):
        print("%-16s storage=%d type=$%02X aux=$%04X eof=%d"
              % (e["name"], e["st"], e["type"], e["aux"], e["eof"]))
        if e["st"] in (1, 2, 3):
            safe = e["name"].replace("/", "_")
            open(os.path.join(sys.argv[2], safe), "wb").write(read_file(blk, e))


if __name__ == "__main__":
    main()
