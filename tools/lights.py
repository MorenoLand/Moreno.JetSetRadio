"""Export the light of the stages: the two colours of the figures and the way of the light, which the shadows follow too.

    python tools/lights.py [--exe DIR] [--out DIR]

lights.json: by stage `{"ticks", "start": light, "blocks": [light of every block]}`, a light is [r, g, b of the lit side, r, g, b of the other,
x, y, z of its way]. When the skater comes into another block the light goes over to that of the block in so many ticks.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import program

RECORD = 0x24
# stage: what it begins with, its table (the last stage has none) and the ticks to go over (FUN_004B54A0, FUN_004B5910)
STAGES = {"1": ([255, 255, 255, 138, 138, 170, -1, -1, -1], 0x828078, 30), "2": ([255, 255, 191, 90, 55, 69, -1, -0.4, -1], 0x836760, 10),
          "3": ([217, 195, 133, 70, 40, 0, -0.5, -1, 0.5], 0x846640, 30), "5": ([255, 255, 255, 138, 138, 138, 0.5, -1, -1], 0x815340, 30),
          "6": ([215, 201, 227, 0, 0, 0, -0.49, -1, 0.41], 0x80C1F0, 30), "last": ([0, 112, 173, 254, 180, 85, -0.01, -0.6, 0.04], 0, 0)}


def light(image, at):
    raw = image.i32(at, 9)
    way = struct.unpack("<3f", struct.pack("<3i", *raw[6:]))
    good = all(0 <= v < 256 for v in raw[:6]) and any(raw[:6]) and all(abs(v) <= 1.0 for v in way) and 0.5 < sum(v * v for v in way) <= 3.0
    return list(raw[:6]) + [round(v, 4) for v in way] if good else None


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    out_dir = option("--out", "assets")
    image = program.Program(os.path.join(option("--exe", "build/exe"), "jetsetradio.exe"))
    listing = {}
    for stage, (start, table, ticks) in STAGES.items():
        blocks = []
        while table and light(image, table + RECORD * len(blocks)):
            blocks.append(light(image, table + RECORD * len(blocks)))
        listing[stage] = {"ticks": ticks, "start": start, "blocks": blocks}
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "lights.json"), "w") as f:
        json.dump(listing, f, separators=(",", ":"))
    print(", ".join("stage %s: %d blocks, %d lights" % (s, len(v["blocks"]), len({str(b) for b in v["blocks"]})) for s, v in listing.items()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
