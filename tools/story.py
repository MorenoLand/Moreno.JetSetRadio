"""Export the scenes of the story: the talks of the DJ, the comic strips and the films between the chapters (DEMO01 .. DEMO35).

    python tools/story.py [--game DIR] [--exe DIR] [--out DIR] [--scene N ...]

Member 0 of DEMOnn.AFS is a data block at 0x8C800000, member 1 holds its pictures. The block starts with

    u32 pointer to the commands, u32 pointer to the shots, u32 pointer to the texture lists

A shot is {camera, light, objects}: the camera {record, motion}, two lights {light, light} and a list of pointers to objects

    u32 tree, u32 motion or 0, u32 texture list or 0 (the last one stays), u32 flags

    flags  0x01 one light and ambient, 0x02 two colours with a hard edge between them, 0x08 casts a shadow along the light,
           0x20 like 0x01 with strips that reflect their texture, 0x10 the motion starts again at its end,
           0x40 0x80 0x100 a wall with the small, large or extra large graffiti of the player

A light is a direction (three floats), its strength, the ambient part and a colour; the second one of a pair has a colour for the
dark side as well. The commands are records of 28 bytes {type, shot, frame, ...}: 4 is a line of text {pointer, frames, language},
13 starts a voice {number}, 16 ends the list. `$n` breaks a line.

Which picture is in a slot of a texture list is in the executable: per scene a list of pairs {{list, count}, addresses}, in the
order of the lists of the block, each address the place of a picture when member 1 is loaded at 0x8C800000. So are the voice
of every shot (a member of SND_DJTALK.AFS) and what a scene belongs to and leads to.

Writes <out>/models/story_NN.glb (a node for every object of every shot, one animation for each shot) and <out>/story/NN.json,
<out>/story.json with the table of the scenes, and the voices to <out>/audio/voices/dj_NNN.ogg.
"""
import json
import math
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import extract
import glb
import motion
import ninja
import program
import pvr
import recipe
import rig
import source

BASE = 0x8C800000
LANGUAGES = ["jp", "en", "de", "fr", "es"]
FPS = 30.0
TURN = 2.0 * math.pi / 65536.0
SCENES = 35
VOICES = 0x854AC0
TEXTURES = 0x854BF0
TABLE = 0x8DDB18
RECORD = 0x4C
KINDS = {0x01: "lit", 0x02: "toon", 0x08: "volume", 0x20: "glass"}


def words(blob, at, count):
    return source.unpack_from("%dI" % count, blob.data, at - blob.base)


def pointers(blob, at):
    out = []
    while blob.u32(at):
        out.append(blob.u32(at))
        at += 4
    return out


def texture_lists(exe, blob, table, number, pictures):
    """{list header: [index of the picture in each slot]}"""
    start = {found[0]: i for i, found in enumerate(pvr.locate(pictures))}
    at, pair, out = table, exe.i32(TEXTURES + 4 * number)[0], {}
    while blob.u32(at):
        record, addresses = exe.i32(pair, 2)
        count = exe.i32(record + 4)[0]
        out[blob.u32(at)] = [start[a + (1 << 32) - BASE] for a in exe.i32(addresses, count)]
        at, pair = at + 8, pair + 8
    return out


def light(blob, at):
    x, y, z, strength, ambient = source.unpack_from("5f", blob.data, at - blob.base)
    color, shade = words(blob, at + 0x14, 2)
    length = math.sqrt(x * x + y * y + z * z) or 1.0
    split = lambda c: [c >> 16 & 255, c >> 8 & 255, c & 255]
    return {"way": [round(v / length, 6) for v in (x, y, z)], "strength": round(strength, 4), "ambient": round(ambient, 4),
            "color": split(color), "shade": split(shade)}


def channels_of(m, order, loops, length):
    """The channels of a motion for the nodes of a tree, one value per frame of the shot."""
    out = []
    for (o, node), entry in zip(order, m.entries):
        frames = [f % m.frames if loops else min(f, m.frames - 1) for f in range(length)]
        if "pos" in entry:
            out.append((node, "translation", [entry["pos"][f] for f in frames]))
        if "ang" in entry:
            turns, last = [], None
            for a in entry["ang"]:
                q = ninja.quaternion(ninja.rotation_matrix([v * TURN for v in a], o.flags))
                last = tuple(-x for x in q) if last is not None and sum(x * y for x, y in zip(q, last)) < 0 else q
                turns.append(last)
            out.append((node, "rotation", [turns[f] for f in frames]))
        if "scl" in entry:
            out.append((node, "scale", [entry["scl"][f] for f in frames]))
    return out


def export_scene(exe, game, out_dir, number):
    root = source.folder(game)
    name = "DEMO%02d.AFS" % (number + 1)
    archive = afs.Archive(os.path.join(root, name))
    blob = ninja.Blob(archive.read(0), BASE)
    objs = ninja.find_objects(blob)
    pictures = extract.Pictures(root)
    commands, shots, table = words(blob, BASE, 3)
    lists = texture_lists(exe, blob, table, number, archive.read(1))
    builder = glb.Builder()
    result = {"shots": [], "lines": [], "talks": []}
    slots, bare = [], 0
    voices = exe.i32(exe.i32(VOICES + 4 * number)[0], len(pointers(blob, shots)))
    for n, shot in enumerate(pointers(blob, shots)):
        camera, lights, objects = words(blob, shot, 3)
        path = motion.read_camera(blob, blob.u32(camera + 4))
        entries = [words(blob, p, 4) for p in pointers(blob, objects)]
        length = max([path.frames] + [blob.u32(m + 4) for _, m, _, _ in entries if m])
        channels, listing, moves = [], [], []
        for k, (tree, move, textures, flags) in enumerate(entries):
            slots = lists[textures] if textures else slots
            kind = next(v for bit, v in KINDS.items() if flags & bit)
            if not any(o.model for o, _ in ninja.tree_nodes(objs, tree)):
                continue        # a camera target or another helper without a model

            def texture_for(slot):
                nonlocal bare
                if slot >= len(slots):
                    bare += 1
                    return None
                png, alpha = pictures.get(name, 1, slots[slot])
                return (name, slots[slot]), png, alpha

            def style(p):
                if p.volume or kind == "volume":
                    return "volume" if p.volume and kind == "volume" else None
                see = "" if p.blend is None else " add" if p.blend[1] == 1 else " mix"
                own = p.ignore_light and kind != "lit"
                bare_corner = " painted" if any(c is not None for c in p.colors) else " flat" if None in p.normals else ""
                return ("glass mirror" if kind == "glass" and p.mirror >= 0 else kind) + (" own" if own else " dark" if kind == "glass" and p.ignore_ambient else "") + bare_corner + see

            label = "shot%d_%d" % (n, k)
            order = rig.add_skinned_tree(builder, blob, objs, tree, texture_for, label, style=style, kind=kind)
            if move:
                m = motion.read_keyed(blob, move, len(order))
                channels += channels_of(m, order, flags & 0x10, length)
                moves.append(([node for _, node in order], m, flags & 0x10))
            listing.append({"node": label, "kind": kind})
            if flags & 0x1C0:
                listing[-1]["wall"] = 0 if flags & 0x40 else 1 if flags & 0x80 else 2
        if channels:
            with recipe.Note(builder) as note:
                builder.add_animation("shot%d" % n, channels, FPS)
                note.step = recipe.shot(builder, "shot%d" % n, length, moves)
        pair = [light(blob, p) for p in words(blob, lights, 2)]
        result["shots"].append({
            "frames": length, "voice": voices[n], "light": pair[0], "toon": pair[1], "objects": listing,
            "position": [[f] + [round(x, 4) for x in v] for f, v in path.position],
            "target": [[f] + [round(x, 4) for x in v] for f, v in path.target],
            "roll": [[f, round(a * TURN, 6)] for f, a in path.roll], "fov": [[f, round(a * TURN, 6)] for f, a in path.fov]})
    at = blob.u32(commands)
    while blob.u32(at) != 16:
        kind, shot, frame, text, length, language, _ = words(blob, at, 7)
        if kind == 4:
            raw = blob.data[text - BASE:blob.data.index(b"\0", text - BASE)]
            result["lines"].append({"shot": shot, "start": frame, "frames": length, "lang": LANGUAGES[language],
                                    "text": raw.decode("shift_jis" if language == 0 else "latin-1", errors="replace").replace("$n", "\n")})
        elif kind == 13:
            result["talks"].append([shot, frame, text])
        else:
            raise ValueError("%s: command %d is not known" % (name, kind))
        at += 28
    # the releases have some of these blocks at different addresses: what a shot is made of goes by its number and that of the object
    spots = {n: [int(v) for v in step[3][4:].split("_")] for n, step in enumerate(builder.steps) if step[0] == "body"}
    for n, step in enumerate(builder.steps):
        if step[0] == "body":
            step[2] = spots[n]
        elif step[0] == "shot":
            step[3] = [[body, place, spots[body], loops] for body, place, _, loops in step[3]]
    model = os.path.join(out_dir, "models", "story_%02d.glb" % (number + 1))
    builder.save(model)
    folder = os.path.join(out_dir, "story")
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, "%02d.json" % (number + 1)), "w", encoding="utf8") as f:
        json.dump(result, f, separators=(",", ":"))
    print("%s: %d shots, %d objects, %d lines, %d strips without a picture, %.1f MB" % (name, len(result["shots"]),
          sum(len(s["objects"]) for s in result["shots"]), len(result["lines"]), bare, os.path.getsize(model) / 1e6))
    return {v for v in voices if v >= 0} | {t[2] for t in result["talks"]}


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    game, out = option("--game", "build/xbla"), option("--out", "assets")
    exe = program.Program(os.path.join(option("--exe", "build/exe"), "jetsetradio.exe"))
    chosen = [int(a) - 1 for a in argv[argv.index("--scene") + 1:] if a.isdigit()] if "--scene" in argv else range(SCENES)
    voices = set()
    for number in chosen:
        voices |= export_scene(exe, game, out, number)
    talks = afs.Archive(os.path.join(source.folder(game), "SND_DJTALK.AFS"))
    os.makedirs(os.path.join(out, "audio", "voices"), exist_ok=True)
    for voice in sorted(voices):
        with open(os.path.join(out, "audio", "voices", "dj_%03d.ogg" % voice), "wb") as f:
            f.write(talks.read(voice))
    scenes = []
    for number in range(SCENES):
        head = exe.i32(TABLE + RECORD * number, 4)
        after, flags = exe.i32(TABLE + RECORD * number + 0x44, 2)
        scenes.append({"area": head[1], "chapters": head[2], "order": head[3], "next": after + 1 if after >= 0 else 0,
                       "skip": bool(flags & 1), "mission": bool(flags & 2)})
    with open(os.path.join(out, "story.json"), "w") as f:
        json.dump(scenes, f, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
