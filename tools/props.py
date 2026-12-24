"""Read the props of the stages: the things that stand in the streets as tasks of their own and answer to the skater.

    python tools/props.py [--game DIR] [--exe DIR] [--out DIR] [--stage N ...]

A stage lists its props per block, by type (the last family of `layout.FAMILIES`). Per type the executable holds the model,
the texture list and a hull, and the routine that sets the block up picks the behaviour, the motion and the sound; that
choice is `TYPES` here. The result is assets/props/stage<N>.json:

    types    per type: the behaviour with its numbers, the hull, the sound and the motions, one key per frame
    places   [type, x, y, z, rotation x, y, z, scale x, y, z, holder or -1, blocks ...]
    zones    the blocks of the stage: [block, bounds, cells the block is made of, cells cut out of it]; a cell is six points
             and six normals, and a point is inside when it lies behind none of the normals
    near     per block, the blocks that are switched on with it

A prop exists while its block is switched on, and is set up again when the block comes back.

Behaviours:

    throw    knocked away by a hit: `gain` times the speed of the skater, `up` of it upwards, turning by `spin` a tick (each
             `random` part of it), gone after `ticks`; `bounce` is what the ground does to it ("kick" along the normal by 1.5
             times the speed, "flat" upwards again with 0.6 of it)
    swing    plays its motion once at a hit and rests again. `side`: "any", "mirror" (the motion is mirrored in z by the side it
             is hit from), "front" (only from one side), "pair" (one motion per side), "camera" (turned to the view)
    hold     plays its motion at a hit and keeps the last frame; with `back`, runs back once the skater is further away than the
             square root of it; with `gone`, disappears `gone` ticks after the end; with `rest`, ends on the first frame
    turn     turns about its height by `step` a tick for `ticks`, once
    door     plays its motion when the skater is nearer than the square root of `near`, and back when not
    loop     plays its motion for ever
    still    does nothing
    puff     sends up a copy of its model every `every` ticks, which rises, grows and fades and always faces the view
    flip     shows its `pictures` one after the other, one a tick
    holder   has no model; the props standing in its hull are thrown together when it is hit
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import collision
import layout
import motion
import ninja
import source
import traffic

HULLS = {"1": 0x82D7EA28, "2": 0x82D816B0, "3": 0x82CCFCD0, "5": 0x82C9E7F8, "6": 0x82C93838}
# addresses in the executable: the zone list of the stage, its table of neighbours, and the sizes of the groups of blocks
ZONES = {"1": (0x8F6784, 0x827338, (5, 17, 7, 22, 0, 12)), "2": (0x8F8788, 0x834948, (48, 14, 19, 17, 0, 16)),
         "3": (0x843B8C, 0x847120, (6, 6, 4, 4, 14, 12)), "5": (0x810C9C, 0x814808, (71,)), "6": (0x806154, 0x80B530, (81,))}
# the doorways that lead to another height (FUN_004B6960): the first of them and how many. A record has the corners of a box, four corners
# of the quad, its normal and how far who goes through is moved
DOORS = {"1": (0x8276D8, 4), "2": (0x834CD8, 14), "3": (0x848058, 4), "5": (0, 0), "6": (0, 0)}
# the hulls of the parked cars by kind, in the program: one table a stage, one hull for every kind of stage 2
CAR_HULLS = {"1": (0x8F85B0, 18), "2": (0x8FA23C, 1), "3": (0x8456C0, 13), "5": (0x812338, 18), "6": (0x806BA0, 18)}
# The driving vehicles: how many types, the table of their hulls and the one of the boxes behind them (FUN_0042A2D0)
VEHICLES = {"1": (9, 0x8F6C24, 0x8F7404), "2": (4, 0, 0), "3": (12, 0x8454F8, 0x845558), "5": (16, 0x812158, 0x8121D8), "6": (0, 0, 0)}
# What hits the skater (FUN_0049D750) and which of its sounds is the horn; the numbers of stage 5 are never written, so they are 0
TOUCHES = {"1": (9, 0x8F6D44), "2": (2, 0x8FB088), "3": (12, 0x845528), "5": (16, 0x812198), "6": (0, 0)}
HORNS = {"1": (2, 0, 1, 0, 0, 0, 0, 2, 1), "2": (1, 1, 1, 1), "3": (0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 2), "5": (0,) * 16, "6": ()}
RANDOM = [600, 800, 1000]
THROW_A = {"do": "throw", "gain": 1.0, "up": 0.5, "spin": RANDOM, "random": True, "bounce": "kick", "ticks": 60}
THROW_B = {"do": "throw", "gain": 0.6, "up": 0.5, "spin": RANDOM, "random": True, "bounce": "flat", "ticks": 30}
THROW_B2 = dict(THROW_B, gain=1.0, alone=True)
THROW_C = {"do": "throw", "gain": 1.2, "up": 0.5, "spin": [300, 400, 500], "ticks": 30}
THROW_LOW = dict(THROW_C, up=0.0)
THROW_IDLE = dict(THROW_C, spin=RANDOM, random=True, ticks=44, idle=True)
TURNS = 0x1555
HOLDER = {"do": "holder"}
STREET, OWN, COMMON = 0x10, 0x11, 4      # groups of sounds: the bank of the stage, the second bank of the character, the common bank


def _swing(side, *motions, **more):
    return dict({"do": "swing", "side": side, "motions": list(motions)}, **more)


def _hold(side, *motions, **more):
    return dict({"do": "hold", "side": side, "motions": list(motions)}, **more)


def _loop(*motions, **more):
    return dict({"do": "loop", "motions": list(motions)}, **more)


def _sound(kind, number, group=STREET):
    return dict(kind, sound=[group, number])


def _spread(out, kind, *types):
    for t in types:
        out[t] = kind
    return out


def _stage1():
    t = {0: _swing("mirror", "8f67a8", speed=0.75, slant=TURNS, plain=True), 1: _loop("8f67ac"),
         2: _sound(_swing("camera", "8f67d4"), 0x1F), 3: _sound(_swing("mirror", "8f67d0"), 0x1B),
         11: _swing("pair", "8f67dc", "8f67d8"), 12: _sound(THROW_A, 0x1F), 13: _sound(THROW_A, 0x20),
         14: _sound(THROW_A, 0x21), 15: _sound(THROW_A, 0x1C), 22: _sound(THROW_A, 0x1B)}
    _spread(t, _sound(THROW_A, 0x20), 4, 10, 20, 21, 27)
    _spread(t, _sound(THROW_A, 8, OWN), 5, 16, 17, 18, 19)
    for k, pair in ((6, ("8f67b0", "8f67b4")), (7, ("8f67bc", "8f67b8")), (8, ("8f67c4", "8f67c0")), (9, ("8f67c8", "8f67cc"))):
        t[k] = _sound(_hold("pair", *pair, back=40000.0), 5, COMMON)
    return _spread(t, _sound(_swing("any", "8f67e0"), 7, OWN), 23, 24, 25, 26)


def _stage2():
    t = {0: _swing("front", "8f87cc"), 1: {"do": "turn", "step": 500, "ticks": 25, "speed": 0.75, "slant": TURNS},
         4: _hold("any", "8f87c8", rest=True), 5: _sound(_hold("mirror", "8f87bc", flip=True), 0x23),
         7: _sound({"do": "turn", "step": 1200, "ticks": 11, "slant": TURNS}, 8, OWN), 8: {"do": "puff", "every": 8, "grow": 1.0 / 180.0, "fade": 1.0 / 90.0}, 9: _swing("front", "8f87d0"),
         0x11: _sound(_hold("mirror", "8f87d8", back=4225.0, rate=0.5), 0x25), 0x12: _sound(_hold("any", "8f87e8", rate=0.5), 0x23), 0x13: {"do": "flip", "pictures": 16},
         0x1E: _sound(dict(THROW_C, gain=1.0, bounce="flat", motions=["8f87f0"]), 0x21),
         0x2A: _swing("any", "8f87d4"), 0x3A: _sound(_swing("any", "8f87ec"), 0x27), 0x3D: _sound(THROW_A, 0x1C),
         0x43: _sound(THROW_A, 0x1B)}
    _spread(t, _sound(THROW_A, 0x1F), 2, 6, 10, 11, 13, 14, 16, 0x16, 0x1B, 0x1C, 0x1D, 0x22, 0x2B, 0x40, 0x42)
    _spread(t, _sound(THROW_B, 0x1B), 3, 12, 20, 21, 0x5A)
    _spread(t, _sound(THROW_B, 0x1F), 15, 0x23, 0x24, 0x3E, 0x3F, 0x41, 0x46, 0x58, 0x59)
    _spread(t, _sound(THROW_A, 0x1E), 0x17, 0x18, 0x19, 0x1A)
    _spread(t, _sound(THROW_LOW, 0x1C), 0x25, 0x26, 0x27, 0x28, 0x29)
    _spread(t, _sound(THROW_B2, 0x1F), 0x3B, 0x3C)
    for k, m in ((0x4C, "8f87e4"), (0x55, "8f87dc"), (0x56, "8f87e0"), (0x57, "8f87d8")):
        t[k] = _sound(_hold("mirror", m, back=4225.0), 0x27)
    return _spread(t, HOLDER, 0x1F, 0x20, 0x21, *range(0x2C, 0x3A), 0x44, 0x45, *range(0x47, 0x4C), *range(0x4D, 0x55))


def _stage3():
    metal = {6: 0x22, 0xB: 0x20, 0xD: 0x1B, 0x10: 0x20, 0x11: 0x20, 0x15: 0x1B, 0x23: 0x1E, 0x25: 0x2A, 0x26: 0x2A, 0x27: 0x2A}
    crate = [3, 0xE, *range(0x19, 0x20), 0x28, 0x29, 0x2A, 0x31, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38]
    t = {k: _sound(THROW_C, metal.get(k, 0x1C if k in crate else 0x1F)) for k in range(70)}
    for k, m in ((7, 0x20D99114), (8, 0x20D99348), (0x2C, 0x20D9B9B0), (0x32, 0x20DA0DEC), (0x42, 0x20DA5130)):
        t[k] = _sound(_swing("any", m), 0x1F)
    _spread(t, _sound(_swing("any", 0x20D9A008), 7, OWN), 0x20, 0x21, 0x22)
    t[0xB] = _sound(_hold("any", 0x20D99798, gone=150, blink=60), 0x20)
    t[0x16] = _sound(_hold("any", 0x20D99BE8, gone=150, blink=60), 8, OWN)
    t[0x17] = _sound({"do": "door", "near": 100.0, "motions": [0x20D99C98]}, 0x1F)
    t[0x30] = _sound(_hold("facing", 0x20D9C710, back=10000.0), 5, COMMON)
    for k, m in ((0x33, 0x20DA1164), (0x34, 0x20DA1498), (0x35, 0x20DA1934), (0x3C, 0x20DA2270), (0x3D, 0x20DA2A44),
                 (0x3E, 0x20DA3218), (0x3F, 0x20DA5F58), (0x40, 0x20DA6D80)):
        t[k] = _sound(dict(THROW_IDLE, motions=[m]), 0x1C if k < 0x36 else 0x1F)
    t[0x2E], t[0x41] = _loop(0x20D9C590), _loop(0x20DA4EC0)
    return _spread(t, {"do": "still"}, 0, 6, 0x2F, 0x39, 0x3A, 0x3B)


def _stage5():
    numbers = {0: 0x1C, 0xF: 0x1C, 2: 0x1F, 3: 0x1F, 4: 0x20, 0x11: 0x20, 0xE: 0x22}
    t = {k: _sound(THROW_C, numbers.get(k, 0x1B)) for k in range(20)}
    t[1] = _sound(_hold("behind", 0x20C54544, rate=0.5, gone=0), 0x1E)
    t[5] = _sound(_hold("behind", 0x20C545E8, back=10000.0), 0x27)
    t[0xC] = _sound(_hold("facing", 0x20C56C58, gone=30, fade=30), 7, OWN)
    t[0xD] = _sound(_hold("facing", 0x20C592C8, gone=30, fade=30), 7, OWN)
    t[0x10] = HOLDER
    return t


def _stage6():
    loops = {0xE: 0x20C97EF0, 0xF: 0x20C9AC08, 0x10: 0x20C9E5D0, 0x12: 0x20C9E770, 0x14: 0x20CA7D68, 0x15: 0x20CAAD40,
             0x16: 0x20CAADA8, 0x17: 0x20CDFB50, 0x18: 0x20CEE9D8, 0x1A: 0x20CEEA50, 0x1B: 0x20CFE9F8, 0x1C: 0x20CFEAA0,
             0x1D: 0x20D00098, 0x1E: 0x20D00620, 0x1F: 0x20D01018, 0x21: 0x20D010E8}
    t = {k: {"do": "still"} for k in range(36)}
    t.update({k: _loop(m) for k, m in loops.items()})
    t[10] = {"do": "gate", "motions": [0x20C86CF8], "sounds": {"slide": [STREET, 0x2D], "shut": [STREET, 0x2E],
                                                               "open": [STREET, 0x2F], "stop": [STREET, 0x30]}}
    return t


TYPES = {"1": _stage1(), "2": _stage2(), "3": _stage3(), "5": _stage5(), "6": _stage6()}


class Shapes:
    """The collision trees of a blob of big-endian objects."""

    def __init__(self, data, base):
        self.data, self.base = data, base
        self.blob = ninja.Blob(data, base)

    def at(self, address):
        return 0x8C000000 | (address & 0x01FFFFFF)

    def words(self, address, form):
        return source.unpack_from("" + form, self.data, self.at(address) - self.base)

    def shapes(self, address):
        out = []
        self._shapes(address, layout.matrix((0.0, 0.0, 0.0), (0, 0, 0)), out)
        return out

    def own(self, address):
        """The shapes of one node in its own space."""
        out = []
        self._shape(address, layout.matrix((0.0, 0.0, 0.0), (0, 0, 0)), out)
        return out

    def _shape(self, address, m, out):
        shape, _, data, _ = self.words(address, "HHII")
        if shape == 4:
            corners = self.words(data, "24f")
            out.append(["box", [round(v, 3) for k in range(0, 24, 3) for v in ninja.transform_point(m, corners[k:k + 3])]])
        elif shape == 2:
            ball = self.words(data, "4f")
            out.append(["ball", [round(v, 3) for v in ninja.transform_point(m, ball[:3])], round(ball[3], 3)])
        elif shape == 6:
            points, records, _, count = self.words(data, "IIHH")
            for k in range(count):
                strip, flags, triangles, mask, surface = self.words(records + 0x24 * k + 0x18, "I4H")
                corners = [ninja.transform_point(m, self.words(points + 12 * i, "3f")) for tri in
                           collision.strip_triangles(self.words(strip, "%dh" % (triangles + 2)), flags) for i in tri]
                out.append(["mesh", mask, surface, [round(v, 3) for c in corners for v in c]])

    def _shapes(self, address, matrix, out):
        while address and self.blob.has(self.at(address), 4):
            m = ninja._mat_mul(matrix, layout.matrix(self.words(address + 12, "3f"), self.words(address + 24, "3i"), self.words(address + 36, "3f")))
            self._shape(address, m, out)
            child, sibling = self.words(address + 0x3C, "2I")
            self._shapes(child, m, out)
            address = sibling


class Stage(Shapes):
    """The prop tables of one stage, read from its archive and the two executables."""

    def __init__(self, stage, game, exe):
        self.stage, self.game = stage, game
        name, member = layout.STAGE_ARCHIVES[stage]
        super().__init__(afs.Archive(os.path.join(source.folder(game), name)).read(member), layout.BLOB_BASE)
        self.image = open(os.path.join(exe, "image.bin"), "rb").read()
        self.program = open(os.path.join(exe, "jetsetradio.exe"), "rb").read()
        self.objects = ninja.find_objects(self.blob)
        self.places = layout.read(stage, self.image, self.data, families=layout.FAMILIES[stage][-1:], rootless=True)
        self.places = [p for p in self.places if p.root or TYPES[stage].get(p.id, {}).get("do") == "holder"]

    def program_words(self, address, count, kind="I"):
        return struct.unpack_from("<%d%s" % (count, kind), self.program, collision.exe_offset(address))

    def hull(self, kind):
        """The shapes of a type in the space of the placement: ["box", eight corners], ["ball", centre, radius] and
        ["mesh", mask, surface type, nine floats a triangle]."""
        return self.shapes(struct.unpack_from(">I", self.image, HULLS[self.stage] + 4 * kind - 0x82000000)[0])

    def car_hulls(self):
        return [self.shapes(address) for address in self.program_words(*CAR_HULLS[self.stage])]

    def vehicles(self):
        """The hull of every type that drives and the box a skater hangs on in: six points, six normals and the place behind the car."""
        count, hulls, boxes = VEHICLES[self.stage]
        hulls = self.program_words(hulls, count) if hulls else [0] * count
        boxes = self.program_words(boxes, count) if boxes else [0] * count
        known, touches = TOUCHES[self.stage]
        touches = list(self.program_words(touches, known) if known else ()) + [0] * (count - known)
        return [{"hull": self.shapes(hull) if hull else [], "box": [round(v, 4) for v in self.words(box, "39f")] if box else [],
                 "touch": self.shapes(touch) if touch else [], "horn": horn}
                for hull, box, touch, horn in zip(hulls, boxes, touches, HORNS[self.stage])]

    def train(self):
        """The solids and the touch boxes of the carriages, in line as the motion has them."""
        if self.stage not in traffic.TRAINS:
            return {}
        line = traffic.read(self.image, self.game, self.stage)["paths"]["train_0"]["line"]

        def strung(address):
            out = []
            parts = [address]
            following = self.words(address + 0x3C, "I")[0]
            while following:
                parts.append(following)
                following = self.words(following + 0x40, "I")[0]
            for part, at in zip(parts, line):
                self._shape(part, layout.matrix((0.0, 0.0, at), (0, 0, 0)), out)
            return out

        hull, touch = traffic.TRAINS[self.stage][3:]
        return {"hull": strung(hull), "touch": strung(touch)}

    def motion(self, name, nodes):
        """A motion by its address, or by the variable of the program that points to it, baked to one key per frame."""
        address = name if isinstance(name, int) else self.program_words(int(name, 16), 1)[0]
        found = motion.read(self.blob, self.at(address), nodes)
        return found or motion.read_keyed(self.blob, self.at(address), nodes)

    def zones(self):
        variable, near_at, groups = ZONES[self.stage]
        records, count = self.words(self.program_words(variable, 1)[0], "II")
        zones = []
        for k in range(count):
            r = self.words(records + 0x38 * k, "6f8I")
            cells = [[[round(v, 4) for v in self.words(address + 0x90 * i, "36f")] for i in range(number)]
                     for address, number in ((r[6], r[7]), (r[8], r[9]))]
            zones.append([sum(groups[:r[10] - 1]) + r[11], [round(v, 3) for v in r[:6]]] + cells)
        near = []
        for block in range(sum(groups)):
            row, address = [], self.program_words(near_at + 8 * block + 4, 1)[0]
            while address and self.program_words(address, 1, "i")[0] >= 0:
                row.append(self.program_words(address, 1)[0])
                address += 4
            near.append(row)
        return zones, near

    def doors(self):
        first, count = DOORS[self.stage]
        rows = [[round(v, 4) for v in self.program_words(first + 0x70 * n, 24, "f")] for n in range(count)]
        return [[r[:6], r[6:18], r[18:21], r[21:24]] for r in rows]

    def holders(self):
        """For each placement the number of the holder whose hull it stands in, or -1."""
        types = TYPES[self.stage]
        out = [-1] * len(self.places)
        for n, holder in enumerate(self.places):
            if types[holder.id]["do"] != "holder":
                continue
            back = ninja.inverse_affine(layout.matrix(holder.pos, holder.rot, holder.scl))
            hull = self.hull(holder.id)
            for k, p in enumerate(self.places):
                if types[p.id]["do"] == "throw" and not {"motions", "alone"} & set(types[p.id]) and types[p.id]["up"] and \
                        set(p.blocks) & set(holder.blocks) and _touches(hull, ninja.transform_point(back, p.pos), 1.0):
                    out[k] = n
        return out


def _touches(hull, point, radius):
    for shape in hull:
        if shape[0] == "ball" and sum((point[k] - shape[1][k]) ** 2 for k in range(3)) <= (shape[2] + radius) ** 2:
            return True
        if shape[0] == "box":
            lows, highs = [min(shape[1][k::3]) for k in range(3)], [max(shape[1][k::3]) for k in range(3)]
            if sum(max(lows[k] - point[k], 0.0, point[k] - highs[k]) ** 2 for k in range(3)) <= radius * radius:
                return True
    return False


def export(game, exe, out_dir, stage):
    s = Stage(stage, game, exe)
    kinds = {}
    for p in s.places:
        if p.id in kinds:
            continue
        kind = dict(TYPES[stage][p.id])
        kind["hull"] = s.hull(p.id)
        names = kind.pop("motions", [])
        nodes = len(ninja.tree_nodes(s.objects, p.root)) if p.root else 0
        kind["motions"] = [motion.as_json(s.motion(name, nodes)) for name in names]
        kinds[p.id] = kind
    zones, near = s.zones()
    held = s.holders()
    swapped = {layout.key(p): bit for _, bit, way, p in layout.swaps(stage, s.image, s.data, lambda at: s.program_words(at, 1)[0], [len(layout.FAMILIES[stage]) - 1])
               if way == "off"}
    away = {n: swapped[layout.key(p)] for n, p in enumerate(s.places) if layout.key(p) in swapped}
    places = [[p.id] + [round(v, 4) for v in p.pos] + list(p.rot) + [round(v, 4) for v in p.scl] + [held[n]] + p.blocks
              for n, p in enumerate(s.places)]
    os.makedirs(os.path.join(out_dir, "props"), exist_ok=True)
    with open(os.path.join(out_dir, "props", "stage%s.json" % stage), "w") as f:
        json.dump({"types": {str(k): v for k, v in sorted(kinds.items())}, "places": places, "away": away, "zones": zones, "near": near,
                   "groups": list(ZONES[stage][2]), "doors": s.doors(), "cars": s.car_hulls(), "vehicles": s.vehicles(), "train": s.train()}, f,
                  separators=(",", ":"))
    return len(places), len(kinds), sum(1 for h in held if h >= 0)


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    exe = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    out = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    for stage in argv[argv.index("--stage") + 1:] if "--stage" in argv else TYPES:
        print("stage %s: %d props of %d types, %d held" % ((stage,) + export(game, exe, out, stage)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
