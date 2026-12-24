"""Find the graffiti spots of the stages.

    python tools/spots.py [--game build/xbla]

The stage archive holds a table of six pointers (TABLES), one per district of the stage; each leads to a null-terminated array
of pointers to the spots of the district. The missions name a spot by its district and its place in that array. A spot:

    +0x000  u32   size class: 1 (a small spot: no points, no strokes), 2 (a square one, three points) or 3 (a wide one, seven)
    +0x004  f32 x3  position
    +0x010  i32 x3  how it is turned, 65536 to the circle
    +0x01C  f32 x3  scale (1, 1, 1)
    +0x034  f32 x3  the front vector: out of the wall, the way the skater does not face
    +0x040  f32 x3  where the marker of the spot turns
    +0x04C  f32 x3  the scale of the marker
    +0x058  f32 x3 x6  a point on each of the six sides of the spot's volume (the skater tags from inside it)
    +0x0A0  f32 x3 x6  the normals of those sides, pointing outwards
    +0x0E8  u32   bit mask of the camera motions (tools/items.py) the spraying may be shown with; each step takes one
    +0x0EC  ptr   array of 0x20 byte records, `count` at +0x0F0: where the skater stands, one record after the other, while
                  the picture is sprayed (the first three floats are the position)
    +0x0F4  ptr   array of 0xB0 byte records, `count` at +0x0F8: cameras that show who comes near. A volume like that of the spot
                  (points at +0x00, normals at +0x48), the eye at +0x90, the angle of view at +0xA8 and at +0xAC the seconds it
                  takes from the one who stands in the volume back to the skater
    +0x0FC  ptr   object tree: the frame of the spot and the triangles the picture is drawn on
    +0x100  ptr   the paint: a tree of `{list, child, sibling}` beside the object tree. Its lists have a word for each vertex of the
                  object, `step << 16 | paint`: a vertex is clear before that much of that step is sprayed and covered 32 later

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
MARK = 25                                 # the step of the paint that is no stroke: what was on the wall before


def paint(blob, nodes, tree, lists):
    """The word of each vertex, [node][place in the vertex list], from the trees at +0xFC and +0x100."""
    out = {}

    def visit(at, beside):
        while at:
            listed, model = blob.u32(beside), blob.u32(at + 4)
            verts = ninja.parse_vertices(blob, blob.u32(model)) if model else None
            out[at] = [blob.u32(listed + 4 * i) for i in range(len(verts))] if verts else []
            visit(blob.u32(at + 0x2C), blob.u32(beside + 4))
            at, beside = blob.u32(at + 0x30), blob.u32(beside + 8)

    visit(tree, lists)
    return [out[node.addr] for node, _ in nodes]


def corners(prims, worlds, words):
    """The triangles of a picture, three corners each: [x, y, z, u, v, step, paint, node]."""
    return [[round(c, 3) for c in ninja.transform_point(worlds[p.owners[i]], p.positions[i])] + [round(c, 4) for c in p.uvs[i]]
            + [words[p.owners[i]][p.numbers[i]] >> 16, words[p.owners[i]][p.numbers[i]] & 0xFFFF, p.owners[i]] for p in prims for i in p.indices]


def read(blob, objs, off, district, number):
    """The spot at an offset of the blob."""
    d = blob.data
    f = lambda o: struct.unpack_from(">f", d, o)[0]
    level = struct.unpack_from(">I", d, off)[0]
    a, c1, b, c2, tree = struct.unpack_from(">5I", d, off + 0xEC)
    turned = layout.matrix((0.0, 0.0, 0.0), struct.unpack_from(">3i", d, off + 0x10), [f(off + 0x1C + 4 * k) for k in range(3)])
    spot = {"district": district, "number": number, "level": level, "pos": [f(off + 4 + 4 * k) for k in range(3)], "mask": struct.unpack_from(">I", d, off + 0xE8)[0],
            "points": [[f(a - blob.base + 0x20 * i + 4 * k) for k in range(3)] for i in range(c1)], "quad": [], "mark": [], "frame": [],
            "volume": [[f(off + at + 12 * k + 4 * j) for at in (0x58, 0xA0) for j in range(3)] for k in range(6)],
            "turn": [[round(v, 5) for v in ninja.transform_point(turned, axis)] for axis in ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))],
            "watch": [{"volume": [[round(f(b - blob.base + 0xB0 * i + at + 12 * k + 4 * j), 4) for at in (0, 0x48) for j in range(3)] for k in range(6)],
                       "eye": [round(f(b - blob.base + 0xB0 * i + 0x90 + 4 * k), 4) for k in range(3)], "fov": struct.unpack_from(">i", d, b - blob.base + 0xB0 * i + 0xA8)[0],
                       "seconds": round(f(b - blob.base + 0xB0 * i + 0xAC), 4)} for i in range(c2)],
            "front": [f(off + 0x34 + 4 * j) for j in range(3)], "marker": [f(off + 0x40 + 4 * k) for k in range(6)]}
    nodes, prims = ninja.read_tree(blob, objs, tree)
    worlds = ninja.world_matrices(nodes)
    words = paint(blob, nodes, tree, struct.unpack_from(">I", d, off + 0x100)[0])
    for p in [p for p in prims if p.indices]:
        found = corners([p], worlds, words)
        spot["mark" if found[0][5] == MARK else "quad"] += found
    world = [corner[:3] for corner in spot["mark"] or spot["quad"]]
    spot["frame"] = [f(v[k] for v in world) for k in range(3) for f in (min, max)]
    return spot


def find(game, stage):
    root = os.path.join(game, "DATA_BE", "JETRADIO")
    name, member = layout.STAGE_ARCHIVES[stage]
    d = afs.Archive(os.path.join(root, name)).read(member)
    blob = ninja.Blob(d, BASE)
    objs = ninja.find_objects(blob)

    def listed(offset):
        while struct.unpack_from(">I", d, offset)[0]:
            yield struct.unpack_from(">I", d, offset)[0] - BASE
            offset += 4

    districts = struct.unpack_from(">%dI" % DISTRICTS, d, TABLES[stage])
    return [read(blob, objs, off, i, n) for i, p in enumerate(districts) if p for n, off in enumerate(listed(p - BASE))]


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
