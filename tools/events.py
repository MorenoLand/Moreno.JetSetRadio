"""Export the scenes the missions play inside a stage.

    python tools/events.py [--game DIR] [--exe DIR] [--out DIR]

`EVENT.AFS` has a pair of members per scene: a data block at 0x8C900000 and its pictures. The block starts with three lists of
commands, records of five words {command, four values}: what is loaded, the scene, and what is done at its end. 1 waits a number of
ticks, 2 until a tick of the scene, 100 ends a list. Which pair a scene is and which member has its pictures is in the executable.

A way is {pointer, frames} to {places, turns, scales, three counts} with one key {frame, x, y, z} per frame. The pictures of the
models a scene brings along are bound by pairs {list, addresses}, an address being the place in the member loaded at 0x8CDA0000.

Writes <out>/events.json and, per scene, <out>/models/events/ with its figures (tools/enemies.py) and models, each with the motions
the scene gives it. The volumes that cast the shadows of its figures are left out: the light does that. Needs <out>/missions.json, which says the scenes that are played.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import enemies
import extract
import glb
import motion
import motions
import ninja
import play
import program
import pvr
import rig

BASE, PICTURES_BASE = 0x8C900000, 0x8CDA0000
PAIRS, PICTURES = 0x825C30, 0x825DF0
STARTS, GETS_READY = 14, 28             # the events of a mission that name a scene
JOINS, JOINERS = 0x8FE1A4, 15           # the scene of everybody who can join, in jetsetradio.exe
LANGUAGE = 1                            # of the texts: 0 Japanese, 1 English, 2 German, 3 French, 4 Spanish
LAST_STAGE = {0x5A, 0x67}               # the last stage starts these by itself (FUN_00450830)
CAMERA, FIGURE, WAY, HOLDS, ROUND = 0x07, 0x21, 0x24, 0x26, 0x28
MODEL, MODEL_WAY, MODEL_HOLDS, MODEL_ROUND, MODEL_GONE, BINDS = 0x2D, 0x2F, 0x31, 0x34, 0x38, 0x56
SKATER_WAY, SKATER_MOTION, STREAM, END = 0x3B, 0x3D, 0x5D, 100
SWAYS, SAYS, NAMED, NAMES, JOINER_WAY = 0x08, 0x15, 0x18, range(0x18, 0x1F), 0x48
CASTS = 0x04                            # the state of a model that is only the shadow of a figure
TURNS_PICTURES = 0x40                   # the state of a model that goes through its pictures
FLOATS = (0x3A, 0x5B, 0x5C, 0x5E)       # their values may be numbers with a fraction


def commands(blob, at):
    out = []
    while not out or out[-1][0] != END:
        out.append(list(struct.unpack_from(">5I", blob.data, at - blob.base)))
        at += 20
    return out


def value(word, fractions):
    whole = word - (1 << 32) if word >> 31 else word
    return whole if not fractions or abs(whole) < 0x10000 else round(struct.unpack(">f", struct.pack(">I", word))[0], 4)


def way(blob, at):
    head, frames = struct.unpack_from(">2I", blob.data, at - blob.base)
    *lists, places, turns, scales = struct.unpack_from(">6I", blob.data, head - blob.base)
    read = lambda p, n, form: [list(struct.unpack_from(form, blob.data, p - blob.base + 16 * i + 4)) for i in range(n)] if p else []
    rounded = lambda rows: [[round(v, 4) for v in row] for row in rows]
    return {"frames": frames, "places": rounded(read(lists[0], places, ">3f")), "turns": read(lists[1], turns, ">3i"),
            "scales": rounded(read(lists[2], scales, ">3f"))}


def camera(blob, state, moves):
    path = motion.read_camera(blob, moves)
    eye, look, roll, wide = blob.f32s(state, 3), blob.f32s(state + 12, 3), *struct.unpack_from(">2i", blob.data, state - blob.base + 24)
    keys = lambda rows: [[round(v, 4) for v in row[1]] if isinstance(row[1], tuple) else row[1] for row in rows]
    return {"eye": [round(v, 4) for v in eye], "look": [round(v, 4) for v in look], "roll": roll, "wide": wide, "frames": path.frames,
            "eyes": keys(path.position), "targets": keys(path.target), "rolls": keys(path.roll), "wides": keys(path.fov)}


def bound(blob, at, pack):
    """{list of pictures: [number of the picture in each slot]}"""
    places, out = {found[0]: n for n, found in enumerate(pvr.locate(pack))}, {}
    while blob.u32(at):
        lists, addresses = blob.u32(at), blob.u32(at + 4)
        out[lists] = [places[blob.u32(addresses + 4 * n) - PICTURES_BASE] for n in range(blob.u32(lists + 4))]
        at += 8
    return out


class Exporter:
    def __init__(self, game, exe, out_dir):
        root = os.path.join(game, "DATA_BE", "JETRADIO")
        self.image = program.Program(os.path.join(exe, "jetsetradio.exe"))
        self.scenes, self.packs = afs.Archive(os.path.join(root, "EVENT.AFS")), afs.Archive(os.path.join(root, "ENEMY.AFS"))
        self.out_dir, self.game, self.exe = out_dir, game, exe
        for part in ("models", "images"):
            os.makedirs(os.path.join(out_dir, part, "events"), exist_ok=True)

    def poses(self, blob, at):
        """A motion of the skater as [part][frame] of its channels; every skater has the same parts."""
        archive, member = afs.Archive(os.path.join(self.game, "DATA_BE", "JETRADIO", "PLAYER.AFS")), motions.member_of(self.exe, 0)
        skater = play.Character(archive.read(member), archive.read(member + 1))
        nodes = ninja.tree_nodes(skater.objects, skater.trees[0])
        found = motion.read(blob, at, len(nodes))
        turned = lambda o, a: [round(v, 5) for v in ninja.quaternion(ninja.rotation_matrix([v * rig.TURN for v in a], o.flags))]
        return {"frames": found.frames, "parts": [dict({k: [[round(v, 4) for v in row] for row in e[k]] for k in ("pos", "scl") if k in e},
                                                       **({"rot": [turned(o, a) for a in e["ang"]]} if "ang" in e else {})) for (o, _), e in zip(nodes, found.entries)]}

    def save(self, file, builder, nodes, moves, index):
        rig.add_motions(builder, nodes, moves, index)
        builder.save(os.path.join(self.out_dir, file))
        return {"file": file, "frames": [m.frames for m in moves]}

    def scene(self, number):
        blob = ninja.Blob(self.scenes.read(2 * self.image.i32(self.image.i32(PAIRS + 4 * number)[0] + 4)[0]), BASE)
        table = self.image.i32(PICTURES + 4 * number)[0]
        pack = self.scenes.read(self.image.i32(table + 4)[0]) if table else b""
        objects = ninja.find_objects(blob)
        lists = [commands(blob, blob.u32(BASE + 4 * n)) for n in range(3)]
        pictures = next((bound(blob, c[1], pack) for c in lists[0] if c[0] == BINDS), {})
        decoded = [(n, pvr.png_bytes(t[3], t[4], pvr.decode(t[1], t[2], t[3], t[4], t[5])), t[1] != 1) for n, t in enumerate(pvr.iter_textures(pack))]
        ways, cameras, skater, figures, models, slots, own, states = [], [], [], {}, {}, {}, {}, []
        place = lambda known, key: known.index(key) if key in known else known.append(key) or len(known) - 1
        for steps in lists:
            casts = set()
            for step in list(steps):
                if step[0] == MODEL:
                    casts = casts | {step[1]} if step[4] & CASTS else casts - {step[1]}
                if MODEL <= step[0] <= MODEL_GONE and step[1] in casts:
                    steps.remove(step)
        for steps in lists:
            # the lines and the names are there in every language
            steps[:] = [s for s in steps if (s[0] != SAYS or s[4] == LANGUAGE) and (s[0] not in NAMES or max(s[0] - 0x19, 0) == LANGUAGE)]
        for step in lists[0] + lists[1] + lists[2]:
            op, a, b, c, d = step
            if op == SAYS or op in NAMES:
                raw = blob.data[c - blob.base:]
                step[:] = [min(op, NAMED), a, b, raw[:raw.index(0)].decode("shift_jis" if LANGUAGE < 2 else "latin-1"), d - (1 << 32) if d >> 31 else d]
                continue
            if op == FIGURE:
                slots[b] = figures.setdefault(a, [])
            elif op == MODEL:
                own[a] = models.setdefault((b, c), [])
                step[2:4] = [list(models).index((b, c)), 0]
                states += [d] * (len(models) - len(states))
            elif op in (CAMERA, SWAYS):
                step[1:3] = [place(cameras, (a, b)), 0]
            elif op in (WAY, MODEL_WAY):
                step[2] = place(ways, b)
            elif op in (SKATER_WAY, JOINER_WAY):
                step[1] = place(ways, a)
            elif op == STREAM:
                step[1:3] = [place(ways, a), place(ways, b)]
            elif op == SKATER_MOTION:
                step[1] = place(skater, a)
            elif op in (HOLDS, ROUND):
                step[2] = place(slots[a], b)
            elif op in (MODEL_HOLDS, MODEL_ROUND):
                step[2] = place(own[a], b)
            step[1:] = [value(v, op in FLOATS) for v in step[1:]]
        out = {"steps": lists, "ways": [way(blob, at) for at in ways], "cameras": [camera(blob, *at) for at in cameras], "figures": {}, "models": [], "skater": [self.poses(blob, at) for at in skater]}
        for kind, moves in figures.items():
            builder, _, nodes, index = enemies.figure(self.image, self.packs, kind)
            found = [motion.read(blob, at, len(nodes)) for at in moves]
            out["figures"][kind] = self.save("models/events/%02d_%s.glb" % (number, enemies.KINDS[kind][0]), builder, nodes, found, index)
        for n, ((root, textures), moves) in enumerate(models.items()):
            builder, nodes, used = glb.Builder(), ninja.tree_nodes(objects, root), pictures.get(textures, [])
            order = rig.add_skinned_tree(builder, blob, objects, root, lambda t: decoded[used[t]] if t is not None and 0 <= t < len(used) else None, "model%d" % n)
            found = [motion.read(blob, at, len(nodes)) or motion.read_keyed(blob, at, len(nodes)) for at in moves]
            out["models"].append(self.save("models/events/%02d_model%d.glb" % (number, n), builder, nodes, found, {o.addr: node for o, node in order}))
            if states[n] & TURNS_PICTURES:
                out["models"][-1]["pictures"] = ["images/events/%02d_%d.png" % (number, t) for t in used]
                for t in used:
                    with open(os.path.join(self.out_dir, "images", "events", "%02d_%d.png" % (number, t)), "wb") as f:
                        f.write(decoded[t][1])
        return out


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    out_dir = option("--out", "assets")
    with open(os.path.join(out_dir, "missions.json")) as f:
        missions = json.load(f)["data"]
    wanted = sorted({int(e[1]) for m in missions if m for e in m["events"] if int(e[0]) in (STARTS, GETS_READY)} | LAST_STAGE)
    exporter, listing = Exporter(option("--game", "build/xbla"), option("--exe", "build/exe"), out_dir), {}
    joins = program.Program(os.path.join(option("--exe", "build/exe"), "jetsetradio.exe")).i32(JOINS, JOINERS)
    for number in wanted + sorted({n for n in joins if n > 0}):
        listing[number] = exporter.scene(number)
        print("scene %3d: %d figures, %d models, %d ways, %d cameras" % (number, len(listing[number]["figures"]), len(listing[number]["models"]),
                                                                        len(listing[number]["ways"]), len(listing[number]["cameras"])))
    listing["joins"] = {who: number for who, number in enumerate(joins) if number > 0}
    with open(os.path.join(out_dir, "events.json"), "w") as f:
        json.dump(listing, f, separators=(",", ":"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
