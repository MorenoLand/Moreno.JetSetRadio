"""Export the menu screens: title, garage, loading and the in-game display.

    python tools/interface.py [--game DIR] [--exe DIR] [--out DIR]

Writes, under the assets folder:

    models/title.glb, models/loading.glb, models/garage.glb    the 3D parts, as node hierarchies with animations
    ui/<screen>_<n>.png                                         texture sheets of the 2D parts
    screens.json                                                what goes where (see below)

Where each piece is used comes from the code that draws the screen, which is described in docs/screens.md. The
addresses of the tables that code reads are collected as constants here.
"""
import json
import os
import struct
import sys
import unicodedata

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import extract
import glb
import letters
import motion
import ninja
import program
import rig
import scene
import texbind

# --- garage (see docs/screens.md) ----------------------------------------------------------------------------
GARAGE_BASE = 0x8C800000
GARAGE_HOST = 0x20800000
GARAGE_ROOM_LIST = 0x82D62650        # patch array: texture list of the room
GARAGE_SHADOWS = 0x238                # the bodies that cast their shadows, by character; 10 to 13 have none (0x8F65DC)
GARAGE_OBJECTS = 0x82D7CDFC          # per character: slot of its tree
GARAGE_PLACEMENTS = 0x82D7CDC0       # slot of its object record (where it stands)
GARAGE_LISTS = 0x82D7CD48            # patch array: texture list of the character
GARAGE_IDLE_A = 0x82D7CEB0           # slots of the two idle motions
GARAGE_IDLE_B = 0x82D7CEEC
GARAGE_CAMERA_POSITION = 0x82CEB368  # per selection slot: slot of an object record (camera position)
GARAGE_CAMERA_TARGET = 0x82CEB3A4
GARAGE_ORDER = 0x82CEB3E0            # per character: its selection slot
GARAGE_PLATES = 0x82CEB2F0           # per character: slot of its name plate sprite
GARAGE_TAGS = 0x82CEB32C             # per character: slot of its small name tag sprite
GARAGE_SHEET_LIST = 0x82D62890       # patch array: the six garage sheets
CHARACTERS = 15
GARAGE_MAIN_PATHS = (0x08, 0x0C)     # the camera along the stops of the first screen, the second one while the other town is new
GARAGE_CHALLENGE_PATH = 0x19C
GARAGE_CHALLENGE_PLACE = 0x9C        # where the one stands who wants to join
GARAGE_GREETING = 0x2BC              # per character: the motion after the choice and the camera that goes with it
GARAGE_GREETING_PATH = 0x314
GARAGE_DANCE = 0x2E8
GARAGE_GUESTS = {"uptown": (0x82D62644, 0x264, 0), "guest_a": (0x82D62724, 0xA0, 0xAC), "guest_b": (0x82D6273C, 0xA4, 0xB0),
                 "guest_c": (0x82D6262C, 0xA8, 0xB4)}          # what else can be in the room: texture list, tree, motion
GARAGE_GUEST_PLACE = 0x98            # where the first two guests are, a little beside this record
GARAGE_WAITING = 0x1C0               # the notice over the map while somebody wants to join
GARAGE_TEXTS = 0x34C
GARAGE_RADIO, GARAGE_DIAL_TURN = {"radio": (0x82D62748, 0x340), "dial": (0x82D62754, 0x344)}, 0x348
SONG_NAMES, SONG_ARTISTS, SONGS = 0x860FA0, 0x861018, 27
GARAGE_PICTURES = (0x360, 0x364, 0x368, 0x36C, 0x370, 0x374, 0x384, 0x388, 0x38C, 0x390, 0x3A0, 0x3A4, 0x3DC, 0x414, 0x418, 0x474, 0x478, 0x47C, 0x480,
                   0x488, 0x49C, 0x4A4, 0x4B8, 0x4BC, 0x4C0, 0x4C4, 0x4C8, 0x4CC, 0x4D0, 0x4D4, 0x4D8, 0x4DC, 0x4E0, 0x4E4)
# the signs of the two maps: slot of the place, of the tree and of its motion
MARKS = {"town": ((0xB8, 0x140, 0x170), (0xBC, 0x144, 0x174), (0xC0, 0x144, 0x174), (0xC4, 0x150, 0x180), (0xD4, 0x148, 0x178), (0xD8, 0x148, 0x178),
                  (0xDC, 0x148, 0x178), (0xE0, 0x150, 0x180), (0xF0, 0x14C, 0x17C), (0xF4, 0x14C, 0x17C), (0xF8, 0x14C, 0x17C), (0xFC, 0x150, 0x180),
                  (0x100, 0x150, 0x180), (0x110, 0x150, 0x180), (0xC8, 0x158, 0x188), (0xD0, 0x15C, 0x18C), (0xCC, 0x160, 0x190), (0xE4, 0x158, 0x188),
                  (0xEC, 0x15C, 0x18C), (0xE8, 0x160, 0x190), (0x104, 0x158, 0x188), (0x10C, 0x15C, 0x18C), (0x108, 0x160, 0x190), (0x138, 0x164, 0x194)),
         "uptown": ((0x114, 0x150, 0x180), (0x124, 0x150, 0x180), (0x118, 0x158, 0x188), (0x11C, 0x15C, 0x18C), (0x120, 0x160, 0x190), (0x128, 0x158, 0x188),
                    (0x12C, 0x15C, 0x18C), (0x130, 0x160, 0x190), (0x134, 0x168, 0x198))}

# --- title ---------------------------------------------------------------------------------------------------
TITLE_BASE = 0x8CF00000
RECORDS_BASE, RECORDS_HOST, RECORDS_TABLES = 0x8CF00000, 0x20F00000, 0x82CEC5C0
TITLE_TREES = (0x04, 0x08, 0x0C, 0x10)
TITLE_MOTIONS = (0x14, 0x18, 0x1C, 0x20)
TITLE_CAMERA_PATH = 0x00
TITLE_CAMERA_SETUP = 0x24
TITLE_TREE_LIST = 0x82D8FF6C          # patch array used for the trees
TITLE_SHEET_LIST = 0x82D8FF4C         # record used for the sprites

# --- loading -------------------------------------------------------------------------------------------------
LOADING_BASE = 0x8CF70000
MARKS_BASE = 0x8C900000                 # the screens of the graffiti: slots of the names, of the pairs title and artist, of the texts and of the pictures
GRAFFITI_NAMES, GRAFFITI_TITLES, GRAFFITI_TEXTS, GRAFFITI, GRAFFITI_WORDS = 0x04, 0x08, 0x0C, 0x6F, 0x48
SIGNS = 1                               # the sheet of the wide letters and the buttons
GRAFFITI_PICTURES = (0x14, 0x18, 0x1C, 0x20, 0x24, 0x28, 0x2C, 0x30, 0x34, 0x38, 0x3C, 0x40, 0x44, 0x48, 0x4C, 0x50, 0x54, 0x58, 0x5C, 0x64, 0x68, 0x6C, 0x70, 0x74, 0x78, 0x7C, 0x80, 0x84, 0x88, 0x8C, 0x90,
                     0x94, 0x98, 0x9C, 0xA0, 0xA4, 0xA8, 0xAC, 0xB0, 0xB4, 0xB8, 0xBC, 0xC0, 0xC4, 0xC8, 0xCC, 0xD0, 0xD4, 0xD8, 0xDC, 0xE0, 0xE8, 0xEC, 0xF0, 0xF4, 0xF8, 0xFC, 0x100, 0x104, 0x108, 0x10C, 0x110, 0x114, 0x118, 0x120, 0x124, 0x128, 0x12C, 0x130, 0x134, 0x13C, 0x140, 0x144, 0x148, 0x14C, 0x154, 0x158, 0x15C, 0x160, 0x164, 0x168, 0x16C, 0x170, 0x174, 0x17C)
GRAFFITI_ASIDE = [736.0, -235.0]        # a part beside the screen that most of the pictures begin with
GRAFFITI_MARKER, GRAFFITI_THUMBS = 0x00, 0xA4      # the tree at the place of the next letter; a pattern of the first of two sheets
LOADING_FOV = 0x3C71
LOADING_DISTANCE = 80.0

HUD_BASE = 0x8C980000
# the pictures of the heads-up display: slots of the pointer table at the start of the archive
HUD_PICTURES = {"frame": [0x214], "can_big": [0x228], "can": [0x22C], "box": [0x234], "sign": [0x238], "lamp": [0x23C],
                "score": range(0x278, 0x2A0, 4), "clock": range(0x2A0, 0x2CC, 4),
                "points": range(0x248, 0x270, 4), "plus": [0x274],       # what a gesture is worth, and the sign of the extra (0x8FE414, 0x8FE48C)
                "times": [0x270]}      # and the one of a trick that counts more than once
# the solid titles of the display: slot of the tree, slots of its motions
HUD_TITLES = {"cleared": (0x70, 0xAC), "time_up": (0x94, 0xD8), "you_won": (0xA4, 0xE0), "game_over": (0x78, 0xB4), "time_over": (0x98, 0xD4),
              "you_lost": (0x84, 0xAC), "retry": (0x90, 0xCC, 0x100), "to_garage": (0x7C, 0xB8, 0xF0), "to_menu": (0x9C, 0xE8, 0x104),
              "new_record": (0x1DC, 0x1E0), "count_0": (0x1BC, 0x1C0), "count_1": (0x1C4, 0x1C8), "count_2": (0x1CC, 0x1D0),
              "count_3": (0x1D4, 0x1D8), "rank_0": (0xA8, 0xE4, 0x10C), "rank_1": (0x88, 0xC4, 0xF8), "rank_2": (0x74, 0xB0, 0xEC),
              "rank_3": (0xA0, 0xDC, 0x108), "rank_4": (0x8C, 0xC8, 0xFC), "rank_5": (0x80, 0xBC, 0xF4),
              # the arrow to where he has to go and what is written under it, by its state (0x8FE2D4, 0x8FE2EC)
              "sign_arrow": (0x48, 0x4C), "sign_0": (0x54, 0x58), "sign_1": (0x60, 0x64), "sign_2": (0x68, 0x6C)}
HUD_TEXTS = 0x1E4                       # slot of a list of thirteen texts
# the sheet of the pause: a board by stage that unfolds, what lies on all of them, the pieces of the maps and the marks on them (FUN_004CB450)
HUD_SHEET = {"board_0": (0x110, 0x114), "board_1": (0x120, 0x11C), "board_2": (0x118, 0x124), "board_3": (0x128, 0x12C), "board_4": (0x130, 0x134),
             "board_5": (0x138, 0x13C), "band": (0x158, 0x15C), "volume": (0x164, 0x168), **{"map_%02x" % slot: (slot,) for slot in range(0x08, 0x48, 4)},
             "me": (0x00,), "other": (0x04,), "rival_0": (0x194, 0x198), "rival_1": (0x19C, 0x1A0), "rival_2": (0x1A4, 0x1A8), "enemy": (0x188, 0x18C),
             "captain": (0x180, 0x184), "helicopter": (0x1AC, 0x1B0), "spot": (0x190,)}
TASKS = 23                              # of the practice: a picture each, one that lies on all of them with their motions, and the one of a task that is done (0x908D40, 0x908DA8)
TASK_SHEET = {**{"task_%02d" % n: (0x20 + 4 * n, 0x84 + 4 * n) for n in [*range(TASKS), TASKS + 1]}, "task_all": (0x20 + 4 * TASKS, *range(0x84, 0x84 + 4 * TASKS, 4))}
LESSON_BASE, LESSON_SHEET, LESSON_PART = 0x8C9F0000, {"lesson": (0x08, 0x18), **TASK_SHEET}, 0x8FF728      # the sheet of the lessons: only the third part is drawn (FUN_004CAE10)
SHEETS, SHEET_PARTS = 0x8FE51C, {3: "board", 4: "band", 2: "volume"}       # by stage: the parts of the sheet, those of other kinds are not drawn (FUN_004CA020)
MAPS, MAP_COUNTS = 0x8FF054, (5, 5, 6, 1, 1, 1)                            # by stage: the maps of its districts and of all of it


def sheet_files(sc, header, name, out_dir):
    """Write the textures a list header is bound to; returns {slot: path relative to the assets folder}."""
    slots = sc.bindings.choose(header, "")
    files = {}
    os.makedirs(os.path.join(out_dir, "ui"), exist_ok=True)
    for slot, bound in sorted(slots.items()):
        png, _ = sc.png(bound[:3])
        rel = "ui/%s_%d.png" % (name, slot)
        with open(os.path.join(out_dir, rel), "wb") as f:
            f.write(png)
        files[slot] = rel
    return files


def sprite_json(s, sheets):
    sheet = sheets.get(s["texture"])
    return {"sheet": sheet, "x": s["x"], "y": s["y"], "w": s["w"], "h": s["h"], "pivot": s["pivot"],
            "uv": s["uv"], "colors": s["colors"], "attributes": s["attributes"], "header": s["header"]}


def export_garage(game, exe, bindings, pictures, out_dir):
    sc = scene.Scene(game, bindings, pictures, "E_GARAGE.AFS", 1, GARAGE_BASE, scene.LANGUAGE)

    def slot_value(address):
        if not GARAGE_HOST <= address < GARAGE_HOST + 0x1000:
            return 0
        return sc.blob.u32(GARAGE_BASE + (address - GARAGE_HOST))

    def table(va, n=CHARACTERS):
        return [slot_value(sc.exe(va + 4 * i)) for i in range(n)]

    def record(p):
        if not p or not sc.blob.has(p, 4):
            return None
        pos = sc.blob.f32s(p + 8, 3)
        rot = struct.unpack_from(">3i", sc.data, p + 0x14 - GARAGE_BASE)
        return list(pos), [a * scene.TURN for a in rot]

    slots_of = lambda patch: bindings.choose(sc.exe(patch), "GARAGE")
    builder = glb.Builder()
    info = {"characters": [], "cameras": [], "plates": [], "tags": []}

    sc.add_tree(builder, sc.head(0), slots_of(GARAGE_ROOM_LIST), "room")
    beside, turned = record(sc.head(GARAGE_GUEST_PLACE))
    for name, (sheets, tree, clip) in GARAGE_GUESTS.items():
        here = clip and name != "guest_c"
        order = sc.add_tree(builder, sc.head(tree), slots_of(sheets), name, [beside[0] + 0.2, beside[1], beside[2] - 4.0] if here else None,
                            ninja.quaternion(ninja.rotation_matrix([turned[0], turned[1] + 0x444 * scene.TURN, turned[2]], 0)) if here else None)
        if clip:
            sc.animate(builder, name + "_a", order, sc.motion_at(sc.head(clip), len(order)))

    objects, places = table(GARAGE_OBJECTS), table(GARAGE_PLACEMENTS)
    for i in range(CHARACTERS):
        spot = record(places[i])
        if not objects[i] or objects[i] not in sc.objs or spot is None:
            continue
        pos, ang = spot
        rest = ninja.quaternion(ninja.rotation_matrix(ang, 0))
        order = sc.add_tree(builder, objects[i], slots_of(sc.exe(GARAGE_LISTS + 4 * i)), "char%02d" % i, pos, rest)
        if i < 10 or i == 14:
            rig.add_shadow(builder, sc.blob, sc.objs, sc.head(GARAGE_SHADOWS + 4 * min(i, 10)), [node for _, node in order], "char%02d" % i)
        idles = []
        for label, va in (("a", GARAGE_IDLE_A), ("b", GARAGE_IDLE_B)):
            m = sc.motion_at(slot_value(sc.exe(va + 4 * i)), len(order))
            if m:
                name = "char%02d_%s" % (i, label)
                sc.animate(builder, name, order, m)
                idles.append({"name": name, "frames": m.frames})
        extra = {}
        greeting = i if i < 10 else 10 if i == 14 else -1
        for label, first in (("greeting", GARAGE_GREETING), ("dance", GARAGE_DANCE)):
            m = sc.motion_at(sc.head(first + 4 * greeting), len(order)) if greeting >= 0 else None
            if m:
                sc.animate(builder, "char%02d_%s" % (i, label), order, m)
                extra[label] = m.frames
        if greeting >= 0:
            extra["greeting_path"] = sc.camera_at(sc.head(GARAGE_GREETING_PATH + 4 * greeting))
        info["characters"].append({**extra, "id": i, "node": "char%02d" % i, "position": pos, "angles": ang, "turn": rest,
                                   "slot": sc.exe(GARAGE_ORDER + 4 * i), "idle": idles})
    for i in range(CHARACTERS):
        a = record(table(GARAGE_CAMERA_POSITION)[i])
        b = record(table(GARAGE_CAMERA_TARGET)[i])
        info["cameras"].append({"position": a[0] if a else None, "target": b[0] if b else None})

    sheets = sheet_files(sc, sc.exe(GARAGE_SHEET_LIST), "garage", out_dir)
    for key, va in (("plates", GARAGE_PLATES), ("tags", GARAGE_TAGS)):
        for i in range(CHARACTERS):
            s = sc.sprite(slot_value(sc.exe(va + 4 * i)))
            info[key].append(sprite_json(s, sheets) if s else None)
    info["sprites"] = [sprite_json(s, sheets) for s in sc.sprites()]
    info["sheets"] = sheets
    info["pictures"] = {"%03x" % slot: hud_picture(sc, slot, sheets) for slot in GARAGE_PICTURES}
    info["main"] = [sc.camera_at(sc.head(slot)) for slot in GARAGE_MAIN_PATHS]
    place = record(sc.head(GARAGE_CHALLENGE_PLACE))
    info["challenge"] = {"path": sc.camera_at(sc.head(GARAGE_CHALLENGE_PATH)), "position": place[0], "turn": ninja.quaternion(ninja.rotation_matrix(place[1], 0))}
    # the songs page: a radio and its dial, which turns by a song
    radio = glb.Builder()
    for name, (sheets, tree) in GARAGE_RADIO.items():
        order = sc.add_tree(radio, sc.head(tree), slots_of(sheets), name)
    m = sc.motion_at(sc.head(GARAGE_DIAL_TURN), len(order))
    sc.animate(radio, "turn", order, m)
    radio.save(os.path.join(out_dir, "models", "radio.glb"))
    image = program.Program(os.path.join(exe, "jetsetradio.exe"))
    info["songs"] = {"frames": m.frames, "names": [[image.text(a), image.text(b)] for a, b in zip(image.i32(SONG_NAMES, SONGS), image.i32(SONG_ARTISTS, SONGS))]}
    texts = sc.head(GARAGE_TEXTS)
    info["texts"] = [bytes(sc.data[p - GARAGE_BASE:p - GARAGE_BASE + 160]).split(b"\0")[0]
                     for p in (sc.blob.u32(texts + 4 * i) for i in range(72))]
    # the names of the chapters are written with the wide letters of the first release
    info["texts"] = [unicodedata.normalize("NFKC", t.decode("cp932", "replace")) if any(c > 0x7F for c in t) else t.decode() for t in info["texts"]]
    signs, found = glb.Builder(), {}
    info["marks"] = {name: [] for name in MARKS}
    for name, rows in MARKS.items():
        for at, tree, clip in rows:
            label = "mark_%03x" % tree
            if label not in found:
                order = sc.add_tree(signs, sc.head(tree), slots_of(GARAGE_SHEET_LIST), label)
                m = sc.motion_at(sc.head(clip), len(order))
                sc.animate(signs, label + "_0", order, m)
                found[label] = [m.frames]
            info["marks"][name].append({"model": label, "at": list(sc.blob.f32s(sc.head(at) + 8, 2))})
    info["marks"]["frames"] = {name: frames[0] for name, frames in found.items()}
    sc.add_tree(signs, sc.head(GARAGE_WAITING), slots_of(GARAGE_SHEET_LIST), "waiting")

    paths = []
    for off in range(0x10, 0x4C0, 4):
        c = sc.camera_at(sc.head(off))
        if c and len(c["position"]) == c["frames"]:
            c["slot"] = off
            paths.append(c)
    info["paths"] = paths
    path = os.path.join(out_dir, "models", "garage.glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    builder.save(path)
    signs.save(os.path.join(out_dir, "models", "marks.glb"))
    return info


def export_records(game, bindings, pictures, out_dir):
    """The parts of the records page, a file each: they are shown, moved and played one by one (FUN_00480D30)."""
    sc = scene.Scene(game, bindings, pictures, "E_SYSOPTION.AFS", 1, RECORDS_BASE, scene.LANGUAGE)
    slots = bindings.choose(next(h for h, s in bindings.slots.items() if any(c[0] == "SYSOPTION.AFS" for cs in s.values() for c in cs)), "SYSOPTION")
    words = struct.unpack_from(">132I", bindings.image, RECORDS_TABLES - texbind.BASE)
    floats = struct.unpack_from(">132f", bindings.image, RECORDS_TABLES - texbind.BASE)
    rows = lambda first, count: [w - RECORDS_HOST for w in words[first:first + count]]
    info = {"ground": rows(0, 1), "opening": rows(2, 17), "groups": rows(38, 5), "tabs": rows(64, 20), "single": rows(50, 3), "double": rows(54, 4),
            "scroll": list(floats[59:64]), "first": list(words[85:90]), "faces": rows(112, 16), "arrows": [0x194, 0x19C], "frames": {}}
    clips = {}
    for trees, motions in ((info["opening"], rows(20, 17)), (info["groups"], rows(44, 5)), (info["tabs"], rows(90, 20)), (info["arrows"], [0x198, 0x1A0])):
        for tree, clip in zip(trees, motions):
            clips.setdefault(tree, []).append(clip)
    os.makedirs(os.path.join(out_dir, "models", "records"), exist_ok=True)
    for tree in sorted({t for key in ("ground", "opening", "groups", "tabs", "single", "double", "faces", "arrows") for t in info[key]}):
        builder = glb.Builder()
        order = sc.add_tree(builder, sc.head(tree), slots, "%03x" % tree)
        for clip in dict.fromkeys(clips.get(tree, [])):
            m = sc.motion_at(sc.head(clip), len(order))
            if sc.animate(builder, "%03x" % clip, order, m):
                info["frames"]["%03x" % clip] = m.frames
        builder.save(os.path.join(out_dir, "models", "records", "%03x.glb" % tree))
    info["clips"] = {"%03x" % tree: ["%03x" % c for c in found] for tree, found in clips.items()}
    return info


def export_title(game, bindings, pictures, out_dir):
    sc = scene.Scene(game, bindings, pictures, "E_TITLE.AFS", 0, TITLE_BASE, scene.LANGUAGE)
    builder = glb.Builder()
    header = sc.exe(TITLE_TREE_LIST)
    slots = {}
    for pack in ("TITLE", "SEGALOGO"):
        slots.update(bindings.choose(header, pack))
    info = {"trees": []}
    for n, (t, m) in enumerate(zip(TITLE_TREES, TITLE_MOTIONS)):
        root = sc.head(t)
        order = sc.add_tree(builder, root, slots, "t%d" % n)
        mot = sc.motion_at(sc.head(m), len(order))
        frames = 0
        if mot:
            sc.animate(builder, "t%d" % n, order, mot)
            frames = mot.frames
        info["trees"].append({"node": "t%d" % n, "animation": "t%d" % n if mot else None, "frames": frames})
    info["camera"] = sc.camera_at(sc.head(TITLE_CAMERA_PATH))
    setup = sc.head(TITLE_CAMERA_SETUP)
    info["setup"] = {"position": list(sc.blob.f32s(setup, 3)), "angle": sc.blob.u32(setup + 0x1C) * scene.TURN,
                     "near": sc.blob.f32(setup + 0x20), "far": sc.blob.f32(setup + 0x24)}
    sheets = sheet_files(sc, sc.exe(TITLE_SHEET_LIST), "title", out_dir)
    info["sprites"] = [sprite_json(s, sheets) for s in sc.sprites()]
    info["sheets"] = sheets
    builder.save(os.path.join(out_dir, "models", "title.glb"))
    return info


def export_loading(game, bindings, pictures, out_dir):
    sc = scene.Scene(game, bindings, pictures, "E_LOAD.AFS", 0, LOADING_BASE, scene.LANGUAGE)
    builder = glb.Builder()
    info = {"trees": [], "fov": LOADING_FOV * scene.TURN, "distance": LOADING_DISTANCE}
    for n, (t, m) in enumerate(((0x00, 0x04), (0x08, 0x0C))):
        order = sc.add_tree(builder, sc.head(t), {}, "l%d" % n)
        mot = sc.motion_at(sc.head(m), len(order))
        if mot:
            sc.animate(builder, "l%d" % n, order, mot)
        info["trees"].append({"node": "l%d" % n, "animation": "l%d" % n if mot else None,
                              "frames": mot.frames if mot else 0})
    builder.save(os.path.join(out_dir, "models", "loading.glb"))
    return info


def hud_picture(sc, slot, sheets):
    """The parts of a picture: 0x40 byte elements with a place, a size, a colour and a rectangle of a sheet."""
    first, count = (struct.unpack_from(">2I", sc.data, sc.head(slot) - sc.base))
    parts = []
    for i in range(count):
        at = first - sc.base + 0x40 * i
        sheet, attributes = struct.unpack_from(">2H", sc.data, at)
        x, y, w, h = struct.unpack_from(">4f", sc.data, at + 4)
        color = struct.unpack_from(">I", sc.data, at + 0x20)[0]
        if abs(y) < 10000.0:
            parts.append({"sheet": sheets[sheet], "place": [x, y, w, h], "uv": struct.unpack_from(">4f", sc.data, at + 0x30),
                          "color": color, "flip": [bool(attributes & 0x10), bool(attributes & 8)]})
    return parts


def export_graffiti(game, bindings, pictures, out_dir):
    """The screens where graffiti are chosen (FUN_004650C0, FUN_004652A0, FUN_0047DB60)."""
    sc = scene.Scene(game, bindings, pictures, "E_MARKEDIT.AFS", 1, MARKS_BASE, scene.LANGUAGE)
    sheets = sheet_files(sc, next(h for h, s in bindings.slots.items() if any(c[0] == "MARKEDIT.AFS" for cs in s.values() for c in cs)), "graffiti", out_dir)
    def texts(slot, count):
        first = sc.head(slot)
        return [bytes(sc.data[p - MARKS_BASE:p - MARKS_BASE + 160]).split(b"\0")[0].decode("latin1") for p in (sc.blob.u32(first + 4 * i) for i in range(count))]
    titles = texts(GRAFFITI_TITLES, GRAFFITI * 2)
    shown = {"%03x" % slot: [part for part in hud_picture(sc, slot, sheets) if part["place"][:2] != GRAFFITI_ASIDE] for slot in GRAFFITI_PICTURES}
    sheet = next(slot for slot, name in sheets.items() if name == shown["%03x" % GRAFFITI_THUMBS][-1]["sheet"])
    with open(os.path.join(out_dir, "ui", "signs.png"), "wb") as f:
        f.write(pictures.get("E_FONTMAIN.AFS", 0, SIGNS)[0])
    return {"sheets": sheets, "pictures": shown, "thumbs": [sheets[sheet], sheets[sheet + 1]], "names": texts(GRAFFITI_NAMES, GRAFFITI),
            "titles": [titles[i:i + 2] for i in range(0, len(titles), 2)], "texts": texts(GRAFFITI_TEXTS, GRAFFITI_WORDS),
            **letters.export(pictures, (sc.blob, sc.head(GRAFFITI_MARKER)), out_dir)}


def map_sheets(exe):
    """The parts of the pause sheet by stage and its maps: place, size and pieces."""
    image = program.Program(os.path.join(exe, "jetsetradio.exe"))
    boards, maps = [], []
    for stage, count in enumerate(MAP_COUNTS):
        boards.append([])
        at = image.i32(SHEETS + 4 * stage)[0]
        while image.i32(at + 0x14)[0]:
            kind = image.i32(at + 0x10)[0]
            if kind in SHEET_PARTS:
                boards[-1].append([SHEET_PARTS[kind] + ("_%d" % stage if kind == 3 else "")] + list(image.f32(at, 4)))
            at += 0x20
        maps.append([])
        for at in image.i32(image.i32(MAPS + 4 * stage)[0], count):
            pieces, piece = [], image.i32(at + 0x10)[0]
            while image.i32(piece)[0]:
                pieces.append("map_%02x" % (image.i32(piece)[0] & 0xFFF))
                piece += 4
            maps[-1].append(list(image.f32(at, 4)) + [pieces])
    return {"boards": boards, "maps": maps, "lesson": [["lesson"] + list(image.f32(LESSON_PART, 4))]}


def export_hud(game, exe, bindings, pictures, out_dir):
    sc = scene.Scene(game, bindings, pictures, "E_GAME.AFS", 0, HUD_BASE, scene.LANGUAGE)
    header = [h for h, s in bindings.slots.items() if any(c[0] == "GAME.AFS" for cs in s.values() for c in cs)]
    sheets = sheet_files(sc, header[0], "game", out_dir) if header else {}
    own = header[0] if header else ""
    other = scene.Scene(game, bindings, pictures, "E_TUTORIAL.AFS", 0, LESSON_BASE, scene.LANGUAGE)
    lessons = [h for h, s in bindings.slots.items() if any(c[0] == "TUTORIAL.AFS" for cs in s.values() for c in cs)]
    def solids(table, file, sc=sc, header=own):
        together, frames = glb.Builder(), {}
        for name, (tree, *motions) in table.items():
            builder = together if file else glb.Builder()
            order = sc.add_tree(builder, sc.head(tree), sc.bindings.choose(header, ""), name)
            found = [motion.read_keyed(sc.blob, sc.head(m), len(order)) or motion.read(sc.blob, sc.head(m), len(order)) for m in motions]
            for n, mot in enumerate(found):
                sc.animate(builder, "%s_%d" % (name, n), order, mot)
            frames[name] = [mot.frames for mot in found]
            if not file:
                builder.save(os.path.join(out_dir, "models", "sheet", name + ".glb"))
        if file:
            together.save(os.path.join(out_dir, "models", file))
        return frames
    os.makedirs(os.path.join(out_dir, "models", "sheet"), exist_ok=True)
    titles, sheet = solids(HUD_TITLES, "titles.glb"), {**solids(HUD_SHEET, ""), **solids(LESSON_SHEET, "", other, lessons[0] if lessons else "")}
    texts = sc.head(HUD_TEXTS) - HUD_BASE
    texts = [bytes(sc.data[p - HUD_BASE:p - HUD_BASE + 80]).split(b"\0")[0].decode("latin1") for p in struct.unpack_from(">13I", sc.data, texts)]
    return {"sprites": [sprite_json(s, sheets) for s in sc.sprites()], "sheets": sheets, "texts": texts, "titles": titles, "sheet": sheet, **map_sheets(exe),
            "pictures": {name: [hud_picture(sc, slot, sheets) for slot in slots] for name, slots in HUD_PICTURES.items()}}


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    exe = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    bindings = texbind.Bindings(exe, game)
    pictures = extract.Pictures(os.path.join(game, "DATA_BE", "JETRADIO"))
    os.makedirs(os.path.join(out_dir, "models"), exist_ok=True)
    screens = {}
    for name, fn in (("garage", lambda *rest: export_garage(game, exe, *rest[1:])), ("records", export_records), ("title", export_title), ("loading", export_loading), ("graffiti", export_graffiti),
                     ("hud", lambda *rest: export_hud(game, exe, *rest[1:]))):
        screens[name] = fn(game, bindings, pictures, out_dir)
        print("%s: done" % name)
    with open(os.path.join(out_dir, "screens.json"), "w") as f:
        json.dump(screens, f, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
