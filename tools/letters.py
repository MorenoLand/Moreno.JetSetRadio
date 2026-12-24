"""Export the letters a graffiti can be made of (FONT3DE.AFS, FONT3DJ.AFS) and their patterns (FONT3DTEX.AFS).

Every member is one letter in five shapes that share their strips: the plain one, then the ones the stick pulls it to: left, up,
right and down. A shape is a small tree of objects; their vertices are blended by number (FUN_004A5F70), all else is taken from the
plain one. export() writes ui/letters.bin and ui/patterns/ and returns where each letter is in that file, see docs/formats.md.
"""
import os
import struct

import afs
import ninja
import recipe

BASE = 0x8C800000
LATIN = "0123456789ÂÀÁÄABß¡!CŒÇDÊÈÉËEFG¿?HÎÍÏIJKLMÑNÔÓÖOPQRSTÛÙÚÜUVWXYZ"
KANA = "アバベビボブダデヂドヅエフガゲギゴグハヘヒホイカケキコクマメミモムナネニンノヌオパペピポプラレリロルサセシソスタテチトツウワヲヤヨーユザゼジゾズ"
PATTERNS = 128
NUMBERS = {i: (i, None, None) for i in range(0x10000)}      # stands in for a vertex list, so that the strips give the numbers
PICTURES = 3        # a pattern colours the face, the edge and the side


def shapes(blob):
    """The roots of the five shapes in the order of the file."""
    objs = {p: o for p, o in ninja.find_objects(blob).items() if o.model and o.flags < 0x20 and tuple(o.scale) == (1.0, 1.0, 1.0)}
    roots = ninja.find_roots(objs)
    if len(roots) != 5:
        raise ValueError("%d shapes instead of 5" % len(roots))
    return objs, roots


def strips(blob, model):
    """The strips of a model, their corners as numbers of the vertex list: (picture, colour, corners, triangles) with corners (number, u, v)."""
    found = {}
    if not ninja.parse_polygons(blob, blob.u32(model + 4), NUMBERS, found):
        raise ValueError("unreadable strips at %x" % model)
    for prim in found.values():
        place, triangles = {}, []
        for i in prim.indices:
            triangles.append(place.setdefault((prim.positions[i],) + prim.uvs[i], len(place)))
        yield prim.texture, prim.diffuse & 0xFFFFFF, list(place), triangles


def write_parts(out, trees):
    """Append the objects of the trees, which are the same but for their vertices, and return where they are."""
    parts = []
    for number, (obj, _) in enumerate(trees[0][1]):
        blobs = [blob for blob, _ in trees]
        points = [[p[0] for _, p in sorted(ninja.parse_vertices(blob, blob.u32(nodes[number][0].model)).items())] for blob, nodes in trees]
        rank = {n: i for i, n in enumerate(sorted(ninja.parse_vertices(blobs[0], blobs[0].u32(obj.model))))}
        for picture, color, corners, triangles in strips(blobs[0], obj.model):
            parts.append({"at": len(out), "corners": len(corners), "triangles": len(triangles) // 3, "picture": min(picture, PICTURES - 1), "color": color,
                          "place": list(obj.pos) if number else [0.0, 0.0, 0.0]})
            for shape in points:
                out += b"".join(struct.pack("<3f", *shape[rank[n]]) for n, _, _ in corners)
            out += b"".join(struct.pack("<2f", u, v) for _, u, v in corners)
            out += struct.pack("<%di" % len(triangles), *triangles)
    return parts


def export(pictures, cursor, out_dir):
    """cursor: the blob and the address of the tree that shows the place of the next letter."""
    out = bytearray()
    letters, made = {}, []
    for pack, names in (("FONT3DE.AFS", LATIN), ("FONT3DJ.AFS", KANA)):
        archive = afs.Archive(os.path.join(pictures.root, pack))
        for member, name in enumerate(names):
            blob = ninja.Blob(archive.read(member), BASE)
            objs, roots = shapes(blob)
            made.append([recipe.place(blob), roots])
            places = {}
            trees = [(blob, ninja.tree_nodes(objs, root)) for root in roots]
            for i, (obj, parent) in enumerate(trees[0][1]):
                places[obj.addr] = tuple(a + b for a, b in zip(places[parent], obj.pos)) if parent in places else (0.0, 0.0, 0.0)
                obj.pos = places[obj.addr]
            letters[name] = {"radii": [blob.f32s(objs[root].model + 0x14, 1)[0] for root in roots], "parts": write_parts(out, trees)}
    blob, root = cursor
    objs = {}
    todo = [root]
    while todo:
        p = todo.pop()
        objs[p] = ninja.read_object(blob, p)
        todo += [q for q in (objs[p].child, objs[p].sibling) if q]
    nodes = [(o, parent) for o, parent in ninja.tree_nodes(objs, root) if o.model]
    marker = write_parts(out, [(blob, nodes)])
    recipe.listed(out_dir, "ui/letters.bin", [["letters", made + [[recipe.place(blob), [root]]]]])
    os.makedirs(os.path.join(out_dir, "ui", "patterns"), exist_ok=True)
    with open(os.path.join(out_dir, "ui", "letters.bin"), "wb") as f:
        f.write(out)
    for number in range(PATTERNS):
        for i in range(PICTURES):
            with open(os.path.join(out_dir, "ui", "patterns", "%03d_%d.png" % (number, i)), "wb") as f:
                f.write(pictures.get("FONT3DTEX.AFS", number, i)[0])
    return {"letters": letters, "marker": marker, "patterns": PATTERNS}
