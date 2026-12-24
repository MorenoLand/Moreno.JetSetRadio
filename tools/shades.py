"""The shadows of the buildings of a stage: closed bodies that stand in the scene as they are (FUN_0043F240); whatever is inside of one is dark.

    python tools/shades.py [--out assets]

Reads <out>/models/stage<N>_zones.glb of tools/extract.py and writes <out>/shades/stage<N>.bin, for a shader that counts the faces above a
point, up ones as 1 and down ones as -1, and looks them up by a grid on the ground:

    i32 faces, width, height, entries; f32 x, z of the corner, size of a cell
    f32 x 12 per face: x, y, z of its corners, each with the height of the highest one
    f32 x 2 per cell: first entry, how many
    f32 per entry: the face
"""
import json
import math
import os
import struct
import sys

CELL = 16.0
KINDS = {5126: "f", 5125: "I", 5123: "H"}


def faces(path):
    with open(path, "rb") as f:
        data = f.read()
    size = struct.unpack_from("<I", data, 12)[0]
    doc, body = json.loads(data[20:20 + size]), 28 + size

    def values(index, width):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        found = struct.unpack_from("<%d%s" % (a["count"] * width, KINDS[a["componentType"]]), data, body + view.get("byteOffset", 0) + a.get("byteOffset", 0))
        return [found[k:k + width] for k in range(0, len(found), width)]

    out = []
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            corners, order = values(p["attributes"]["POSITION"], 3), [i for i, in values(p["indices"], 1)]
            out += [tuple(corners[i] for i in order[k:k + 3]) for k in range(0, len(order), 3)]
    return out


def touches(face, x, z):
    """Whether a face, seen from above, reaches into the cell at x, z."""
    for k in range(3):
        a, b, c = face[k], face[(k + 1) % 3], face[(k + 2) % 3]
        nx, nz = b[2] - a[2], a[0] - b[0]
        turn = -1.0 if nx * (c[0] - a[0]) + nz * (c[2] - a[2]) < 0 else 1.0
        if max(turn * (nx * (x + i * CELL - a[0]) + nz * (z + j * CELL - a[2])) for i in (0, 1) for j in (0, 1)) < -0.01:
            return False
    return True


def write(path, found):
    flat = [f for f in found if abs((f[1][0] - f[0][0]) * (f[2][2] - f[0][2]) - (f[2][0] - f[0][0]) * (f[1][2] - f[0][2])) > 1e-4]
    left, top = (math.floor(min(p[i] for f in flat for p in f) / CELL) for i in (0, 2))
    right, bottom = (math.floor(max(p[i] for f in flat for p in f) / CELL) for i in (0, 2))
    wide, high = right - left + 1, bottom - top + 1
    cells = [[] for _ in range(wide * high)]
    for n, face in enumerate(flat):
        xs, zs = [p[0] for p in face], [p[2] for p in face]
        for k in range(math.floor(min(zs) / CELL), math.floor(max(zs) / CELL) + 1):
            for i in range(math.floor(min(xs) / CELL), math.floor(max(xs) / CELL) + 1):
                if touches(face, i * CELL, k * CELL):
                    cells[(k - top) * wide + i - left].append(n)
    # the highest first, so that the count can end at the first one that is all below
    for cell in cells:
        cell.sort(key=lambda n: -max(p[1] for p in flat[n]))
    entries = [n for cell in cells for n in cell]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<4i3f", len(flat), wide, high, len(entries), left * CELL, top * CELL, CELL))
        for face in flat:
            f.write(struct.pack("<12f", *(v for p in face for v in (*p, max(q[1] for q in face)))))
        at = 0
        for cell in cells:
            f.write(struct.pack("<2f", at, len(cell)))
            at += len(cell)
        f.write(struct.pack("<%df" % len(entries), *entries))
    return len(flat), wide, high, len(entries)


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    out = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    for name in sorted(os.listdir(os.path.join(out, "models"))):
        if name.startswith("stage") and name.endswith("_zones.glb"):
            stage = name[:-len("_zones.glb")]
            print("%s: %d faces, %d x %d cells, %d entries" % (stage, *write(os.path.join(out, "shades", stage + ".bin"), faces(os.path.join(out, "models", name)))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
