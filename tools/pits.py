"""Export the pits of the stages: where a skater in the air is lost, and where it comes back.

    python tools/pits.py [--exe DIR] [--out DIR]

The executable has the boxes of the districts of the second stage, no other stage has any. pits.json: by stage and district
`{"boxes": [[plane, …], …], "drift": [3], "place": [3], "turn"}`, a plane is a point and the way in.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import program

# stage: district: the 0-ended list of its boxes, and what happens to who falls in (FUN_00445010)
PITS = {2: {0: (0x835898, 0x834924), 1: (0x8358E0, 0x8358BC), 3: (0x83590C, 0x8358E8)}}


def floats(image, at, count):
    return [round(v, 5) for v in struct.unpack("<%df" % count, struct.pack("<%di" % count, *image.i32(at, count)))]


def district(image, table, back):
    boxes = []
    while image.i32(table)[0]:
        at = image.i32(table)[0]
        boxes.append([floats(image, at + 12 * n, 3) + floats(image, at + 72 + 12 * n, 3) for n in range(6)])
        table += 4
    return {"boxes": boxes, "drift": floats(image, back, 3), "place": floats(image, back + 12, 3), "turn": image.i32(back + 28)[0]}


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    out_dir = option("--out", "assets")
    image = program.Program(os.path.join(option("--exe", "build/exe"), "jetsetradio.exe"))
    listing = {stage: {number: district(image, *at) for number, at in districts.items()} for stage, districts in PITS.items()}
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "pits.json"), "w") as f:
        json.dump(listing, f, separators=(",", ":"))
    print("%d pits" % sum(len(d["boxes"]) for s in listing.values() for d in s.values()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
