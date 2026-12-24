"""Export the characters of PLAYER.AFS as glTF files with their motions.

    python tools/skaters.py [--game DIR] [--exe DIR] [--out DIR] [--only ID]

Each character becomes assets/models/skaters/<name>.glb: the first object tree as a node hierarchy (one mesh per
object) and one animation per motion, named m000, m001 ... A listing is written to assets/skaters.json.
"""
import csv
import json
import math
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import glb
import motion
import ninja
import play
import pvr
import rig
import source
import spots

TURN = 2.0 * math.pi / 65536.0

# Character ids, as the garage and the game number them. The names are the English roster of the executable
# (a table of 15 string pointers at 0x8FE150; the last five are "???"); the last six ids are the rivals.
SKATERS = ["beat", "gum", "tab", "combo", "slate", "piranha", "cube", "mew", "yoyo", "garam",
           "rival10", "love_shockers", "noise_tank", "goji", "pots", "poison_jam"]
LABELS = ["BEAT", "GUM", "TAB", "COMBO", "SLATE", "PIRANHA", "CUBE", "MEW", "YO-YO", "GARAM",
          "RIVAL", "LOVE SHOCKERS", "NOISE TANK", "GOJI", "POTS", "POISON JAM"]
PLAYER_PARTITION = "4"


def members(exe_dir):
    """PLAY container member of each character id.

    The executable loads a character with a list of two records, the textures (`PTEX`, type 7) and the models
    (`PLAY`, type 6), both at 0x20800000 and 0x20801000. The lists of the 16 characters come one after the
    other, in character id order.
    """
    found = []
    with open(os.path.join(exe_dir, "load_lists.tsv"), newline="") as f:
        rows = csv.DictReader(f, delimiter="\t")
        for row in rows:
            if row["partition"] == PLAYER_PARTITION and row["type"] == "6" and row["destination"] == "20801000":
                found.append(int(row["member"]))
            if len(found) == 16:
                break
    return found


def hull(data):
    """The spheres things are hit with: [object of the tree, x, y, z, radius], from the tree of spheres that the record of the
    character (table B of the container) points to at +0x6C. It has the objects of the first tree, in the same order."""
    def u32(at):
        return source.unpack_from("I", data, at)[0]
    out = []

    def visit(at):
        while at:
            kind, _, shape = source.unpack_from("HHI", data, at)
            out.append([len(out)] + [round(v, 4) for v in source.unpack_from("4f", data, shape)] if kind == 2 else None)
            visit(u32(at + 0x3C))
            at = u32(at + 0x40)

    visit(u32(u32(8) + 0x6C))
    return [ball for ball in out if ball]


def points(data):
    """The named points of the figure, from the lists at +8 of the objects of the same tree: by number [object, x, y, z]."""
    def u32(at):
        return source.unpack_from("I", data, at)[0]
    out, seen = {}, [0]

    def visit(at):
        while at:
            held, number = u32(at + 8), seen[0]
            seen[0] += 1
            for i in range(u32(held + 4) if held else 0):
                *place, name = source.unpack_from("3fI", data, u32(held) + 16 * i)
                out[name] = [number] + [round(v, 4) for v in place]
            visit(u32(at + 0x3C))
            at = u32(at + 0x40)

    visit(u32(u32(8) + 0x6C))
    return [out[name] for name in sorted(out)]


def back(character):
    """The place on the back a rival is sprayed at, in its own space with the way it looks along z: a point on each of the six sides
    of the volume to spray from with the normal of the side, where the marker is, and the triangles of the picture with their bones. The record of
    the character points at it at +0x74; it is laid out like the spots of the stages (spots.py)."""
    blob = character.blob
    at = blob.u32(blob.u32(blob.base + 8) + 0x74)
    f = lambda o, n: [round(v, 4) for v in source.unpack_from("%df" % n, blob.data, o - blob.base)]
    nodes, prims = ninja.read_tree(blob, character.objects, blob.u32(at + 0xFC))
    worlds = ninja.world_matrices(nodes)
    quad = spots.corners(prims, worlds, spots.paint(blob, nodes, blob.u32(at + 0xFC), blob.u32(at + 0x100)))
    return {"volume": [f(at + 0x58 + 12 * k, 3) + f(at + 0xA0 + 12 * k, 3) for k in range(6)], "at": f(at + 0x28, 3),
            "marker": f(at + 0x40, 6), "quad": quad}


def tricks(character):
    """The names of the grinds and of the jumps with a motion of their own, as numbers of the lists of physics.py. The record points at them
    at +0x78 and +0x80."""
    blob = character.blob
    record = blob.u32(blob.base + 8)
    return [[blob.u32(blob.u32(record + at) + 4 * k) for k in range(count)] for at, count in ((0x78, 6), (0x80, 4))]


def cameras(character):
    """The camera motions of the character, in its own space: the end of a won mission, of a lost one, and three ways a mission
    opens. The record points at them at +0x88; the first word of an entry is a view matrix the keys replace."""
    blob, out = character.blob, []
    at = blob.u32(blob.u32(blob.base + 8) + 0x88)
    while blob.u32(at + 4 * len(out)):
        c = motion.read_camera(blob, blob.u32(blob.u32(at + 4 * len(out)) + 4))
        out.append(motion.camera_keys(c))
    return out


def pictures(c, at):
    """The textures of a part, by the word of the PTEX record that names them: the body +0x04, the face +0x54. The three that follow
    are for the first to the third rival, who may each have a look of their own."""
    listed = ninja.Blob(c.ptex, 0)
    place = listed.u32(listed.u32(8) + at)
    return [c.texture_at(listed.u32(place + 8 + 4 * k)) for k in range(listed.u32(place + 4))] if place else []


def streak(c, name, out_dir):
    """The picture of the light the heels leave behind, +0x44 of the PTEX record."""
    _, w, h, rgba = c.image(pictures(c, 0x44)[0])
    file = "images/skaters/%s_streak.png" % name
    os.makedirs(os.path.join(out_dir, "images", "skaters"), exist_ok=True)
    with open(os.path.join(out_dir, file), "wb") as f:
        f.write(pvr.png_bytes(w, h, rgba))
    return file


def looks(c, name, out_dir):
    """For every rival the pictures that are not those of the character itself: {picture: file}."""
    out = []
    for rival in range(3):
        other = {}
        for at in (0x04, 0x54):
            own = pictures(c, at)
            for mine, his in zip(own, pictures(c, at + 4 + 4 * rival) if own else []):
                if mine != his and None not in (mine, his):
                    other[mine] = "images/skaters/%s_%d.png" % (name, his)
                    os.makedirs(os.path.join(out_dir, "images", "skaters"), exist_ok=True)
                    _, w, h, rgba = c.image(his)
                    with open(os.path.join(out_dir, other[mine]), "wb") as f:
                        f.write(pvr.png_bytes(w, h, rgba))
        out.append(other)
    return out


def named(builder, found):
    """Calls the materials by the picture they show; `found` is the textures the builder has, in its order."""
    for m in builder.materials:
        texture = m["pbrMetallicRoughness"].get("baseColorTexture")
        if texture and "name" not in m:
            m["name"] = "picture_%d" % found[texture["index"]]


def textures(c, at):
    """What gives a part the textures of the PTEX record at `at`."""
    slots, pngs = dict(enumerate(pictures(c, at))), {}

    def texture_for(texture):
        idx = slots.get(texture)
        if idx is None:
            return None
        if idx not in pngs:
            _, w, h, rgba = c.image(idx)
            pngs[idx] = (idx, pvr.png_bytes(w, h, rgba), any(rgba[i] != 255 for i in range(3, len(rgba), 4)))
        return pngs[idx]

    return texture_for


def far(c, name, out_dir):
    """The simpler body of a rival far away, +0x14 of the record, on the same bones: <name>_far.glb, without motions."""
    builder = glb.Builder()
    rig.add_skinned_tree(builder, c.blob, c.objects, c.blob.u32(c.blob.u32(c.blob.base + 8) + 0x14), textures(c, 0x14), name)
    named(builder, [key for key, _ in builder._image_index])
    builder.save(os.path.join(out_dir, "models", "skaters", "%s_far.glb" % name))


def export(arc, member, name, out_dir):
    c = play.Character(arc.read(member), arc.read(member + 1))
    nodes = ninja.tree_nodes(c.objects, c.trees[0])
    motions = c.motions(len(nodes))
    builder = glb.Builder()
    texture_for = textures(c, 0x04)
    order = rig.add_skinned_tree(builder, c.blob, c.objects, c.trees[0], texture_for, name)
    index = {o.addr: node for o, node in order}
    shadow = c.blob.u32(c.blob.u32(c.blob.base + 8) + 0x44)
    if shadow:
        rig.add_shadow(builder, c.blob, c.objects, shadow, [node for _, node in order], name)
    rig.add_motions(builder, nodes, motions, index)
    named(builder, [key for key, _ in builder._image_index])
    path = os.path.join(out_dir, "models", "skaters", "%s.glb" % name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    builder.save(path)
    far(c, name, out_dir)
    return path, len(nodes), len(motions), [m.frames for m in motions], cameras(c), back(c), tricks(c)


def face(arc, member, name, out_dir):
    """The eyes and the mouth, a small tree of its own on the head: three pictures that take turns by their size. Its record is the one of
    the character (+0x54, the motions at +0x68), and so are its textures (+0x54). The frames of its motions: as it is after a hit or with
    little health, speaking or glad, and everyday; none for who wears a mask."""
    c = play.Character(arc.read(member), arc.read(member + 1))
    blob = c.blob
    record = blob.u32(blob.base + 8)
    tree = blob.u32(record + 0x54)
    nodes = ninja.tree_nodes(c.objects, tree) if tree else []
    if not nodes:
        return []
    slots = pictures(c, 0x54)
    motions = [motion.read(blob, blob.u32(blob.u32(record + 0x68) + 4 * k), len(nodes)) for k in range(3)]
    builder = glb.Builder()

    def texture_for(slot):
        if slot >= len(slots) or slots[slot] is None:
            return None
        _, w, h, rgba = c.image(slots[slot])
        return slots[slot], pvr.png_bytes(w, h, rgba), any(rgba[i] != 255 for i in range(3, len(rgba), 4))

    order = rig.add_skinned_tree(builder, blob, c.objects, tree, texture_for, name)
    rig.add_motions(builder, nodes, motions, {o.addr: node for o, node in order})
    named(builder, [key for key, _ in builder._image_index])
    builder.save(os.path.join(out_dir, "models", "skaters", "%s_face.glb" % name))
    return [m.frames for m in motions]


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    only = int(argv[argv.index("--only") + 1]) if "--only" in argv else None
    exe = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    arc = afs.Archive(os.path.join(source.folder(game), "PLAYER.AFS"))
    listing = []
    for n, member in enumerate(members(exe)):
        if only is not None and n != only:
            continue
        name = SKATERS[n]
        path, objects, count, frames, views, spot, moves = export(arc, member, name, out_dir)
        print("%-10s member %2d: %d objects, %d motions -> %s" % (name, member, objects, count, path))
        listing.append({"id": n, "member": member, "name": name, "label": LABELS[n], "file": "models/skaters/%s.glb" % name,
                        "motions": frames, "hull": hull(arc.read(member)), "points": points(arc.read(member)), "cameras": views, "back": spot,
                        "tricks": moves, "face": face(arc, member, name, out_dir),
                        "streak": streak(play.Character(arc.read(member), arc.read(member + 1)), name, out_dir),
                        "looks": looks(play.Character(arc.read(member), arc.read(member + 1)), name, out_dir)})
    if only is None:
        with open(os.path.join(out_dir, "skaters.json"), "w") as f:
            json.dump({"skaters": listing}, f, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
