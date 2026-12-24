"""Write the recorded demonstrations (DATA_BE/JETRADIO/PLAYDEMO.AFS) as assets/demos.json.

    python tools/demos.py [--game build/xbla] [--out assets]

Each member is a table of up to four pointers (at 0x8CFE0000) to input streams. A stream is a header of
eight words (the skater, 16 for the chosen one, the speed, the start position x y z, the angles x y z, of which y is the heading) and, from byte 0x24 on,
records of four bytes: byte 0 the strength of the stick, byte 1 its angle (256 per turn), byte 2 the buttons and byte 3 the number
of extra frames the record is held (bit 7 ends the demo). Frames are 60 a second.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import source


def read_stream(data, offset):
    scene, speed, x, y, z, pitch, heading, roll = source.unpack_from("If3f3i", data, offset)
    records = []
    q = offset + 0x20
    while q + 4 <= len(data):
        strength, angle, buttons, wait = source.unpack_from("I", data, q)[0].to_bytes(4, "big")
        records.append([wait & 0x7F, buttons, angle, strength])
        if wait & 0x80:
            break
        q += 4
    return {"scene": scene, "start": [float("%.9g" % v) for v in (x, y, z)], "heading": heading, "tilt": [pitch, roll], "speed": round(speed, 6),
            "records": records}


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    out = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    arc = afs.Archive(os.path.join(source.folder(game), "PLAYDEMO.AFS"))
    demos = []
    for i in range(len(arc)):
        data = arc.read(i)
        first = source.unpack_from("I", data, 0)[0]
        base = first & 0xFFFF0000
        offset = first - base
        if not first or offset + 0x30 > len(data) or base != 0x8CFE0000:
            continue
        demo = read_stream(data, offset)
        demo["member"] = i
        demo["frames"] = sum(1 + r[0] for r in demo["records"])
        demos.append(demo)
    with open(os.path.join(out, "demos.json"), "w") as f:
        json.dump({"demos": demos}, f)
    print("%d demos, frames %s" % (len(demos), [d["frames"] for d in demos]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
