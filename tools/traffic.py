"""Read the moving traffic of a stage.

    python tools/traffic.py [--game build/xbla] [--exe build/exe]

Vehicles that drive are not placed by sector records (those are parked, see mission.py). A mission script (MISSIONDATA
`JMDc`, pointer at +0x5C, records of 8 words) has the command 9, which the executable answers with `FUN_8238D6C8`
(stage 1) and the task class `FUN_82378BB8`; its update is `FUN_823786F8`:

    word 0  9
    word 2  vehicle type (an index into the stage's tables of TABLES below)
    word 3  route, an index into the stage's table of motions
    word 4  where on the route it starts, in ten thousandths of its frames
    word 5  speed in percent: that many hundredths of a frame of the route per update
    word 7  filled in by the game with the task

Which vehicles drive is up to the mission (its events are in missions.json); this reads the routes they name.

A route is a motion: `{table, frames, type, flags}` (`FUN_824e9e98` picks the interpolation from `type` and `flags`, the
readers are `FUN_824e9610` for the position and `FUN_824e9730` for the angle). The table holds the position keys at [0]
and the angle keys at [1]; the number of position keys is at [flags] and the number of angle keys at [flags + (type &
1)] — the position keys are always read, the angle keys of a motion whose type is even are its position keys. Keys are
16 bytes: u32 frame and three values (floats for the position, 32-bit angles of 65536 per turn for the angle). The
vehicle is put where the motion is at its frame and the frame goes on by speed / 100 each update; at the end it starts
again.
"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import layout

BLOB_BASE = 0x8CB00000
TABLES = {
    # stage: (model table, list table, number of types, route table)
    "1": (0x82D7D27C, 0x82D7D72C, 9, 0x82D7EBA0),
    "2": (0x82D81918, 0x82D81928, 4, 0x82D7FB94),
    "3": (0x82CD01D8, 0x82CDCBE8, 12, 0x82CD0238),
    "5": (0x82C9E908, 0x82CA5C20, 16, 0x82C9E988),
    "6": (0x82C93958, 0x82C9CEB0, 16, 0x82DE71D0),
}

# FUN_00411170: two trains of four carriages that go by once, tree, list of pictures (in the console's program), routes, solids and what hits
# the skater. The motions keep the carriages in line behind the first
TRAINS = {"5": (0x20C0CB10, 0x82DEEC28, (0x20C5C8C8, 0x20C5CA14), 0x20C427DC, 0x20C419B4)}

ROUTES = {"1": 8, "2": 1, "3": 4, "5": 2, "6": 0}


def _dc(p):
    return 0x8C000000 | (p & 0x01FFFFFF) if 0x20000000 <= p < 0x22000000 else p


def read(image, game, stage="1"):
    if stage not in TABLES:
        return None
    models, lists, count, routes = TABLES[stage]
    root = os.path.join(game, "DATA_BE", "JETRADIO")
    name, member = layout.STAGE_ARCHIVES[stage]
    data = afs.Archive(os.path.join(root, name)).read(member)

    def u(va):
        return struct.unpack_from(">I", image, va - 0x82000000)[0]

    def b(a):
        return struct.unpack_from(">I", data, a - BLOB_BASE)[0]

    def f(a):
        return struct.unpack_from(">f", data, a - BLOB_BASE)[0]

    paths = {}
    trains = TRAINS[stage][2] if stage in TRAINS else ()
    for k in list(range(ROUTES[stage])) + ["train_%d" % n for n in range(len(trains))]:
        p = _dc(u(routes + 4 * k)) if isinstance(k, int) else _dc(trains[int(k[6:])])
        if not (BLOB_BASE <= p < BLOB_BASE + len(data) - 16):
            continue
        mdata, frames = b(p), b(p + 4)
        mtype, flags = struct.unpack_from(">2H", data, p + 8 - BLOB_BASE)
        if not 1 <= flags <= 4:
            continue
        ch = mtype & 1
        pos_keys, n_pos = b(mdata), b(mdata + 4 * flags)
        ang_keys, n_ang = b(mdata + 4 * ch), b(mdata + 4 * (flags + ch))
        inside = BLOB_BASE + len(data)
        if not (n_pos > 0 and BLOB_BASE <= pos_keys and pos_keys + 16 * n_pos <= inside):
            continue
        pos = [[b(pos_keys + 16 * i)] + [f(pos_keys + 16 * i + 4 + 4 * j) for j in range(3)] for i in range(n_pos)]
        ang = [[b(ang_keys + 16 * i)] + [struct.unpack_from(">i", data, ang_keys + 16 * i + 4 + 4 * j - BLOB_BASE)[0]
                                         for j in range(3)] for i in range(n_ang)]
        paths[str(k)] = {"frames": frames, "pos": pos, "ang": ang}
        if not isinstance(k, int):
            paths[k]["line"] = [round(f(b(mdata + 16 * n) + 12), 3) if n else 0.0 for n in range(4)]
    return {"paths": paths}


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    exe = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    image = open(os.path.join(exe, "image.bin"), "rb").read()
    for stage in sorted(TABLES):
        info = read(image, game, stage)
        print("stage %s: %d routes" % (stage, len(info["paths"])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
