"""Export the enemies of the missions with their motions.

    python tools/enemies.py [--game DIR] [--exe DIR] [--out DIR]

`ENEMY.AFS` has a pair of members per kind, a texture pack and a model blob the game loads at 0x20A00000. The executable has the
address of the tree the member moves by and the list of its motions. Each kind becomes models/enemies/<name>.glb with one animation
per motion, named by its place in the list; enemies.json has what the kinds are made with.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import glb
import motion
import ninja
import program
import props
import pvr
import rig
import source

LOADED, BASE = 0x20A00000, 0x8CA00000
# kind: name, member of the model blob, address of the tree in the executable, address of the motion list
KINDS = {0: ("officer", 1, 0x90B458, 0x90B470), 1: ("riot", 3, 0x90B508, 0x90B518), 2: ("dog", 5, 0x90B5E0, 0x90B5EC), 3: ("agent", 7, 0x90B62C, 0x90B640), 4: ("shooter", 3, 0x90B50C, 0x90B518),
         26: ("officer_post", 1, 0x90B460, 0x90B470), 27: ("shooter", 3, 0x90B50C, 0x90B518), 28: ("gunman", 13, 0x90B7FC, 0x90B808), 29: ("agent_post", 7, 0x90B634, 0x90B640),
         14: ("interceptor", 27, 0x90BD64, 0x90BD80), 12: ("rider", 23, 0x90BC18, 0x90BC38), 11: ("patrol", 21, 0x90BB68, 0x90BB88), 13: ("helicopter", 25, 0x90BCA4, 0x90BCC0), 15: ("gunship", 29, 0x90BDF4, 0x90BE10), 32: ("gunship", 29, 0x90BDF4, 0x90BE10), 8: ("flyer", 15, 0x90B8B4, 0x90B8D0), 24: ("flyer_elite", 15, 0x90B8BC, 0x90B8D0), 17: ("captain", 33, 0x90BA50, 0x90BA70),
         5: ("bomber", 9, 0x90B6D0, 0x90B6E0), 23: ("shocker", 9, 0x90B6C8, 0x90B6E0),
         9: ("sprayer", 17, 0x90B940, 0x90B958), 25: ("sprayer_elite", 17, 0x90B948, 0x90B958),
         6: ("brute", 11, 0x90B750, 0x90B770), 7: ("gunman", 13, 0x90B7FC, 0x90B808), 16: ("sniper", 31, 0x90BA0C, 0x90BA18), 21: ("lasher", 35, 0x90BF38, 0x90BF48), 22: ("caster", 37, 0x90BFCC, 0x90BFD8),
         10: ("tank", 19, 0x90BA64, 0x90BAD8), 30: ("tank", 19, 0x90BA64, 0x90BAD8)}
PICTURES = {22: (10,), 13: (1,), 15: (1,), 32: (1,), 14: (1,), 12: (0, 1), 11: (3, 2), 8: (0,), 24: (0,), 9: (8,), 25: (8,), 6: (0,), 10: (0, 1), 30: (0, 1)}                          # the pictures of the pack a tree uses, when they are not all of them in order
LISTED = {2: 14, 13: 7, 15: 7, 32: 7, 6: 27, 11: 15, 9: 32, 25: 32, 14: 15, 8: 21, 24: 21, 4: 36, 26: 37, 27: 36, 28: 35, 7: 35, 29: 33}                               # a list with gaps, and how long it is
SAME = {6: {11: 9}, 9: {11: 9}, 25: {4: 32, 11: 9, 16: 33, 17: 34}, 4: {11: 9}, 26: {9: 32}, 27: {11: 9}}  # FUN_0051EA00 and FUN_00519160 put one motion in the place of another
# the block of numbers of a kind, the table of its formations (the one for a single member first) and the numbers of its attack
NUMBERS = {0: (0x90EBA8, 0x90EB80, 0x90EB94), 1: (0x90F170, 0x90F148, 0x90F15C), 2: (0x90E490, 0x90E3F0, 0x90E404), 3: (0x90F6E8, 0x90F6C0, 0x90F6D4), 4: (0x90F380, 0x90F368, 0x90F3E0),
           5: (0x909E98, 0x909E70, 0x909E84), 23: (0x909EF8, 0x909E70, 0x909F58),
           9: (0x90D5B0, 0x90D598, 0x90D610), 25: (0x90D618, 0x90D598, 0x90D678), 6: (0x90E7D0, 0x90E764, None), 7: (0x90FF30, 0x90FE30, 0x90FF0C)}
# the numbers of an attack with a gun
ATTACK = ("salvo", "between", "range", "shots", None, "pause", "most", "first", "asks")
# what a kind does while the exit is shown behind the skater: a place in a list of motions for each of the first 26 kinds (FUN_00508AA0)
STANDS = 0x90B320
# those who come down from the sky: where from, and the parachute: its tree, the one that falls together and the motion of that (FUN_0052E390, FUN_0052E580)
DROPS = {7: (0x90FEF8, 0x90B804, 0x90B8A0, 0x90B8A8)}
# those who stand at fixed places: how far they are shown and how fast they turn, and the numbers of their attack
POSTS = {26: (0x9095E4, 0x9095F4), 27: (0x9096FC, 0x90970C), 28: (0x90987C, 0x90988C), 29: (0x9097BC, 0x9097CC)}
# what stands at the places with them: member, tree, motion, hull and the pictures of its list (FUN_004F9D90, FUN_004FB240)
VEHICLES = {"patrol_car": (21, 0x90BB68, 0x90BBC4, 0x90BBD0, (3, 2)), "wagon": (21, 0x90BBD8, 0x90BBE4, 0x90BBE8, (1, 2)),
            "agent_car": (27, 0x90BD64, None, 0x90BDC4, (1,)), "agent_wreck": (27, 0x90BD6C, None, 0x90BDC4, (2,)),
            "patrol_wreck": (21, 0x90BB70, None, 0x90BBCC, (4,)), "bike_wreck": (23, 0x90BC20, None, 0x90BC7C, (3,))}
# those who drive a route: the box that hits, on the first part, their numbers, the points that feel the ground and how many, the wreck,
# and what flies from them: tree, motion and pictures (FUN_004FC760, FUN_00500730)
DRIVERS = {14: (0x90BDC0, 0x909940, 0x909964, 2, "agent_wreck", "car", {"flash": (0x90BDEC, 0x90BDF0, ()), "dust": (0x90BDD4, 0x90BDE4, (0,)),
                "skid_left": (0x90BDCC, 0x90BDDC, (0,)), "skid_right": (0x90BDD0, 0x90BDE0, (0,))}),
           11: (0x90BB84, 0x910248, 0x91026C, 2, "patrol_wreck", "patrol", {"flash": (0x90BC10, 0x90BC14, ()), "dust": (0x90BBF8, 0x90BC08, (0,)),
                "skid_left": (0x90BBF0, 0x90BC00, (0,)), "skid_right": (0x90BBF4, 0x90BC04, (0,))}),
           12: (0x90BC34, 0x909B00, 0x909B24, 1, "bike_wreck", "bike", {"dust": (0x90BC8C, 0x90BC9C, (2,)), "skid_left": (0x90BC84, 0x90BC94, (2,)),
                "skid_right": (0x90BC88, 0x90BC98, (2,))})}
# the helicopters: where their trees begin, their numbers and those of their gun; the rest is as far from the first tree in all of them (FUN_00513910)
AIR = {13: (0x90BCA4, 0x90DB84, 0x90DD4C), 15: (0x90BDF4, 0x90DC04, 0x90DDB4), 32: (0x90BDF4, 0x90DC04, 0x90DDB4)}
AIR_NOZZLE, AIR_TUBES, AIR_SPARKS = 0x90DA70, (0x90DAA4, 0x90DAD4, 0x90DB04, 0x90DB34), 0x90DC40
# the flames of the flyers' packs: tree of each kind, and the motions of flying, going out and starting (FUN_00537730)
FLAMES = {8: 0x90B928, 24: 0x90B92C}
FLAME_MOTIONS = (0x90B930, 0x90B934, 0x90B938)
# the numbers of the flyers and of their attack, and the table of the places in the squad
FLYERS = {8: (0x9116C8, 0x9116A4), 24: (0x911730, 0x91170C)}
FLYER_PLACES = 0x911690
# the numbers of those who come alone, and of their shots (FUN_0052B0D0)
ALONE = {17: (0x90FB00, 0x90FA34), 21: (0x911C80, None)}
# the pictures of the light the vehicles pull: kind and place in the pack (0x910288, 0x909B30)
STREAKS = {"car": (11, 2), "bike": (12, 1)}
# the picture of the ribbon of one of them
RIBBONS = {21: 1}
# the numbers of those who aim with a beam (FUN_0053B3F0)
SNIPERS = {16: 0x9119CC}
SNIPER = ("shown", "turn", "fall_most", "fall", None, "pace", "gain", "near", "late", "again", "between", "asks")
# the tanks: their numbers, their attack, the box that hits, the solid, and what else is drawn: tree, motions and pictures (FUN_00542300)
TANKS = (10, 30)
TANK, TANK_ATTACK, TANK_BOX, TANK_SOLID = 0x912020, 0x911FFC, 0x90BB2C, 0x90BB30
TANK_PARTS = {"gun": (0x90BB38, (0x90BB40, 0x90BB44, 0x90BB48), (2,)), "smoke": (0x90BB58, (0x90BB5C,), (3, 4)), "puff": (0x90BB60, (0x90BB64,), (5,))}
FORMS = {6: ((0x90B758, 0x90B760), 0x90B7E4, (0x90B7E8, 0x90B7EC, 0x90B7F0), (1,))}      # the other arms of the big one, and what flashes: tree, motions, pictures
SHADOWS = {13: 0x90BCBC, 15: 0x90BE0C, 32: 0x90BE0C, 10: 0x90BAD4, 30: 0x90BAD4}      # the bodies that cast a shadow (FUN_005106E0, FUN_005400C0)
# what is drawn with a model: the body of its shadow with the member it is in and whether it turns with the light (FUN_00487C10), the ball
# that is looked for ahead of the eye, and from where to where it gets clearer (FUN_005096F0, FUN_005098A0: that one doubles both)
PERSON = (None, 0x90C018, True)
DRAWN = {**{name: (PERSON, 0x90EEC8, 600.0, 1200.0) for name in ("officer", "riot", "agent", "shooter", "bomber", "shocker", "officer_post", "agent_post")},
         "sprayer": (PERSON, 0x90D498, 600.0, 1200.0), "sprayer_elite": (PERSON, 0x90D498, 600.0, 1200.0), "gunman": (PERSON, 0x90EEC8, 800.0, 1400.0),
         "captain": (PERSON, 0x90FA08, 600.0, 1200.0), "lasher": (PERSON, 0x911BB0, 600.0, 1200.0),
         "caster": (PERSON, 0x90CE08, 400.0, 500.0), "sniper": (PERSON, 0x9119B8, 400.0, 500.0),
         "dog": ((5, 0x90B628, False), 0x90E230, 100.0, 600.0), **{name: ((11, 0x90B76C, True), 0x90E6D8, 800.0, 1400.0) for name in ("brute", "brute1", "brute2")},
         "interceptor": ((27, 0x90BD7C, False), 0x909930, 300.0, 700.0), "rider": ((23, 0x90BC30, False), 0x909AF0, 300.0, 700.0),
         "patrol": ((21, 0x90BB80, False), 0x910238, 300.0, 700.0), "patrol_car": ((21, 0x90BB80, False), 0x910238, 600.0, 1200.0),
         "wagon": ((21, 0x90BBE0, False), 0x90958C, 600.0, 1200.0), "agent_car": ((27, 0x90BD7C, False), 0x909930, 600.0, 1200.0),
         "agent_wreck": ((27, 0x90BD7C, False), 0x909930, 300.0, 700.0), "bike_wreck": ((23, 0x90BC30, False), 0x909AF0, 300.0, 700.0),
         "patrol_wreck": ((21, 0x90BB80, False), 0x910238, 300.0, 700.0), "tank": (None, 0x911EE8, 600.0, 800.0), "flyer": (None, 0x911590, 600.0, 1400.0), "flyer_elite": (None, 0x911590, 600.0, 1400.0),
         "chute": (None, 0x9100B4, 100.0, 700.0), "chute_falls": (None, 0x9100C4, 100.0, 700.0), "tank_gun": (None, 0x9121AC, 500.0, 800.0),
         **{"vandal%d_%d%s" % (kind, look, runs): (None, 0x911100, 500.0, 800.0) for kind in (18, 19, 20) for look in range(3) for runs in ("", "_runs")}}
PIECES = {5: (0x90B6DC, 0x90B74C)}              # what is left of one that blows up: tree and motion (FUN_005049B0)
# the effects all kinds share, a pair of members of their own: tree, motion and pictures (FUN_0050D5A0, FUN_0050C740)
SHARED, SHARED_LOADED, SHARED_BASE = 45, 0x20FF0000, 0x8CFF0000
EFFECTS = {"blast": (0x90C064, 0x90C068, (0,)), "blast_ring": (0x90C070, 0x90C074, (10,)), "burst": (0x90C07C, 0x90C080, (0,)), "burst_ring": (0x90C088, 0x90C08C, (10,)), "spark0": (0x90C094, None, (1,)), "spark1": (0x90C098, None, (1,)),
           "startled": (0x90C050, 0x90C054, ()), "muzzle": (0x90C048, 0x90C04C, (9,)), "flash_heavy": (0x90C038, 0x90C03C, (9,)),
           "flash": (0x90C030, 0x90C034, (9,)), "flash_long": (0x90C030, 0x90C03C, (9,)), "board": (0x90C05C, None, (11,)), "flash_shell": (0x90C040, 0x90C044, (9,)),
           "bullet": (0x90C01C, 0x90C020, ())}
# what a sprayer blows: four puffs, the end of it when something is in the way and when not, each for either side, and the pictures they go
# through; how big a puff starts and by how much it grows, and where it looks when it blows for itself: place and ticks (FUN_0050F540)
PUFFS = [0x90B9E8 + 4 * n for n in range(8)]
PUFF_PICTURES = (1, 2, 3, 4, 0, 5, 6, 7)
GROWS = {9: 0x90D85C, 25: 0x90D864}
AIMS = 0x90D6B0
# the rivals who spray a wall: member, the tree with the can and the one that runs, the list of motions (the first one is the spraying),
# the picture lists of the three looks, and two points at the hand: the nozzle and where the paint comes out (FUN_00535890)
VANDALS = {18: (39, (0x90BEB4, 0x90BEC0), 0x90BF14, 0x90BEE4, 0x911134), 19: (41, (0x90BEB8, 0x90BEC4), 0x90BF20, 0x90BEF0, 0x91114C),
           20: (43, (0x90BEBC, 0x90BEC8), 0x90BF2C, 0x90BEFC, 0x911164)}
VANDAL_NUMBERS = (("turn", 0x911118), ("fall_most", 0x91111C), ("fall", 0x911120), ("pace", 0x911128), ("gain", 0x91112C), ("strays", 0x911130))
# what is around a caster: tree, motions and the first picture of its list (FUN_0050B520, FUN_0050AB40)
CURRENT = {"ring0": (0x90C000, (), 0), "ring1": (0x90C004, (), 0), "ring2": (0x90C008, (), 0), "hand": (0x90C00C, (0x90C014,), 9), "wave": (0x90BFF0, (0x90BFF8, 0x90BFFC), 0)}
SPARKS = range(1, 9)                            # the pictures a spark goes through
# the clouds of the shells: the tree of the flash and of the smoke of each, and the motions of the two (FUN_0051FB80)
CLOUDS = [(0x90B5AC, 0x90B5B4), (0x90B5B0, 0x90B5B8), (0x90B5BC, 0x90B5C4), (0x90B5C0, 0x90B5C8)]
CLOUD_MOTIONS = (0x90B5CC, 0x90B5D0)
FIELDS = [("after", "i"), ("called", "i"), ("follow", "i"), ("pace", "f"), ("chase", "f"), ("catch_up", "f"), ("gain", "f"), ("loss", "f"), ("reach", "f"),
          ("join", "f"), ("near", "f"), ("stop", "f"), ("loose", "f"), ("tight", "f"), ("sight", "f"), ("far", "f"), ("shown", "f"), ("fall", "f"),
          ("fall_most", "f"), ("leap", "f"), ("leap_ticks", "i"), ("turn", "i"), ("turn_slow", "i"), ("dazed", "i")]
MOST = 5


def figure(image, archive, kind):
    """A new file with the model of a kind: (builder, blob, nodes, index of the nodes)."""
    name, member, tree, _ = KINDS[kind]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    root = image.i32(tree)[0] - LOADED + BASE
    nodes = ninja.tree_nodes(objects, root)
    pictures = [(n, pvr.png_bytes(t[3], t[4], pvr.decode(t[1], t[2], t[3], t[4], t[5])), (kind in DRIVERS or kind in AIR) and t[1] != 1)
                for n, t in enumerate(pvr.iter_textures(archive.read(member - 1)))]
    pictures = [pictures[n] for n in PICTURES[kind]] if kind in PICTURES else pictures
    builder = glb.Builder()
    order = rig.add_skinned_tree(builder, blob, objects, root, lambda n: pictures[n] if n is not None and 0 <= n < len(pictures) else None, name)
    if kind in SHADOWS:
        rig.add_shadow(builder, blob, objects, image.i32(SHADOWS[kind])[0] - LOADED + BASE, [node for _, node in order], name)
    return builder, blob, nodes, {o.addr: node for o, node in order}


def export(image, archive, kind, out_dir):
    name, _, _, table = KINDS[kind]
    builder, blob, nodes, index = figure(image, archive, kind)
    motions, gaps = [], []
    while len(motions) < LISTED.get(kind, 1000):
        at = image.i32(table + 4 * SAME.get(kind, {}).get(len(motions), len(motions)))[0]
        found = motion.read(blob, at - LOADED + BASE, len(nodes)) if at >= LOADED else None
        if found is None:
            if kind not in LISTED:
                break
            gaps.append(len(motions))
            found = motions[0]
        motions.append(found)
    rig.add_motions(builder, nodes, motions, index)
    path = os.path.join(out_dir, "models", "enemies", "%s.glb" % name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    builder.save(path)
    return {"name": name, "file": "models/enemies/%s.glb" % name, "parts": len(nodes), "frames": [0 if n in gaps else m.frames for n, m in enumerate(motions)],
            "moved": [[n for n, e in enumerate(m.entries) if e] for m in motions]}


def clouds(image, archive, out_dir):
    """The flash and the smoke of every cloud as models with one motion each."""
    blob = ninja.Blob(archive.read(3), BASE)
    objects = ninja.find_objects(blob)
    out = []
    for n, trees in enumerate(CLOUDS):
        parts = []
        for name, tree, move in zip(("flash", "smoke"), trees, CLOUD_MOTIONS):
            root = image.i32(tree)[0] - LOADED + BASE
            nodes = ninja.tree_nodes(objects, root)
            builder = glb.Builder()
            order = rig.add_skinned_tree(builder, blob, objects, root, lambda _: None, name)
            found = motion.read(blob, image.i32(move)[0] - LOADED + BASE, len(nodes))
            rig.add_motions(builder, nodes, [found], {o.addr: node for o, node in order})
            file = "models/enemies/%s%d.glb" % (name, n)
            builder.save(os.path.join(out_dir, file))
            parts.append({"file": file, "frames": found.frames})
        out.append(parts)
    return out


def images_of(pack, numbers):
    return [(n, pvr.png_bytes(t[3], t[4], pvr.decode(t[1], t[2], t[3], t[4], t[5])), t[1] != 1) for n, t in ((n, pack[n]) for n in numbers)]


def trails(image, archive, kind, out_dir):
    """What flies from a driver, each a model with its motion."""
    member, prefix, listed = KINDS[kind][1], *DRIVERS[kind][5:]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    pack = list(pvr.iter_textures(archive.read(member - 1)))
    out = {}
    for name, (tree, move, pictures) in listed.items():
        root = image.i32(tree)[0] - LOADED + BASE
        nodes = ninja.tree_nodes(objects, root)
        images = images_of(pack, pictures)
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, name)
        found = motion.read(blob, image.i32(move)[0] - LOADED + BASE, len(nodes))
        rig.add_motions(builder, nodes, [found], {o.addr: node for o, node in order})
        file = "models/enemies/%s_%s.glb" % (prefix, name)
        builder.save(os.path.join(out_dir, file))
        out[name] = {"file": file, "frames": found.frames}
    return out


def helicopter(image, archive, kind, out_dir):
    """The wreck, the pieces that fly off it, the missile, the numbers and the points things start from."""
    member, name = KINDS[kind][1], KINDS[kind][0]
    first, own, gun = AIR[kind]
    shapes = props.Shapes(archive.read(member), BASE)
    objects = ninja.find_objects(shapes.blob)
    pack = list(pvr.iter_textures(archive.read(member - 1)))

    def shaped(part, tree, moves, pictures):
        root = image.i32(first + tree)[0] - LOADED + BASE
        nodes = ninja.tree_nodes(objects, root)
        images = images_of(pack, pictures)
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, shapes.blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, part)
        found = [motion.read(shapes.blob, image.i32(first + move)[0] - LOADED + BASE, len(nodes)) for move in moves]
        rig.add_motions(builder, nodes, found, {o.addr: node for o, node in order})
        file = "models/enemies/%s_%s.glb" % (name, part)
        builder.save(os.path.join(out_dir, file))
        return {"file": file, "frames": [m.frames for m in found] if len(moves) > 1 else found[0].frames}
    os.makedirs(os.path.join(out_dir, "images", "enemies"), exist_ok=True)
    trail = "images/enemies/%s_trail.png" % name
    with open(os.path.join(out_dir, trail), "wb") as f:
        f.write(images_of(pack, (3,))[0][1])
    point = lambda at, count: [real(image, at + 4 * n) for n in range(count)]
    names = ("gain", "loss", "fall", "fades", "shown", "reach", "launches", "shoots", "lands", "turn", "grip", "level", "bends")
    shorts = struct.unpack("<4h", struct.pack("<2i", *image.i32(own + 0x34, 2)))
    wait = ("first", None, None, "shots", None, "pause", None, None, "asks")
    return {"wreck": dict(shaped("wreck", 0x08, (0x3C, 0x40), (4,)), hull=shapes.shapes(image.i32(first + 0x4C)[0])),
            "pieces": [shaped("piece%d" % n, 0x78 + 4 * n, (0x9C + 4 * n,), (0,)) for n in range(8)],
            "missile": {"body": shaped("missile", 0x54, (0x58,), (1, 2)), "flash": shaped("launch", 0x64, (0x6C,), (2,)), "puff": shaped("smoke", 0x68, (0x70,), ()), "trail": trail},
            "numbers": {**{n: image.i32(own + 4 * k)[0] if k > 8 else real(image, own + 4 * k) for k, n in enumerate(names)},
                        **dict(zip(("salvo", "rests", "between"), shorts)), **{n: image.i32(gun + 4 * k)[0] for k, n in enumerate(wait) if n}},
            "nozzle": point(AIR_NOZZLE, 6), "tubes": [[point(at, 3), point(at + 12, 3)] for at in AIR_TUBES], "sparks": [point(AIR_SPARKS + 12 * n, 3) for n in range(14)],
            "box": [round(v, 3) for v in shapes.shapes(image.i32(first + 0x48)[0])[0][1]]}


def flyer(image, archive, kind, out_dir):
    """The flame of a flyer and its numbers (FUN_00538C60)."""
    member = KINDS[kind][1]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    root = image.i32(FLAMES[kind])[0] - LOADED + BASE
    nodes = ninja.tree_nodes(objects, root)
    images = images_of(list(pvr.iter_textures(archive.read(member - 1))), (1,))
    builder = glb.Builder()
    order = rig.add_skinned_tree(builder, blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, "flame")
    motions = [motion.read(blob, image.i32(move)[0] - LOADED + BASE, len(nodes)) for move in FLAME_MOTIONS]
    rig.add_motions(builder, nodes, motions, {o.addr: node for o, node in order})
    file = "models/enemies/%s_flame.glb" % KINDS[kind][0]
    builder.save(os.path.join(out_dir, file))
    own, attack = FLYERS[kind]
    names = ("gain", "loss", None, None, "shown", "reach", "turn", "leaves", "settles", "passes", "still", "sinks", "rises", "range", "catch_up", "close", "dazed")
    whole = ("turn", "leaves", "settles", "passes", "dazed")
    shots = ("salvo", "between", None, "shots", None, "pause", "most", "first", "asks")
    places = [[[real(image, image.i32(FLYER_PLACES + 4 * n)[0] + 12 * k + 4 * i) for i in range(3)] for k in range(n + 1)] for n in range(MOST)]
    return {"flame": {"file": file, "frames": [m.frames for m in motions]}, "places": places,
            "numbers": {**{name: image.i32(own + 4 * n)[0] if name in whole else real(image, own + 4 * n) for n, name in enumerate(names) if name},
                        **{name: image.i32(attack + 4 * n)[0] for n, name in enumerate(shots) if name}}}


def alone(image, archive, kind, out_dir):
    own, shots = ALONE[kind]
    names = ("after", "called", "follow", "pace", "chase", None, "gain", "loss", "reach", "there", "near", "stop", "close", None, None, None, "shown", "fall", "fall_most",
             None, None, "turn", None, "dazed")
    whole = ("after", "called", "follow", "turn", "dazed")
    wait = ("draws", None, None, "shots", None, "between", None, "first", "asks")
    out = {"numbers": {**{name: image.i32(own + 4 * n)[0] if name in whole else real(image, own + 4 * n) for n, name in enumerate(names) if name},
                       **{name: image.i32(shots + 4 * n)[0] for n, name in enumerate(wait) if name and shots}}}
    if kind in RIBBONS:
        t = list(pvr.iter_textures(archive.read(KINDS[kind][1] - 1)))[RIBBONS[kind]]
        out["ribbon"] = "images/enemies/ribbon.png"
        with open(os.path.join(out_dir, out["ribbon"]), "wb") as f:
            f.write(pvr.png_bytes(t[3], t[4], pvr.decode(t[1], t[2], t[3], t[4], t[5])))
    return out


def streaks(archive, out_dir):
    out = {}
    for name, (kind, place) in STREAKS.items():
        t = list(pvr.iter_textures(archive.read(KINDS[kind][1] - 1)))[place]
        out[name] = "images/enemies/streak_%s.png" % name
        with open(os.path.join(out_dir, out[name]), "wb") as f:
            f.write(pvr.png_bytes(t[3], t[4], pvr.decode(t[1], t[2], t[3], t[4], t[5])))
    return out


def sniper(image, kind):
    whole = ("turn", "again", "between", "asks")
    return {"numbers": {name: image.i32(SNIPERS[kind] + 4 * n)[0] if name in whole else real(image, SNIPERS[kind] + 4 * n) for n, name in enumerate(SNIPER) if name}}


def tank(image, archive, kind, out_dir):
    member = KINDS[kind][1]
    shapes = props.Shapes(archive.read(member), BASE)
    objects = ninja.find_objects(shapes.blob)
    pack = list(pvr.iter_textures(archive.read(member - 1)))
    names = ("gain", "loss", "lead", "fall", "fall_most", None, "shown")
    out = {"box": [round(v, 3) for v in shapes.shapes(image.i32(TANK_BOX)[0])[0][1]], "hull": shapes.shapes(image.i32(TANK_SOLID)[0]),
           "numbers": {**{name: real(image, TANK + 4 * n) for n, name in enumerate(names) if name}, "near": real(image, TANK + 0x40), **attack_numbers(image, TANK_ATTACK)}}
    for part, (tree, moves, pictures) in TANK_PARTS.items():
        root = image.i32(tree)[0] - LOADED + BASE
        nodes = ninja.tree_nodes(objects, root)
        images = images_of(pack, pictures)
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, shapes.blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, "tank_" + part)
        found = [motion.read(shapes.blob, image.i32(move)[0] - LOADED + BASE, len(nodes)) for move in moves]
        rig.add_motions(builder, nodes, found, {o.addr: node for o, node in order})
        file = "models/enemies/tank_%s.glb" % part
        builder.save(os.path.join(out_dir, file))
        out[part] = {"file": file, "frames": [m.frames for m in found] if len(found) > 1 else found[0].frames}
    return out


def forms(image, archive, kind, out_dir):
    member = KINDS[kind][1]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    pack = list(pvr.iter_textures(archive.read(member - 1)))
    trees, flash, moves, numbers = FORMS[kind]
    files = []
    for name, tree, pictures, motions in [("brute%d" % n, tree, PICTURES[kind], ()) for n, tree in enumerate(trees, 1)] + [("brute_flash", flash, numbers, moves)]:
        root = image.i32(tree)[0] - LOADED + BASE
        nodes = ninja.tree_nodes(objects, root)
        images = images_of(pack, pictures)
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, name)
        found = [motion.read(blob, image.i32(move)[0] - LOADED + BASE, len(nodes)) for move in motions]
        if found:
            rig.add_motions(builder, nodes, found, {o.addr: node for o, node in order})
        files.append("models/enemies/%s.glb" % name)
        builder.save(os.path.join(out_dir, files[-1]))
    return {"forms": files[:-1], "flash": {"file": files[-1], "frames": [m.frames for m in found]}}


def pieces(image, archive, kind, out_dir):
    member = KINDS[kind][1]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    tree, move = (image.i32(at)[0] - LOADED + BASE for at in PIECES[kind])
    nodes = ninja.tree_nodes(objects, tree)
    pack = list(pvr.iter_textures(archive.read(member - 1)))
    images = images_of(pack, range(len(pack)))
    builder = glb.Builder()
    order = rig.add_skinned_tree(builder, blob, objects, tree, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, "pieces")
    found = motion.read(blob, move, len(nodes))
    rig.add_motions(builder, nodes, [found], {o.addr: node for o, node in order})
    file = "models/enemies/%s_pieces.glb" % KINDS[kind][0]
    builder.save(os.path.join(out_dir, file))
    return {"pieces": {"file": file, "frames": found.frames}}


def effects(image, archive, out_dir):
    """The blast, its ring and the two shapes of a spark, with the pictures the spark goes through."""
    blob = ninja.Blob(archive.read(SHARED), SHARED_BASE)
    objects = ninja.find_objects(blob)
    pack = list(pvr.iter_textures(archive.read(SHARED - 1)))
    out = {}
    for name, (tree, move, pictures) in EFFECTS.items():
        root = image.i32(tree)[0] - SHARED_LOADED + SHARED_BASE
        nodes = ninja.tree_nodes(objects, root)
        images = images_of(pack, pictures)
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else images[0] if n is not None and move is None else None, name)
        found = motion.read(blob, image.i32(move)[0] - SHARED_LOADED + SHARED_BASE, len(nodes)) if move else None
        if found:
            rig.add_motions(builder, nodes, [found], {o.addr: node for o, node in order})
        file = "models/enemies/%s.glb" % name
        builder.save(os.path.join(out_dir, file))
        out[name] = {"file": file, "frames": found.frames if found else 0}
    os.makedirs(os.path.join(out_dir, "images", "enemies"), exist_ok=True)
    out["sparks"] = []
    for at, (_, data, _) in enumerate(images_of(pack, SPARKS)):
        file = "images/enemies/spark%d.png" % at
        with open(os.path.join(out_dir, file), "wb") as f:
            f.write(data)
        out["sparks"].append(file)
    return out


def vandal(image, archive, kind, out_dir):
    member, trees, table, looks, nozzle = VANDALS[kind]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    data = archive.read(member - 1)
    pack = list(pvr.iter_textures(data))
    starts = [t[0] for t in pvr.locate(data)]
    files, frames = [], []
    for look in range(3):
        # {names, how many, the address of each picture}
        listed = image.i32(looks + 4 * look)[0]
        pictures = [starts.index(image.i32(listed + 8 + 4 * n)[0] % (1 << 32) - BASE) for n in range(image.i32(listed + 4)[0])]
        images = images_of(pack, pictures)
        files.append([])
        for n, tree in enumerate(trees):
            root = image.i32(tree)[0] - LOADED + BASE
            nodes = ninja.tree_nodes(objects, root)
            builder = glb.Builder()
            order = rig.add_skinned_tree(builder, blob, objects, root, lambda t: images[t] if t is not None and 0 <= t < len(images) else None, "vandal")
            found = [motion.read(blob, image.i32(table + 4 * k)[0] - LOADED + BASE, len(nodes)) for k in range(3)]
            rig.add_motions(builder, nodes, found, {o.addr: node for o, node in order})
            files[-1].append("models/enemies/vandal%d_%d%s.glb" % (kind, look, "_runs" if n else ""))
            builder.save(os.path.join(out_dir, files[-1][-1]))
            frames = [m.frames for m in found]
    return {"name": "vandal%d" % kind, "looks": files, "frames": frames, "nozzle": [real(image, nozzle + 4 * n) for n in range(6)],
            "numbers": {name: image.i32(at)[0] if name == "turn" else real(image, at) for name, at in VANDAL_NUMBERS}}


def caster(image, archive, kind, out_dir):
    """The current around one of them: three rings, what is in the hands, the wave, and the pictures they go through."""
    member = KINDS[kind][1]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    pack = list(pvr.iter_textures(archive.read(member - 1)))
    images = images_of(pack, range(10))
    out = {"pictures": [], "rings": []}
    os.makedirs(os.path.join(out_dir, "images", "enemies"), exist_ok=True)
    for at, (_, data, _) in enumerate(images):
        out["pictures"].append("images/enemies/current%d.png" % at)
        with open(os.path.join(out_dir, out["pictures"][-1]), "wb") as f:
            f.write(data)
    for name, (tree, moves, first) in CURRENT.items():
        root = image.i32(tree)[0] - LOADED + BASE
        nodes, used = ninja.tree_nodes(objects, root), []
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, blob, objects, root, lambda n: used.append(n) or images[first + n] if n is not None else None, name)
        found = [motion.read(blob, image.i32(move)[0] - LOADED + BASE, len(nodes)) for move in moves]
        if found:
            rig.add_motions(builder, nodes, found, {o.addr: node for o, node in order})
        file = "models/enemies/%s.glb" % name
        builder.save(os.path.join(out_dir, file))
        if not found:
            out["rings"].append({"file": file, "picture": used[0]})
        else:
            out[name] = {"file": file, "frames": [m.frames for m in found] if len(found) > 1 else found[0].frames}
    return out


def sprayer(image, archive, kind, out_dir):
    member = KINDS[kind][1]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    images = images_of(list(pvr.iter_textures(archive.read(member - 1))), PUFF_PICTURES)
    os.makedirs(os.path.join(out_dir, "images", "enemies"), exist_ok=True)
    puffs, pictures = [], []
    for at, (_, data, _) in enumerate(images):
        pictures.append("images/enemies/puff%d.png" % at)
        with open(os.path.join(out_dir, pictures[-1]), "wb") as f:
            f.write(data)
    for at, tree in enumerate(PUFFS):
        builder = glb.Builder()
        rig.add_skinned_tree(builder, blob, objects, image.i32(tree)[0] - LOADED + BASE, lambda n: images[0] if n is not None else None, "puff")
        puffs.append("models/enemies/puff%d.glb" % at)
        builder.save(os.path.join(out_dir, puffs[-1]))
    aims = [[real(image, AIMS + 16 * n + 4 * k) for k in range(3)] + [image.i32(AIMS + 16 * n + 12)[0]] for n in range(4)]
    return {"puffs": puffs, "pictures": pictures, "grows": real(image, GROWS[kind]), "aims": aims}


def vehicles(image, archive, out_dir):
    out = {}
    for name, (member, tree, move, hull, pictures) in VEHICLES.items():
        shapes = props.Shapes(archive.read(member), BASE)
        objects = ninja.find_objects(shapes.blob)
        root = image.i32(tree)[0] - LOADED + BASE
        nodes = ninja.tree_nodes(objects, root)
        pack = [t for t in pvr.iter_textures(archive.read(member - 1))]
        images = images_of(pack, pictures)
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, shapes.blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, name)
        found = motion.read(shapes.blob, image.i32(move)[0] - LOADED + BASE, len(nodes)) if move else None
        if found:
            rig.add_motions(builder, nodes, [found], {o.addr: node for o, node in order})
        file = "models/enemies/%s.glb" % name
        builder.save(os.path.join(out_dir, file))
        out[name] = {"file": file, "frames": found.frames if found else 0, "hull": shapes.shapes(image.i32(hull)[0])}
        print("%-10s %2d parts, %d frames, %d shapes" % (name, len(nodes), out[name]["frames"], len(out[name]["hull"])))
    return out


def driver(image, archive, kind, out_dir):
    """The numbers of a driver and the corners of the box that hits, in the space of the first part (FUN_00529210)."""
    hull, block, points, count, wreck, _, _ = DRIVERS[kind]
    names = ("gain", "loss", "fall", None, "shown", "reach", "turn", "pace", "grip")
    whole = ("turn", "grip")
    shapes = props.Shapes(archive.read(KINDS[kind][1]), BASE)
    box = shapes.words(image.i32(hull)[0], "17I")[15]
    data = shapes.words(box, "2I")[1]
    return {"numbers": {name: image.i32(block + 4 * n)[0] if name in whole else real(image, block + 4 * n) for n, name in enumerate(names) if name},
            "wheels": [[real(image, points + 12 * n + 4 * k) for k in range(3)] for n in range(count)], "wreck": wreck, "effects": trails(image, archive, kind, out_dir), "box": [round(v, 3) for v in shapes.words(data, "24f")]}


def real(image, at):
    return round(struct.unpack("<f", struct.pack("<i", image.i32(at)[0]))[0], 6)


def post_numbers(image, kind):
    """The numbers of those who stand at fixed places (FUN_004F8370 and FUN_004F9640)."""
    own, attack = POSTS[kind]
    return {"numbers": {"shown": real(image, own + 8), "turn": image.i32(own + 12)[0], **attack_numbers(image, attack)}}


def attack_numbers(image, at):
    return {name: real(image, at + 4 * n) if name == "range" else image.i32(at + 4 * n)[0] for n, name in enumerate(ATTACK) if name}


def drops(image, archive, kind, out_dir):
    """Where those who come by parachute begin, and the parachute, open and falling together."""
    places, tree, falls, move = DROPS[kind]
    member = KINDS[kind][1]
    blob = ninja.Blob(archive.read(member), BASE)
    objects = ninja.find_objects(blob)
    images = images_of(list(pvr.iter_textures(archive.read(member - 1))), (0,))
    out = {"starts": [[[real(image, image.i32(places + 4 * n)[0] + 12 * k + 4 * i) for i in range(3)] for k in range(n + 1)] for n in range(MOST)]}
    for name, at, motion_at in (("chute", tree, None), ("chute_falls", falls, move)):
        root = image.i32(at)[0] - LOADED + BASE
        nodes = ninja.tree_nodes(objects, root)
        builder = glb.Builder()
        order = rig.add_skinned_tree(builder, blob, objects, root, lambda n: images[n] if n is not None and 0 <= n < len(images) else None, name)
        found = motion.read(blob, image.i32(motion_at)[0] - LOADED + BASE, len(nodes)) if motion_at else None
        if found:
            rig.add_motions(builder, nodes, [found], {o.addr: node for o, node in order})
        file = "models/enemies/%s.glb" % name
        builder.save(os.path.join(out_dir, file))
        out[name] = {"file": file, "frames": found.frames if found else 0}
    return out


def numbers(image, kind):
    block, table, attack = NUMBERS[kind]
    out = {name: round(struct.unpack("<f", struct.pack("<i", word))[0], 6) if form == "f" else word
           for (name, form), word in zip(FIELDS, image.i32(block, len(FIELDS)))}
    places = []
    for count in range(1, 2 if attack is None else MOST + 1):
        words = image.i32(image.i32(table + 4 * (count - 1))[0], 3 * (count + 1))
        flat = [round(v, 4) for v in struct.unpack("<%df" % len(words), struct.pack("<%di" % len(words), *words))]
        places.append([flat[3 * i:3 * i + 3] for i in range(count + 1)])
    if attack is None:
        return {"numbers": out, "places": places}
    if kind in DROPS:
        return {"numbers": {**out, **attack_numbers(image, attack)}, "places": places}
    if kind in (4, 9, 25):
        out["salvo"], out["shots"] = image.i32(attack, 2)
        return {"numbers": out, "places": places}
    out["between"], out["wait"], out["back"] = image.i32(attack, 3)
    out["range"] = real(image, attack + 12)
    return {"numbers": out, "places": places}


def shadow_body(image, archive, member, tree):
    """A closed body {bone, corners, faces, tip}: the tip, its first corner with x = 0, is put where the light says."""
    data, loaded, base = (SHARED, SHARED_LOADED, SHARED_BASE) if member is None else (member, LOADED, BASE)
    blob = ninja.Blob(archive.read(data), base)
    objects = ninja.find_objects(blob)
    root = image.i32(tree)[0] - loaded + base
    body = [p for p in ninja.read_tree(blob, objects, root)[1] if p.volume][0]
    corners = [list(corner) for corner in dict.fromkeys(tuple(round(v, 4) for v in p) for p in body.positions)]
    where = {tuple(corner): n for n, corner in enumerate(corners)}
    faces = [where[tuple(round(v, 4) for v in body.positions[i])] for i in body.indices]
    raw = blob.u32(blob.u32(ninja.tree_nodes(objects, root)[body.owners[0]][0].addr + 4))
    tip = next(p for p in (blob.f32s(raw + 8 + 12 * n, 3) for n in range(blob.u32(raw + 4) >> 16)) if p[0] == 0.0)
    return {"bone": body.owners[0], "corners": corners, "faces": faces, "tip": where[tuple(round(v, 4) for v in tip)]}


def drawn(image, archive):
    out = {}
    for name, (body, ball, near, far) in DRAWN.items():
        out["models/enemies/%s.glb" % name] = {"ball": [real(image, ball + 4 * n) for n in range(4)], "near": near, "far": far}
        if body:
            out["models/enemies/%s.glb" % name].update({"turns": body[2], **shadow_body(image, archive, *body[:2])})
    return out


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    out_dir = option("--out", "assets")
    image = program.Program(os.path.join(option("--exe", "build/exe"), "jetsetradio.exe"))
    archive = afs.Archive(os.path.join(source.folder(option("--game", "build/xbla")), "ENEMY.AFS"))
    listing = {}
    for kind in KINDS:
        listing[kind] = dict(export(image, archive, kind, out_dir), **(driver(image, archive, kind, out_dir) if kind in DRIVERS else helicopter(image, archive, kind, out_dir) if kind in AIR else flyer(image, archive, kind, out_dir) if kind in FLYERS else alone(image, archive, kind, out_dir) if kind in ALONE else sniper(image, kind) if kind in SNIPERS else tank(image, archive, kind, out_dir) if kind in TANKS else caster(image, archive, kind, out_dir) if kind == 22 else post_numbers(image, kind) if kind in POSTS else numbers(image, kind)))
        if kind < 26:
            place = (image.i32(STANDS + 4 * kind)[0] - KINDS[kind][3]) // 4
            listing[kind]["stands"] = place if 0 <= place < len(listing[kind]["frames"]) else -1
        if kind in GROWS:
            listing[kind].update(sprayer(image, archive, kind, out_dir))
        if kind in FORMS:
            listing[kind].update(forms(image, archive, kind, out_dir))
        if kind in DROPS:
            listing[kind].update(drops(image, archive, kind, out_dir))
        if kind in PIECES:
            listing[kind].update(pieces(image, archive, kind, out_dir))
        print("%-10s %d parts, %d motions" % (listing[kind]["name"], listing[kind]["parts"], len(listing[kind]["frames"])))
    for kind in VANDALS:
        listing[kind] = vandal(image, archive, kind, out_dir)
    listing["vehicles"] = vehicles(image, archive, out_dir)
    listing["streaks"] = streaks(archive, out_dir)
    listing["effects"] = effects(image, archive, out_dir)
    listing["drawn"] = drawn(image, archive)
    listing["clouds"] = clouds(image, archive, out_dir)
    with open(os.path.join(out_dir, "enemies.json"), "w") as f:
        json.dump(listing, f, separators=(",", ":"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
