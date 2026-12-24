"""Export the spray cans and what else is lying about.

    python tools/items.py [--game DIR] [--out DIR]

Writes assets/models/items.glb: one node per kind of can (`can0`, the small yellow one, and `can1`, the larger
teal one), of health item (`item_b0`, `item_b1`) and the soul (`item_c`), and an animation for each (`spin0` ...), and
marker0.glb and marker1.glb, the marker of a spot and of one with the other colour, spray.glb, the cloud at a can,
exit.glb, the arrow at a way out, and models/gestures: the arrow of every gesture of the spraying and what is left of it
after a miss.

The cans are objects of the `main` block of PLAYER.AFS (member 16, loaded at 0x8C8E1000), drawn with the first
picture of the XTFE block that follows it (member 17). The game's pickup code picks them by address:

    kind 0   object 0x8C8E1AEC, motion 0x8C8EADD0
    others   object 0x8C8E283C, motion 0x8C8EAE98

A motion is 29 frames of a turn about the vertical axis; the second one starts a little further round.
"""
import json
import math
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import edges
import extract
import glb
import interface
import motion
import ninja
import pvr
import recipe
import rig
import scene
import source

BASE = 0x8C8E1000
TURN = 2.0 * math.pi / 65536.0
FPS = 30.0
CANS = [("can0", 0x8C8E1AEC, 0x8C8EADD0), ("can1", 0x8C8E283C, 0x8C8EAE98),
        ("item_b0", 0x8C8E251C, 0x8C8ED6E8), ("item_b1", 0x8C8E200C, 0x8C8ED620), ("item_c", 0x8C8E71FC, 0x8C8ED7B0),
        ("piece0", 0x8C8E3288, None), ("piece1", 0x8C8E2D68, None)]           # a can that somebody throws

# the markers over the spots and the cloud of a can that sprays: tree and motion (0x901010, 0x90104C, 0x901008)
MOVING = [("marker0", 0x8C8EA6A0, 0x8C8EC4F8), ("marker1", 0x8C8E7140, 0x8C8ED558), ("spray", 0x8C8E3D2C, 0x8C8EB1C8),
          ("exit", 0x8C8EA7D4, 0x8C8EEE70)]              # and the arrow at a way out (0x90109C, 0x901144)

# by the number of the gesture: trees and motions, trees and motions after a miss (0x9010AC, 0x901154, 0x901158, 0x90115C)
GESTURES = {"gesture": (0x8C8F6654, 0x8C8F6680), "missed": (0x8C8F66AC, 0x8C8F66D8)}
GESTURE_COUNT = 11
GESTURE_SHEET = ("GAME.AFS", 1, 0)          # the first of the sheets of the display (0x908E34)


def export(game, out_dir):
    arc = afs.Archive(os.path.join(source.folder(game), "PLAYER.AFS"))
    blob = ninja.Blob(arc.read(16), BASE)
    objs = ninja.find_objects(blob)
    pictures = extract.Pictures(source.folder(game))
    png, alpha = pictures.get("PLAYER.AFS", 17, 0)
    builder = glb.Builder()
    image = builder.image(("PLAYER.AFS", 17, 0), png)
    # a part without a picture has a colour of its own: the edge of the health items, a shell whose back is seen
    materials = {0: builder.material(image, (1.0, 1.0, 1.0, 1.0), True, alpha), None: builder.material(None, (1.0, 1.0, 1.0, 1.0), False, False)}
    counts = []
    for n, (name, address, spin) in enumerate(CANS):
        nodes, prims = ninja.read_tree(blob, objs, address)
        groups = {}
        worlds = ninja.world_matrices(nodes)
        for p in prims:
            if not p.indices or p.volume:
                continue
            sheet = edges.settle(p, *edges.size(png)) if p.texture >= 0 else None
            if sheet not in materials:
                pixels = pvr.png_bytes(*edges.mirrored(*edges.pixels(png), sheet)) if sheet & (edges.ACROSS | edges.DOWN) else png
                materials[sheet] = builder.material(builder.image(("PLAYER.AFS", 17, 0, sheet), pixels, sheet == edges.HELD), (1.0, 1.0, 1.0, 1.0), True, alpha)
            g = groups.setdefault(sheet, {"positions": [], "uvs": [], "colors": [], "indices": [], "material": materials[sheet]})
            start = len(g["positions"])
            for pos, uv, col, owner in zip(p.positions, p.uvs, p.colors, p.owners):
                g["positions"].append(ninja.transform_point(worlds[owner], pos))
                g["uvs"].append(uv)
                g["colors"].append(extract._color(col, p.diffuse, p.texture >= 0, p.alpha))
            g["indices"] += [start + i for i in p.indices]
        mesh = builder.mesh(name, [g for g in groups.values() if g["indices"]])
        node = builder.add_node(name, mesh=mesh)
        if spin is None:
            counts.append((name, sum(len(g["indices"]) for g in groups.values()) // 3, 0))
            continue
        m = motion.read(blob, spin, 1)
        angles = m.entries[0]["ang"]
        quats = []
        last = None
        for a in angles:
            q = ninja.quaternion(ninja.rotation_matrix([v * TURN for v in a], nodes[0][0].flags))
            if last is not None and sum(x * y for x, y in zip(q, last)) < 0:
                q = tuple(-x for x in q)
            quats.append(q)
            last = q
        # the game starts again at the first frame after the last, so the loop is as long as the motion
        quats.append(quats[0] if sum(x * y for x, y in zip(quats[0], quats[-1])) >= 0 else tuple(-x for x in quats[0]))
        builder.add_animation("spin%d" % n, [(node, "rotation", quats)], FPS)
        counts.append((name, sum(len(g["indices"]) for g in groups.values()) // 3, m.frames))
    path = os.path.join(out_dir, "models", "items.glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    recipe.whole(builder, [["items", recipe.place(blob), list(png.origin), [[name, address, spin or 0] for name, address, spin in CANS]]])
    builder.save(path)
    os.makedirs(os.path.join(out_dir, "models", "gestures"), exist_ok=True)
    arrows = [("gestures/%s%d" % (kind, n), blob.u32(trees + 4 * n), blob.u32(moves + 4 * n)) for kind, (trees, moves) in GESTURES.items() for n in range(1, GESTURE_COUNT)]
    display = scene.Scene(game, None, pictures, "E_GAME.AFS", 0, interface.HUD_BASE, scene.LANGUAGE)
    signs = (GESTURE_SHEET,) + display.png(GESTURE_SHEET)
    for name, address, move in MOVING + arrows:
        builder = glb.Builder()
        look = signs if name.startswith("gestures/") else (("PLAYER.AFS", 17, 0), png, alpha)
        order = rig.add_skinned_tree(builder, blob, objs, address, lambda n: look, name)
        nodes = ninja.tree_nodes(objs, address)
        m = motion.read(blob, move, len(nodes))
        rig.add_motions(builder, nodes, [m], {o.addr: node for o, node in order})
        builder.save(os.path.join(out_dir, "models", name + ".glb"))
        counts.append((name, 0, m.frames))
    return path, counts


# what the skater leaves in the air and on the ground (0x901008..0x9010F0): object, motion and what is drawn with a picture
SKATES = {"heavy": (0x8C8E9A14, 0x8C8EB8E8), "star": (0x8C8E3878, 0x8C8EB990), "hiss": (0x8C8EA058, 0x8C8EC9F0), "ring": (0x8C8E44E4, 0x8C8EF8F4),
          "sparks": (0x8C8E6E14, 0x8C8EB500), "dust": (0x8C8E17D8, 0x8C8EAD08), "sign0": (0x8C8E66C4, None), "sign1": (0x8C8E649C, None), "sign2": (0x8C8E6274, None),
          "splash": (0x8C8E832C, 0x8C8F04F4), "shock0": (0x8C8E5A04, None), "shock1": (0x8C8E5ABC, None)}
SPRAY_VIEWS = (0x8C8FA0C0, 17)                   # the camera motions of the spraying (0x901160), about the skater in the turn of the spot
SHOCKS = range(0x14, 0x1C)                       # the lists of pictures the current goes through, one picture each


def skates(game, out_dir):
    arc = afs.Archive(os.path.join(source.folder(game), "PLAYER.AFS"))
    blob, pack = ninja.Blob(arc.read(16), BASE), arc.read(17)
    objs = ninja.find_objects(blob)
    textures = list(pvr.iter_textures(pack))
    word = lambda at: source.unpack_from("I", pack, at)[0]
    places = [place[0] for place in pvr.locate(pack)]
    out, first = {"shocks": []}, None
    os.makedirs(os.path.join(out_dir, "models", "skates"), exist_ok=True)
    os.makedirs(os.path.join(out_dir, "images", "skates"), exist_ok=True)
    for n, number in enumerate(SHOCKS):
        t = textures[places.index(word(word(word(12) + 4 * number) + 8))]
        out["shocks"].append("images/skates/shock%d.png" % n)
        png = pvr.png_bytes(t[3], t[4], pvr.decode(t[1], t[2], t[3], t[4], t[5]))
        first = first or png
        with open(os.path.join(out_dir, out["shocks"][-1]), "wb") as f:
            f.write(png)
    look = "picture", first, True
    for name, (address, move) in SKATES.items():
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, blob, objs, address, lambda n: look, name)
        nodes = ninja.tree_nodes(objs, address)
        m = motion.read(blob, move, len(nodes)) if move else None
        if m:
            rig.add_motions(builder, nodes, [m], {o.addr: node for o, node in order})
        builder.save(os.path.join(out_dir, "models", "skates", name + ".glb"))
        out[name] = m.frames if m else 0
    name, address, move = MOVING[2]                  # the cloud of a can has a model of its own
    out[name] = motion.read(blob, move, len(ninja.tree_nodes(objs, address))).frames
    table, count = SPRAY_VIEWS
    with open(os.path.join(out_dir, "spray_views.json"), "w") as f:
        json.dump([motion.camera_keys(motion.read_camera(blob, blob.u32(blob.u32(table + 4 * i) + 4))) for i in range(count)], f, separators=(",", ":"))
    with open(os.path.join(out_dir, "skates.json"), "w") as f:
        json.dump(out, f)
    return out


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    path, counts = export(game, out_dir)
    print("skates:", skates(game, out_dir))
    for name, tris, frames in counts:
        print("%s: %d triangles, %d frames" % (name, tris, frames))
    print(path)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
