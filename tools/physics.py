"""Read the movement parameters of the skaters from the executable of the PC release.

    python tools/physics.py PC_DIR [--out DIR]

Writes <out>/physics.json. The parameters are blocks of dwords in the data of jetsetradio.exe (little endian):

    0x904F18  the block every skater shares (0x100 bytes): speed thresholds of the skids, the slide and bounce
              angles of the walls, the angles of the take-off turn
    0x905018  the block of one character (0x280 bytes), the pointers to the 16 are at 0x907818: top speeds, the
              pull of the stick, the turn, the height and the frames of the jump, the air control, the shapes the
              wall tests use

    0x90855C  the names of the tricks: grinds with the far side, grinds, jumps, the wall, the hop and the turn, a list by
              language each, and what they bring by how many there have been (0x9082D0) and at the end (0x908320)

Every block is stored twice, as the signed integers and as the floats of the same dwords, since the code reads the same
place either way. The code that uses them is the player code, 0x004C0000 to 0x004F0000.
"""
import json
import os
import struct
import sys

SHARED = 0x904F18
SHARED_SIZE = 0x100
TABLE = 0x907818
BLOCK_SIZE = 0x280
CHARACTERS = 16
NAMES = {"far": (0x90855C, 15), "grind": (0x908574, 15), "jump": (0x90858C, 30), "wall": (0x9085A4, 1), "hop": (0x9085BC, 1), "turn": (0x9085D4, 1)}
ENGLISH = 1
POINTS, BONUS = (0x9082D0, 20), (0x908320, 16)


def read(pc):
    d = open(os.path.join(pc, "jetsetradio.exe"), "rb").read()
    pe = struct.unpack_from("<I", d, 0x3C)[0]
    n = struct.unpack_from("<H", d, pe + 6)[0]
    opt = struct.unpack_from("<H", d, pe + 20)[0]
    base = struct.unpack_from("<I", d, pe + 24 + 28)[0]
    secs = []
    for i in range(n):
        o = pe + 24 + opt + 40 * i
        vs, va, rs, rp = struct.unpack_from("<IIII", d, o + 8)
        secs.append((va, vs, rp))

    def rd(addr, k):
        for va, vs, rp in secs:
            if base + va <= addr < base + va + vs:
                o = rp + addr - base - va
                return d[o:o + k]
        raise ValueError(hex(addr))

    def block(addr, size):
        raw = rd(addr, size)
        count = size // 4
        return {"i": list(struct.unpack("<%di" % count, raw)), "f": list(struct.unpack("<%df" % count, raw))}

    characters = []
    for i in range(CHARACTERS):
        p = struct.unpack("<I", rd(TABLE + 4 * i, 4))[0]
        characters.append(block(p, BLOCK_SIZE))
    def names(table, count):
        rows = struct.unpack("<%dI" % count, rd(struct.unpack("<I", rd(table + 4 * ENGLISH, 4))[0], 4 * count))
        return [rd(at, 40).split(b"\0")[0].decode("ascii") for at in rows]

    numbers = lambda table, count: list(struct.unpack("<%di" % count, rd(table, 4 * count)))
    tricks = {"names": {kind: names(*at) for kind, at in NAMES.items()}, "points": numbers(*POINTS), "bonus": numbers(*BONUS)}
    return {"tricks": tricks, "shared": block(SHARED, SHARED_SIZE), "characters": characters}


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    out = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    info = read(argv[0])
    with open(os.path.join(out, "physics.json"), "w") as f:
        json.dump(info, f)
    print("%d characters" % len(info["characters"]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
