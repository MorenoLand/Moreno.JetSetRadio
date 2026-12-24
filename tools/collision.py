"""Read the collision geometry of the stages: the grid the player code tests rays and spheres against.

    python tools/collision.py [--game DIR] [--exe DIR] [--out DIR] [--stage N ...]

Every stage file holds a grid of 32 x 32 cells of 128 units (the cell of a point is x >> 7 and z >> 7, taken modulo 32); the
pointer to it is a variable of the executable (`GRIDS`), set by the stage's start routine. A cell is {pointer, count} of
entries of 0x10 bytes:

    +0   pointer to the vertex array the strip indexes (three floats a vertex)
    +4   pointer to the record of the strip
    +8   s16 lowest, s16 highest  (the height range of the strip, in 1/128 units of the cell scale)
    +12  u16 key of the tile of 32 cells the entry is for, u16 ...

and the record is 0x24 bytes:

    +0x00  six floats: the bounds of the strip (min x y z, max x y z)
    +0x18  pointer to s16 vertex indices
    +0x1C  u16 flags (0x4000: the first triangle is wound the way it is written), u16 the number of triangles
    +0x20  u16 mask: which tests see it (the tests carry a mask of their own: the ground ray 0x81, the spheres of the body 2)
    +0x22  u16 type: the kind of surface (0 to 61, see docs/movement.md)

The indices are a triangle strip, the first two of them the first two vertices. The same strip is in the cells it touches.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs

STAGE_BASE = 0x8CB00000
HOST_BASE = 0x20B00000
# The meshes of the stage that are not in the grid, a table of trees each (FUN_0043DEB0, FUN_00445F30, FUN_0044E9C0)
FIXED = {"1": (0x829090, 41), "2": (0x8386B0, 45), "3": (0x848944, 10)}
SOLID_TYPES = {"1": range(46, 53)}      # and the types of placed objects that have one of their own in every block (FUN_0043DEB0)
GRIDS = {"1": 0x8F6780, "2": 0x8F8784, "3": 0x84420C, "5": 0x810DBC, "6": 0x80629C}


def exe_offset(va):
    rva = va - 0x400000
    if 0x1000 <= rva < 0x2162E6:
        return 0x400 + (rva - 0x1000)
    if 0x218000 <= rva < 0x404000:
        return 0x216800 + (rva - 0x218000)
    if 0x404000 <= rva < 0xA19CF8:
        return 0x401E00 + (rva - 0x404000)
    raise ValueError("address %08x is not in a section" % va)


def grid_pointer(exe_dir, stem):
    exe = open(os.path.join(exe_dir, "jetsetradio.exe"), "rb").read()
    return struct.unpack_from("<I", exe, exe_offset(GRIDS[stem]))[0]


def read_stage(game, exe_dir, stem):
    """Triangles of the stage: a list of (mask, type, [(x, y, z) * 3])."""
    archive = os.path.join(game, "DATA_BE", "JETRADIO", "STAGE%s.AFS" % stem.upper())
    data = afs.Archive(archive).read(0)
    n = len(data)

    def at(p):
        return p - STAGE_BASE

    def u32(p):
        return struct.unpack_from(">I", data, at(p))[0]

    def inside(p):
        return STAGE_BASE <= p < STAGE_BASE + n

    grid = grid_pointer(exe_dir, stem)
    grid = 0x8C000000 | (grid & 0x01FFFFFF)
    seen = set()
    out = []
    for cell in range(1024):
        ptr, count = struct.unpack_from(">II", data, at(grid) + 8 * cell)
        if not ptr or not inside(ptr):
            continue
        for e in range(count):
            q = at(ptr) + 0x10 * e
            verts, rec = struct.unpack_from(">II", data, q)
            if (verts, rec) in seen:
                continue
            seen.add((verts, rec))
            if not (inside(verts) and inside(rec)):
                continue
            strip = u32(rec + 0x18)
            flags, triangles, mask, kind = struct.unpack_from(">HHHH", data, at(rec) + 0x1C)
            if not inside(strip):
                continue
            idx = struct.unpack_from(">%dh" % (triangles + 2), data, at(strip))

            def vertex(i):
                return struct.unpack_from(">fff", data, at(verts) + 12 * i)

            out += [(mask, kind, [vertex(i) for i in tri]) for tri in strip_triangles(idx, flags)]
    return out


def strip_triangles(indices, flags):
    """The triangles of a strip record as index triples; bit 0x4000 of the flags is the winding of the first."""
    out = []
    flag = bool(flags & 0x4000)
    for a, b, new in zip(indices, indices[1:], indices[2:]):
        out.append((a, b, new) if flag else (a, new, b))
        flag = not flag
    return out


def read_extras(game, exe_dir, stem, grid=()):
    """What the game adds to the grid: {"": triangles that are always there, "on_<bit>" and "off_<bit>": those of the objects
    a mission puts there or takes away (layout.SWAPS)}, without the triangles the grid has as well."""
    import layout
    import props
    program = open(os.path.join(exe_dir, "jetsetradio.exe"), "rb").read()
    image = open(os.path.join(exe_dir, "image.bin"), "rb").read()
    archive, member = layout.STAGE_ARCHIVES[stem]
    data = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", archive)).read(member)
    trees = props.Shapes(data, STAGE_BASE)
    out = {"": []}

    def word(address):
        return struct.unpack_from("<I", program, exe_offset(address))[0]

    def add(name, address, matrix):
        shapes = []
        if address:
            trees._shapes(address, matrix, shapes)
        for _, mask, kind, floats in shapes:
            corners = [tuple(floats[i:i + 3]) for i in range(0, len(floats), 3)]
            out.setdefault(name, []).extend((mask, kind, corners[i:i + 3]) for i in range(0, len(corners), 3))

    first, count = FIXED.get(stem, (0, 0))
    for n in range(count):
        add("", word(first + 4 * n), layout.matrix((0.0, 0.0, 0.0), (0, 0, 0)))
    for number, numbers, _, step, blocks, types in layout.SWAPS.get(stem, []):
        if not types:
            continue
        changed = layout.swaps(stem, image, data, word, [number])
        gone = {layout.key(p) for _, _, way, p in changed if way == "off"}
        near = {word(numbers + step * n): n for n in range(blocks)}
        # stages 3 and 5 make these trees for the blocks whose bit is set only: the grid has the usual ones
        only_set = step == 16
        for p in layout.read(stem, image, data, families=[layout.FAMILIES[stem][number]], rootless=True):
            if layout.key(p) in gone:
                continue
            bits = [near[block] for block in p.blocks if block in near]
            for name in ["on_%d" % bit for bit in bits] if only_set else [""] if bits or p.id in SOLID_TYPES.get(stem, ()) else []:
                add(name, word(types + 4 * p.id), layout.matrix(p.pos, p.rot, p.scl))
        for _, bit, way, p in changed:
            if only_set and way == "off":
                continue
            add("%s_%d" % (way, bit), word(types + 4 * p.id), layout.matrix(p.pos, p.rot, p.scl))
    known = {_same(t) for t in grid}
    return {name: [t for t in more if _same(t) not in known] for name, more in out.items()}


def _same(triangle):
    mask, kind, corners = triangle
    return mask, kind, frozenset(tuple(round(v, 1) for v in c) for c in corners)


def write_stage(tris, path):
    """The triangles of a stage as groups of one mask and type: u32 groups, then per group u16 mask, u16 type,
    u32 triangle count and the nine floats of each triangle (little endian)."""
    groups = {}
    for mask, kind, t in tris:
        groups.setdefault((mask, kind), []).append(t)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<I", len(groups)))
        for (mask, kind), items in sorted(groups.items()):
            f.write(struct.pack("<HHI", mask, kind, len(items)))
            for t in items:
                for v in t:
                    f.write(struct.pack("<3f", *v))
    return len(groups)


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    exe_dir = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    out = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    stages = []
    i = 0
    while i < len(argv):
        if argv[i] == "--stage":
            stages.append(argv[i + 1])
        i += 1
    for stem in stages or list(GRIDS):
        tris = read_stage(game, exe_dir, stem)
        extras = read_extras(game, exe_dir, stem, tris)
        print("stage %s: beside the grid %s" % (stem, {name or "always": len(more) for name, more in extras.items()}))
        tris += extras.pop("")
        for name, more in extras.items():
            write_stage(more, os.path.join(out, "collision", "stage%s_%s.bin" % (stem, name)))
        groups = write_stage(tris, os.path.join(out, "collision", "stage%s.bin" % stem))
        counts = {}
        for mask, kind, _ in tris:
            counts[(mask, kind)] = counts.get((mask, kind), 0) + 1
        print("stage %s: %d triangles in %d groups" % (stem, len(tris), groups))
        if "-v" in argv:
            for k in sorted(counts):
                print("   mask %3d type %2d: %d" % (k[0], k[1], counts[k]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
