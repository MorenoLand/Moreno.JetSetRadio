"""Export the missions: the rules of MISSIONDATA.AFS and the placements of MISSIONSET.AFS.

    python tools/missions.py [--game build/xbla] [--exe build/exe] [--out assets]

A member of either archive is a chain of blocks, tagged JMDc (rules) or JMSc (placements). A block of rules names its
events by lists: records of 32 bytes {kind, seven arguments}, ended by kind 0. Seven tables start such a list when
something happens (TRIGGERS), +0x5C is the list of the start. Some arguments are the address of another event: they are
written as its number. A block of placements holds one list per district (six) of paint cans, items and
graffiti pieces, the parked cars [kind, place, turn as a quaternion], the ways out after a chase, the recordings of skaters that are not the player's and the goals of a lesson. Members with the older tag JMSb are
all the same leftover file in another layout: they are written as an empty list.

Writes <out>/missions.json {"data": [[block...]...], "sets": [[block...]...]} and <out>/models/flare.glb, which burns at some of the ways out.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import demos
import extract
import glb
import layout
import ninja
import rig
import source
import spots
from program import Program

# the spots of each district by number: those that count for the mission, those it leaves out, those with the other marker
SPOTS = {"counted": 0x64, "absent": 0x68, "marked": 0x6C}
DATA, SET, SIZE, DISTRICTS = 0x8CDE0000, 0x8CDE6000, 32, 6
WORDS = {"slot": 0x08, "chapter": 0x0C, "set": 0x10, "type": 0x14, "scene": 0x18, "progress": 0x1C, "player": 0x20, "load": 0x24, "flags": 0x28,
         "place": 0xD4, "opening": 0xD8, "swaps": 0xE0, "seconds": 0xE4}
# offset of the table, bytes of a record, index of the word with its event list, whether the first word ends the table when negative
TRIGGERS = {"lines": (0x34, 20, 4, False), "scores": (0x44, 8, 1, True), "tags": (0x3C, 12, 2, True), "near": (0x38, 24, 5, False),
            "taken": (0x40, 16, 3, False), "first": (0x48, 16, 3, False), "second": (0x4C, 16, 3, False), "routes": (0x50, 12, 2, False)}
LAST_GOAL = 9
ENGLISH = 1
REPLAY = 0xF
SECTORS = 72
REFERS = {1, 4, 5, 0xA, 0xB, 0xD}        # the first argument of these kinds is another event


class Member:
    def __init__(self, raw, base, version):
        self.raw, self.base = raw, base
        self.order = ">" if struct.unpack_from(">I", raw, 4)[0] == version else "<"
        self.events, self.places = [], {}

    def words(self, at, count=1):
        return struct.unpack_from("%s%dI" % (self.order, count), self.raw, at)

    def ints(self, at, count=1):
        return struct.unpack_from("%s%di" % (self.order, count), self.raw, at)

    def halves(self, at, count=1):
        return struct.unpack_from("%s%dH" % (self.order, count), self.raw, at)

    def floats(self, at, count):
        return [round(v, 4) for v in struct.unpack_from("%s%df" % (self.order, count), self.raw, at)]

    def at(self, pointer):
        """Offset of an address, None when it does not lie in the member."""
        offset = (pointer & 0x1FFFFFFF) - (self.base & 0x1FFFFFFF)
        return offset if pointer and 0 <= offset < len(self.raw) else None

    def chain(self, link):
        at = 0
        while at is not None:
            yield at
            at = self.at(self.words(at + link)[0])

    def event(self, at):
        """Number of the event at an offset; reads it the first time."""
        if at in self.places:
            return self.places[at]
        number = self.places[at] = len(self.events)
        kind, *rest = self.ints(at, 8)
        self.events.append([kind] + rest)
        if kind in REFERS:
            target = self.at(rest[0] & 0xFFFFFFFF)
            self.events[number][1] = self.event(target) if target is not None else -1
        elif kind == 0x10:
            text = self.at(rest[0] & 0xFFFFFFFF)
            self.events[number][1] = self.text(text, rest[2]) if text is not None else rest[0]
            text = self.at(rest[1] & 0xFFFFFFFF)
            self.events[number][2] = self.text(text, rest[2]) if text is not None else rest[1]
        elif kind == REPLAY:
            # one camera that looks at the skater: its place, roll and angle
            many, flags, camera = self.words(self.at(rest[0] & 0xFFFFFFFF), 3)
            assert many == 1 and flags == 0x20, (many, flags)
            camera = self.at(camera)
            self.events[number][1] = self.floats(camera, 3) + list(self.ints(camera + 0x18, 2))
        return number

    def text(self, at, language=ENGLISH):
        return self.raw[at:self.raw.index(b"\0", at)].decode("cp1252" if language else "cp932")

    def run(self, pointer):
        """The event list at an address, as event numbers."""
        at, out = self.at(pointer), []
        while at is not None and self.words(at)[0]:
            out.append(self.event(at))
            at += SIZE
        return out

    def quad(self, pointer):
        at = self.at(pointer)
        return {"points": [self.floats(at + 4 + 12 * k, 3) for k in range(4)], "normal": self.floats(at + 0x34, 3)}

    def numbers(self, pointer):
        """A list of numbers ended by -1."""
        at, out = self.at(pointer), []
        while at is not None and self.ints(at)[0] >= 0:
            out.append(self.ints(at)[0])
            at += 4
        return out

    def pointers(self, pointer):
        """A list of addresses ended by 0, as offsets."""
        at, out = self.at(pointer), []
        while at is not None and self.words(at)[0]:
            out.append(self.at(self.words(at)[0]))
            at += 4
        return out


def rules(member, at):
    block = {name: member.ints(at + offset)[0] for name, offset in WORDS.items()}
    block["start"] = member.floats(at + 0x70, 3)
    block["heading"] = member.ints(at + 0x7C, 3)
    block["begins"] = member.ints(at + 0xD4)[0]          # the block of the stage the skater is in
    block["intro"] = member.ints(at + 0xA0)[0]
    block["ranks"] = member.numbers(member.words(at + 0x2C)[0])
    # the texts of the practice, a list by language; the last one is told at the end
    listed = member.at(member.words(at + 0xE8)[0])
    if listed is not None:
        row = member.at(member.words(listed + 4 * ENGLISH)[0])
        block["practice"] = []
        while not block["practice"] or member.ints(row - 8)[0] >= 0:
            block["practice"].append(member.text(member.at(member.words(row + 4)[0])))
            row += 8
    # where the skater stands at the end of a won mission, one place a district
    places, turns = [member.at(p) for p in member.words(at + (0xC4 if block["type"] == 2 else 0xBC), 2)]
    block["ends"] = [member.floats(places + 12 * d, 3) + [member.ints(turns + 12 * d, 3)[1]] for d in range(DISTRICTS)] if places is not None else []
    for name, (offset, size, listed, negative) in TRIGGERS.items():
        rows, row = [], member.at(member.words(at + offset)[0])
        while row is not None and (member.ints(row)[0] >= 0 if negative else member.words(row)[0]):
            values = list(member.ints(row, size // 4))
            if name == "lines":
                values[0] = member.quad(values[0] & 0xFFFFFFFF)
            elif name in ("taken", "first", "second", "routes"):
                values[0] = member.event(member.at(values[0] & 0xFFFFFFFF))
            values[listed] = member.run(member.words(row + 4 * listed)[0])
            rows.append(values)
            row += size
        block[name] = rows
    for name, offset in (("begin", 0x5C), ("stage_one", 0x54), ("stage_two", 0x58)):
        block[name] = member.run(member.words(at + offset)[0])
    for name, offset in SPOTS.items():
        table = member.at(member.words(at + offset)[0])
        block[name] = [member.numbers(p) for p in (member.words(table, DISTRICTS) if table is not None else [0] * DISTRICTS)]
    block["groups"] = [member.run(p + member.base) for p in member.pointers(member.words(at + 0x60)[0])]
    return block


def placements(member, at):
    block = {}
    for name, offset, extra in (("cans", 0x38, 1), ("items", 0x3C, 1), ("pieces", 0x40, 2)):
        table = member.at(member.words(at + offset)[0])
        districts = member.words(table, DISTRICTS) if table is not None else [0] * DISTRICTS
        block[name] = [[member.floats(p, 3) + list(member.ints(p + 12, extra)) for p in member.pointers(d)] for d in districts]
    block["cars"] = []
    table = member.at(member.words(at + 0x34)[0])
    for sector in range(SECTORS if table is not None else 0):
        for p in member.pointers(member.words(table + 4 * sector)[0]):
            place = member.floats(p + 4, 3)
            turn = [round(v, 5) for v in extract._quat(layout.matrix(place, member.ints(p + 16, 3)))]
            block["cars"].append([member.ints(p)[0]] + place + turn)
    block["zones"] = districts_of(member, at + 0x10)
    block["groups"] = [group(member, p) for p in member.pointers(member.words(at + 0x18)[0])]
    # the spots the enemies carry (event 3), one after the other
    marks = [p for p in member.pointers(member.words(at + 0x1C)[0])] if member.order == source.order else []
    if marks:
        blob = ninja.Blob(member.raw, member.base)
        objects = ninja.find_objects(blob)
        block["marks"] = [spots.read(blob, objects, p, -1, n) for n, p in enumerate(marks)]
    # the marks enemies leap from roof to roof at (event 0x26)
    block["leaps"] = [leaps(member, p) for p in member.pointers(member.words(at + 0x20)[0])]
    # the ways out after a chase (event 0x1F) and the picture of a way out with those who lost him (event 0x21)
    block["escapes"] = [escape(member, p) for p in member.pointers(member.words(at + 0x24)[0])]
    block["closings"] = [[closing(member, member.at(q)) for q in until(member, p)] for p in member.pointers(member.words(at + 0x28)[0])]
    block["recordings"] = [recording(member, p) for p in member.pointers(member.words(at + 0x44)[0])]
    block["goals"] = goals(member, member.at(member.words(at + 0x48)[0]))
    return block


def until(member, at):
    out = []
    while member.words(at)[0] != 0xFFFFFFFF:
        out.append(member.words(at)[0])
        at += 4
    return out


def corners(member, at):
    return [member.floats(at + 12 * k, 3) for k in range(4)]


def escape(member, at):
    """The places of the ways to the exits (0x48 bytes), those between two of them (0x44) and the exits (0x50)."""
    nodes, between, exits, extra = member.words(at, 4)
    out = {"places": [], "between": [], "exits": [], "flare": member.at(extra) is not None}
    nodes, between, exits = member.at(nodes), member.at(between), member.at(exits)
    while member.floats(nodes + 0x3C, 1)[0] >= 0.0:
        links = member.at(member.words(nodes + 0x44)[0])
        out["places"].append({"at": member.floats(nodes, 3), "corners": corners(member, nodes + 0x0C), "reach": member.floats(nodes + 0x3C, 1)[0],
                              "links": [[member.ints(links + 8 * k)[0], member.floats(links + 8 * k + 4, 1)[0]] for k in range(member.halves(nodes + 0x42)[0])]})
        nodes += 0x48
    while between is not None and member.halves(between + 0x40)[0] < 0x8000:
        out["between"].append({"at": member.floats(between, 3), "corners": corners(member, between + 0x0C), "reach": member.floats(between + 0x3C, 1)[0],
                               "ends": [n - 0x10000 if n >= 0x8000 else n for n in member.halves(between + 0x40, 2)]})
        between += 0x44
    while member.raw[exits + 0x18] != 0xFF:
        line, count, place = member.raw[exits + 0x18:exits + 0x1B]
        arrows = member.at(member.words(exits + 0x4C)[0])
        out["exits"].append({"at": member.floats(exits, 3), "line": line != 0, "place": place, "corners": corners(member, exits + 0x1C),
                             "arrows": [member.floats(arrows + 0x24 * k, 3) + list(member.ints(arrows + 0x24 * k + 12, 3)) + member.floats(arrows + 0x24 * k + 24, 3)
                                        for k in range(count)]})
        exits += 0x50
    return out


def closing(member, at):
    """Where up to five of them stand, how they are turned, how long it is shown, and the camera."""
    roll, wide = member.ints(at + 0x6C, 2)
    return {"places": [member.floats(at + 12 * k, 3) for k in range(5)], "turns": list(member.ints(at + 0x3C, 5)), "ticks": member.ints(at + 0x50)[0],
            "eye": member.floats(at + 0x54, 3), "way": member.floats(at + 0x60, 3), "roll": roll, "wide": wide}


def flare(root, out_dir):
    """The light that burns at a way out: one tree without a picture in some of the sets."""
    archive = afs.Archive(os.path.join(root, "MISSIONSET.AFS"))
    for index in range(len(archive)):
        member = Member(archive.read(index), SET, 1)
        for at in member.chain(0x50) if member.raw[:4] in (b"JMDc", b"JMSc") and member.order == source.order else []:
            for way in member.pointers(member.words(at + 0x24)[0]):
                tree = member.words(way + 12)[0]
                if member.at(tree) is None:
                    continue
                blob = ninja.Blob(member.raw, member.base)
                builder = glb.Builder()
                rig.add_skinned_tree(builder, blob, ninja.find_objects(blob), tree, lambda n: None, "flare")
                builder.save(os.path.join(out_dir, "models", "flare.glb"))
                return


def leaps(member, at):
    out = []
    while member.words(at + 16)[0]:
        count, first = member.words(at + 16, 2)
        first = member.at(first)
        out.append({"at": member.floats(at, 3), "near": member.floats(at + 12, 1)[0], "to": [member.floats(first + 12 * k, 3) for k in range(count)]})
        at += 24
    return out


def districts_of(member, at):
    """The zone graphs of every district: boxes with their middle and the crossings to their neighbours."""
    table = member.at(member.words(at)[0])
    return [[zones(member, p) for p in member.pointers(d)] for d in (member.words(table, DISTRICTS) if table is not None else [])]


def zones(member, at):
    count, first, matrix = member.words(at, 3)
    first, matrix, boxes = member.at(first), member.at(matrix), []
    for box in range(first, first + 0x2C * count, 0x2C):
        links, start = member.words(box + 0x24, 2)
        start = member.at(start)
        ways = [member.ints(p) + tuple(member.floats(p + 4, 3)) for p in range(start, start + 16 * links, 16)] if start is not None else []
        boxes.append({"box": member.floats(box, 6), "middle": member.floats(box + 0x18, 3), "ways": [w for w in ways if 0 <= w[0] < count]})
    return {"boxes": boxes, "matrix": member.floats(matrix, 16) if matrix is not None else []}


ROUTED = (8, 0xA, 0xD, 0xF, 0x18, 0x20)       # the kinds that go from record to record
POSTED = (0x1A, 0x1B, 0x1C, 0x1D)             # the kinds that stand at fixed places
ROUNDS = (0x11, 0x15)                         # the kinds that go from one place to the next (FUN_005076E0)
THROWERS = (0x12, 0x13, 0x14)                 # the rivals who spray a wall and have something with them (FUN_00536C00)
WAKE = {0: 8, 2: 4, 3: 4, 4: 1, 5: 8}          # numbers of the area of each test that wakes a squad (0x90A1F4)


def group(member, at):
    """The squads of one group of enemies: kind, the test that wakes them with its numbers, how many they are and where they stand."""
    out = []
    while member.ints(at)[0] != -1:
        kind, wake, area, count, place = member.words(at, 5)
        area, place = member.at(area), member.at(place)
        near = [] if area is None else [member.ints(area)[0]] + member.floats(area + 4, 1) if wake == 1 else member.floats(area, WAKE[wake])
        turn = 0 if kind in (0xB, 0xC, 0xE) else 1 if kind in (0x11, 0x15) else 3
        if kind in ROUTED:
            # FUN_005075E0: the first record has how many they are, and every one a place, a speed, the way to the next and what is done there
            records = [member.at(member.words(at + 16)[0]) + 24 * n for n in range(count)]
            out.append({"kind": kind, "wake": wake, "near": near, "place": member.floats(records[0], 3), "turn": [], "count": member.halves(records[0] + 20, 2)[1],
                        "path": [member.floats(r, 5) + [member.halves(r + 20, 1)[0]] for r in records]})
            at += 20
            continue
        counted = turn == 3 and kind not in (0x12, 0x13, 0x14, 0x1A, 0x1B, 0x1C, 0x1D, 0x1E, 0x1F)
        out.append({"kind": kind, "wake": wake, "near": near, "place": member.floats(place, 3) if place is not None else [],
                    "turn": list(member.ints(place + 12, turn)) if place is not None and turn else [],
                    "count": count if kind == 0x1F else member.ints(place + 24)[0] if place is not None and counted else 1})
        if kind in (0xB, 0xC, 0xE):
            out[-1]["route"] = [member.floats(place + 20 * n, 4) + [member.ints(place + 20 * n + 16)[0]] for n in range(count)]
        if kind == 0x1F:
            out[-1]["charges"] = [member.floats(place + 12 * n, 3) for n in range(count)]
        if kind in ROUNDS:
            out[-1]["round"] = [member.floats(place + 16 * n, 3) + [member.ints(place + 16 * n + 12)[0]] for n in range(count)]
        if kind in POSTED:
            # the first record is the post itself; each has a place, three angles and a number that is 0 for a guard
            records = [place + 28 * (n + 1) for n in range(count - 1)]
            out[-1]["posts"] = [member.floats(p, 3) + [member.ints(p + 12, 3)[1], member.ints(p + 24)[0]] for p in records]
        if kind in THROWERS:
            # the first record is he himself with the number of his look; the others are a place and what is thrown there, 3 to 6
            out[-1]["look"] = member.ints(place + 24)[0]
            out[-1]["throws"] = [member.floats(p, 3) + [member.ints(p + 24)[0] - 3] for p in (place + 28 * (n + 1) for n in range(count - 1))]
        at += 20
    return out


def recording(member, at):
    """The parts a recorded skater plays: [stream, how near the player has to be, flags]. 1 waits for the player, 2 goes back to the first,
    4 is the last one."""
    parts = []
    while member.at(member.words(at)[0]) is not None:
        stream, near, flags = member.at(member.words(at)[0]), member.floats(at + 4, 1)[0], member.ints(at + 8)[0]
        parts.append([demos.read_stream(member.raw, stream), near, flags])
        if flags & 6:
            break
        at += 12
    return parts


def corrected(sets, exe):
    """The records of some rivals are changed by the code that plays them (FUN_004E91C0): a turn is taken off or added to the angle of the
    stick, or the record is one of three switches, whose cases store a word each and are read from the program. A word is
    ticks and the bit of the end, buttons, angle, strength."""
    program = Program(os.path.join(exe, "jetsetradio.exe"))

    def cases(at):
        first, last, table = -program.i32(at + 7)[0], program.i32(at + 13)[0] & 0xFF, None
        code = program.data[program.place(at):][:0x20]
        table = struct.unpack_from("<I", code, code.index(b"\xFF\x24\x85") + 3)[0]
        found = {}
        for k in range(last + 1):
            case = program.data[program.place(program.i32(table + 4 * k)[0] & 0xFFFFFFFF) + 3:][:6]
            found[first + k] = struct.unpack_from("<I", case, 2)[0].to_bytes(4, "little") if case[0] == 0xC7 else case[2:3]
        return found

    def put(records, words):
        for k, word in sorted(words.items()):
            if k < len(records):
                records[k][:len(word)] = [word[0] & 0x7F, *word[1:]]
                if word[0] & 0x80:
                    del records[k + 1:]
                    return

    def turn(records, numbers, by):
        for k in numbers:
            if k < len(records):
                records[k][2] = records[k][2] + by & 0xFF
    for block in sets[0x10]:
        for slot in block["recordings"]:
            for part in slot:
                turn(part[0]["records"], range(800, len(part[0]["records"])), -0x14)
    for block in sets[7]:
        for slot in block["recordings"]:
            if len(slot) > 1:
                records = slot[1][0]["records"]
                turn(records, range(0x131, 0x13B), -5)
                turn(records, range(0x206, 0x20A), 5)
                put(records, cases(0x4E89F0))
    for block in sets[0x2A]:
        for slot in block["recordings"]:
            for part in slot:
                records = part[0]["records"]
                if len(records) > 0x18B:
                    records[0x18B][2] = 0xFF
                if len(records) > 0x1A1:
                    records[0x1A1][0], records[0x1A1][2] = 0xC, 0
    for block in sets[0x18]:
        for slot, words in zip(block["recordings"], ({**cases(0x4E8E60), 0x262: b"\x80"}, cases(0x4E8F70))):
            if len(slot) > 1:
                put(slot[1][0]["records"], words)


def goals(member, at):
    out = []
    while at is not None and (not out or out[-1][0] != LAST_GOAL):
        out.append(goal(member, member.at(member.words(at)[0])))
        at += 4
    return out


def goal(member, at):
    """What a lesson asks for: [kind, distance, count, boxes it counts in, boxes that must not be entered]. A box is six [point, normal]."""
    kind, distance, count = member.ints(at)[0], member.floats(at + 4, 1)[0], member.ints(at + 8)[0]
    boxes = []
    for offset in (0xC, 0x14):
        first, many = member.at(member.words(at + offset)[0]), member.ints(at + offset + 4)[0]
        boxes.append([[member.floats(first + 0x90 * b + 12 * k, 3) + member.floats(first + 0x90 * b + 0x48 + 12 * k, 3) for k in range(6)]
                      for b in range(many if first is not None else 0)])
    return [kind, distance, count] + boxes


def read(path, base, version, link, build):
    archive, out = afs.Archive(path), []
    for index in range(len(archive)):
        member = Member(archive.read(index), base, version)
        blocks = [build(member, at) for at in member.chain(link)] if member.raw[:4] in (b"JMDc", b"JMSc") else []
        out.append({"blocks": blocks, "events": member.events} if build is rules else blocks)
    return out


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    root = source.folder(option("--game", "build/xbla"))
    data = read(os.path.join(root, "MISSIONDATA.AFS"), DATA, 2, 0xEC, rules)
    sets = read(os.path.join(root, "MISSIONSET.AFS"), SET, 1, 0x50, placements)
    corrected(sets, option("--exe", "build/exe"))
    flare(root, option("--out", "assets"))
    with open(os.path.join(option("--out", "assets"), "missions.json"), "w") as f:
        json.dump({"data": data, "sets": sets}, f, separators=(",", ":"))
    blocks = [b for m in sets for b in m]
    print("%d rule members with %d blocks and %d events; %d placement members (%d of the older kind) with %s" % (
        len(data), sum(len(m["blocks"]) for m in data), sum(len(m["events"]) for m in data), len(sets), sum(not m for m in sets),
        ", ".join("%d %s" % (sum(len(d) for b in blocks for d in b[name]), name) for name in ("cans", "items", "pieces"))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
