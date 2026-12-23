"""Find the graffiti spots of the stages.

    python tools/spots.py [--game build/xbla]

The stage archive holds a table of six pointers (TABLES), one per district of the stage; each leads to a null-terminated array
of pointers to the spots of the district. The missions name a spot by its district and its place in that array. A spot:

    +0x000  u32   size class: 1 (a small spot: no points, no strokes), 2 (a square one, three points) or 3 (a wide one, seven)
    +0x004  f32 x3  position
    +0x01C  f32 x3  scale (1, 1, 1)
    +0x034  f32 x3  the front vector: out of the wall, the way the skater does not face
    +0x040  f32 x3  where the marker of the spot turns
    +0x04C  f32 x3  the scale of the marker
    +0x058  f32 x3 x6  a point on each of the six sides of the spot's volume (the skater tags from inside it)
    +0x0A0  f32 x3 x6  the normals of those sides, pointing outwards
    +0x0E8  u32   bit mask of the pictures that may be drawn here
    +0x0EC  ptr   array of 0x20 byte records, `count` at +0x0F0: where the skater stands, one record after the other, while
                  the picture is sprayed (the first three floats are the position)
    +0x0F4  ptr   array of 0xB0 byte records, `count` at +0x0F8 (the strokes)
    +0x0FC  ptr   object tree: the frame of the spot and the triangles the picture is drawn on

The game's code is `FUN_004a75a0` (copies the record into a task) and the player's tagging state (`FUN_004e4440`), which
moves the skater to the points one after the other.
"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import layout
import ninja

BASE = 0x8CB00000
TABLES = {"1": 0x2DF310, "2": 0x29B4C8, "3": 0x021D58, "5": 0x00CDB0, "6": 0x0121F8}
DISTRICTS = 6


def find(game, stage):
    root = os.path.join(game, "DATA_BE", "JETRADIO")
    name, member = layout.STAGE_ARCHIVES[stage]
    d = afs.Archive(os.path.join(root, name)).read(member)
    blob = ninja.Blob(d, BASE)
    objs = ninja.find_objects(blob)

    def f(o):
        return struct.unpack_from(">f", d, o)[0]

    def listed(offset):
        while struct.unpack_from(">I", d, offset)[0]:
            yield struct.unpack_from(">I", d, offset)[0] - BASE
            offset += 4

    out = []
    districts = struct.unpack_from(">%dI" % DISTRICTS, d, TABLES[stage])
    for district, number, off in [(i, n, o) for i, p in enumerate(districts) if p for n, o in enumerate(listed(p - BASE))]:
        level = struct.unpack_from(">I", d, off)[0]
        a, c1, b, c2, tree = struct.unpack_from(">5I", d, off + 0xEC)
        pos = [f(off + 4 + 4 * k) for k in range(3)]
        mask = struct.unpack_from(">I", d, off + 0xE8)[0]
        points = [[f(a - BASE + 0x20 * i + 4 * k) for k in range(3)] for i in range(c1)]
        volume = [[f(off + at + 12 * k + 4 * j) for at in (0x58, 0xA0) for j in range(3)] for k in range(6)]
        marker = [f(off + 0x40 + 4 * k) for k in range(6)]
        front = [f(off + 0x34 + 4 * j) for j in range(3)]
        spot = {"district": district, "number": number, "level": level, "pos": pos, "mask": mask, "points": points,
                "quad": [], "frame": [], "volume": volume, "front": front,
                "marker": marker}
        nodes, prims = ninja.read_tree(blob, objs, tree)
        worlds = ninja.world_matrices(nodes)
        prims = [p for p in prims if p.indices]
        painted = [p for p in prims if p.texture == 1] or prims[:1]
        for p in prims:
            world = [ninja.transform_point(worlds[o], v) for v, o in zip(p.positions, p.owners)]
            if p in painted:
                # three corners a triangle, with the texture coordinates of the picture (two triangles on a flat wall)
                spot["quad"] += [[round(c, 2) for c in world[i]] + [round(c, 4) for c in p.uvs[i]] for i in p.indices]
            else:
                spot["frame"] = [f(v[k] for v in world) for k in range(3) for f in (min, max)]
        out.append(spot)
    return out


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    for stage in sorted(layout.STAGE_ARCHIVES):
        found = find(game, stage)
        print("stage %s: %d spots (%d wide, %d square, %d small)" % ((stage, len(found)) + tuple(
            sum(1 for s in found if s["level"] == level) for level in (3, 2, 1))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
