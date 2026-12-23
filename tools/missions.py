"""Export the missions: the rules of MISSIONDATA.AFS and the placements of MISSIONSET.AFS.

    python tools/missions.py [--game build/xbla] [--out assets]

A member of either archive is a chain of blocks, tagged JMDc (rules) or JMSc (placements). A block of rules names its
events by lists: records of 32 bytes {kind, seven arguments}, ended by kind 0. Seven tables start such a list when
something happens (TRIGGERS), +0x5C is the list of the start. Some arguments are the address of another event: they are
written as its number. A block of placements holds one list per district (six) of paint cans, items and
graffiti pieces, the parked cars [kind, place, turn as a quaternion], the recordings of skaters that are not the player's and the goals of a lesson. Members with the older tag JMSb are
all the same leftover file in another layout: they are written as an empty list.

Writes <out>/missions.json {"data": [[block...]...], "sets": [[block...]...]}.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import demos
import extract
import layout

# the spots of each district by number: those that count for the mission, those it leaves out, those with the other marker
SPOTS = {"counted": 0x64, "absent": 0x68, "marked": 0x6C}
DATA, SET, SIZE, DISTRICTS = 0x8CDE0000, 0x8CDE6000, 32, 6
WORDS = {"slot": 0x08, "chapter": 0x0C, "set": 0x10, "type": 0x14, "scene": 0x18, "progress": 0x1C, "player": 0x20, "load": 0x24, "flags": 0x28,
         "place": 0xD4, "opening": 0xD8, "crowd": 0xE0, "seconds": 0xE4}
# offset of the table, bytes of a record, index of the word with its event list, whether the first word ends the table when negative
TRIGGERS = {"lines": (0x34, 20, 4, False), "scores": (0x44, 8, 1, True), "tags": (0x3C, 12, 2, True), "near": (0x38, 24, 5, False),
            "taken": (0x40, 16, 3, False), "first": (0x48, 16, 3, False), "second": (0x4C, 16, 3, False), "routes": (0x50, 12, 2, False)}
LAST_GOAL = 9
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
            self.events[number][1] = self.text(text) if text is not None else rest[0]
            text = self.at(rest[1] & 0xFFFFFFFF)
            self.events[number][2] = self.text(text) if text is not None else rest[1]
        return number

    def text(self, at):
        return self.raw[at:self.raw.index(b"\0", at)].decode("cp1252")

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
    block["intro"] = member.ints(at + 0xA0)[0]
    block["ranks"] = member.numbers(member.words(at + 0x2C)[0])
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
    block["recordings"] = [recording(member, p) for p in member.pointers(member.words(at + 0x44)[0])]
    block["goals"] = goals(member, member.at(member.words(at + 0x48)[0]))
    return block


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
    root = os.path.join(option("--game", "build/xbla"), "DATA_BE", "JETRADIO")
    data = read(os.path.join(root, "MISSIONDATA.AFS"), DATA, 2, 0xEC, rules)
    sets = read(os.path.join(root, "MISSIONSET.AFS"), SET, 1, 0x50, placements)
    with open(os.path.join(option("--out", "assets"), "missions.json"), "w") as f:
        json.dump({"data": data, "sets": sets}, f, separators=(",", ":"))
    blocks = [b for m in sets for b in m]
    print("%d rule members with %d blocks and %d events; %d placement members (%d of the older kind) with %s" % (
        len(data), sum(len(m["blocks"]) for m in data), sum(len(m["events"]) for m in data), len(sets), sum(not m for m in sets),
        ", ".join("%d %s" % (sum(len(d) for b in blocks for d in b[name]), name) for name in ("cans", "items", "pieces"))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
