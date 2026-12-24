"""Export the last stage: the record that turns, the four towers around it and who stands in the middle.

    python tools/arena.py [--game DIR] [--exe DIR] [--out DIR]

The other stages are blocks with placements; this one is a handful of object trees that move all the time. The executable has a table
(TABLE) of their addresses in member 1 of `STAGELAST.AFS` and of the lists of their pictures, which are in member 0. The solids are trees
as well (tools/props.py), moved by motions of their own. The five spots are records like those of the other stages (tools/spots.py):
one on each tower, in the space of its second part, and one on the back of the figure in the middle.

Writes <out>/models/arena/<name>.glb with the motions m000, m001 ..., the solids as nodes `hull_<n>` in files of their own, and
<out>/arena.json: per model the file and the frames of its motions, per solid the shapes of its nodes, and the spots.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import extract
import glb
import motion
import ninja
import props
import rig
import spots
import texbind

BASE = 0x8CB00000
TABLE = 0x82CDE33C                      # the first word of the table; the numbers below are bytes from here
# name: tree, list of pictures, motions
MODELS = {"surroundings": (0xAC, 0xA8, (0xB0,)), "record": (0x24, 0x10, (0x38,)),
          "tower0": (0x14, 0x00, (0x28, 0x6C)), "tower1": (0x18, 0x04, (0x2C, 0x70)), "tower2": (0x1C, 0x08, (0x30, 0x74)), "tower3": (0x20, 0x0C, (0x34, 0x78)),
          "flames": (0xB8, 0xB4, (0xBC, 0xC0)), "flames_glow": (0xC8, 0xC4, (0xBC, 0xC0)), "broken": (0xD0, 0xCC, ()),
          "figure": (0xD8, 0xD4, (0xE0, 0xE4, 0xE8, 0xEC, 0xF0)), "stand": (0x120, 0x118, (0x128,)), "stand_top": (0x124, 0x11C, ()),
          "dancer": (0x100, 0xF8, (0x110, 0x114)), "dancer_glow": (0x104, 0xFC, (0x110, 0x114)),
          "wreck": (0x138, 0x130, ()), "wreck_top": (0x13C, 0x134, ())}
CHASERS = 0x148                         # the eight parts of what flies after the skater, and the list of their pictures at 0x144
SOLIDS = {"record": (0x4C, (0x64,)), "record_broken": (0x50, (0x68,)), "stand": (0x12C, (0x128,)), "wreck": (0x140, ()),
          "tower0": (0x3C, (0x54, 0x7C)), "tower1": (0x40, (0x58, 0x80)), "tower2": (0x44, (0x5C, 0x84)), "tower3": (0x48, (0x60, 0x88))}
SPOTS, BACK_SPOT = 0xA4, 0xF4


class Arena:
    def __init__(self, game, exe):
        self.bindings = texbind.Bindings(exe, game)
        root = os.path.join(game, "DATA_BE", "JETRADIO")
        self.shapes = props.Shapes(afs.Archive(os.path.join(root, "STAGELAST.AFS")).read(1), BASE)
        self.blob = self.shapes.blob
        self.objects = ninja.find_objects(self.blob)
        self.pictures = extract.Pictures(root)

    def word(self, at):
        return struct.unpack_from(">I", self.bindings.image, TABLE + at - texbind.BASE)[0]

    def address(self, at):
        return self.shapes.at(self.word(at))

    def motions(self, table, count):
        return [motion.read(self.blob, self.address(at), count) for at in table]

    def model(self, name, tree, listed, moves, out_dir):
        slots = self.bindings.choose(self.bindings.header(self.word(listed)), "STAGELAST")
        nodes = ninja.tree_nodes(self.objects, self.address(tree))

        def picture(number):
            bound = slots.get(number)
            return (bound[:3],) + self.pictures.get(*bound[:3]) if bound else None

        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, self.blob, self.objects, self.address(tree), picture, name)
        for material in builder.materials:
            shown = material["pbrMetallicRoughness"].get("baseColorTexture")
            slot = next((n for n, bound in slots.items() if shown and any(key[0] == bound[:3] and at == shown["index"] for key, at in builder._image_index.items())), None)
            if slot is not None and "name" not in material:
                material["name"] = "slot_%d" % slot
        found = self.motions(moves, len(nodes))
        rig.add_motions(builder, nodes, found, {o.addr: node for o, node in order})
        file = "models/arena/%s.glb" % name
        builder.save(os.path.join(out_dir, file))
        return {"file": file, "frames": [m.frames for m in found], "moved": [[[n for n, e in enumerate(m.entries) if c in e] for c in ("pos", "ang", "scl")] for m in found]}

    def smoke(self, out_dir):
        """The eight pictures the parts of the fire go through."""
        slots = self.bindings.choose(self.bindings.header(self.word(0x144)), "STAGELAST")
        os.makedirs(os.path.join(out_dir, "images", "arena"), exist_ok=True)
        files = ["images/arena/smoke%d.png" % n for n in sorted(slots)]
        for n, file in zip(sorted(slots), files):
            with open(os.path.join(out_dir, file), "wb") as f:
                f.write(self.pictures.get(*slots[n][:3])[0])
        return files

    def solid(self, name, tree, moves, out_dir):
        """The nodes of a tree of solids with their own place, and the shapes of each in its own space."""
        nodes, shapes = [], []

        def visit(address, parent):
            while address:
                number = len(nodes)
                nodes.append((parent, self.shapes.words(address + 12, "3f"), self.shapes.words(address + 24, "3i"), self.shapes.words(address + 36, "3f")))
                shapes.append(self.shapes.own(address))
                child, address = self.shapes.words(address + 0x3C, "2I")
                visit(child, number)

        visit(self.word(tree), None)
        builder = glb.Builder()
        turned = lambda angles: ninja.quaternion(ninja.rotation_matrix([a * rig.TURN for a in angles], 0))
        for n, (parent, at, angles, size) in enumerate(nodes):
            builder.add_node("hull_%d" % n, None, parent, at, turned(angles), size)
        found = self.motions(moves, len(nodes))
        for k, m in enumerate(found):
            channels = []
            for n, entry in enumerate(m.entries):
                # a later motion leaves alone what only the first one moves
                kept = {c for c in ("pos", "ang", "scl") if k and c in found[0].entries[n] and c not in entry}
                channels += [] if "pos" in kept else [(n, "translation", [tuple(v) for v in entry.get("pos", [nodes[n][1]])])]
                quats = [turned(a) for a in entry.get("ang", [nodes[n][2]])]
                for i in range(1, len(quats)):
                    if sum(x * y for x, y in zip(quats[i], quats[i - 1])) < 0:
                        quats[i] = tuple(-x for x in quats[i])
                channels += [] if "ang" in kept else [(n, "rotation", quats)]
                channels += [] if "scl" in kept else [(n, "scale", [tuple(v) for v in entry.get("scl", [nodes[n][3]])])]
            builder.add_animation("m%03d" % k, channels, rig.FPS)
        file = "models/arena/%s_hull.glb" % name
        builder.save(os.path.join(out_dir, file))
        return {"file": file, "frames": [m.frames for m in found], "shapes": shapes}


def export(game, exe, out_dir):
    arena = Arena(game, exe)
    os.makedirs(os.path.join(out_dir, "models", "arena"), exist_ok=True)
    models = {name: arena.model(name, *what, out_dir) for name, what in MODELS.items()}
    models.update({"chaser%d" % n: arena.model("chaser%d" % n, CHASERS + 4 * n, 0x144, (), out_dir) for n in range(8)})
    solids = {name: arena.solid(name, *what, out_dir) for name, what in SOLIDS.items()}
    places = list(arena.shapes.words(arena.word(SPOTS), "4I")) + [arena.shapes.words(arena.word(BACK_SPOT), "I")[0]]
    found = [spots.read(arena.blob, arena.objects, arena.shapes.at(at) - BASE, 0, n) for n, at in enumerate(places)]
    with open(os.path.join(out_dir, "arena.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"models": models, "solids": solids, "spots": found, "smoke": arena.smoke(out_dir)}, f, separators=(",", ":"))
    return models, solids, found


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, other: argv[argv.index(name) + 1] if name in argv else other
    models, solids, found = export(option("--game", "build/xbla"), option("--exe", "build/exe"), option("--out", "assets"))
    print("last stage: %d models, %d solids, %d spots" % (len(models), len(solids), len(found)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
