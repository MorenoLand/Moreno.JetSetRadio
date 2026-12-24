"""Read where mission sets put vehicles.

    python tools/mission.py [--game build/xbla] [--stage 1]

The game keeps its mission data in two archives. MISSIONDATA.AFS holds one script per mission (tag JMDc); its word at
+0x10 names the MISSIONSET.AFS member (tag JMSc) the mission uses. A set is a chain of blocks (next pointer at +0x50);
the pointer at +0x34 of a block leads to a table with one entry per sector of the stage, and each entry to a
null-terminated array of pointers to spawn records:

    word 0      vehicle type (an index into the stage's vehicle tables)
    words 1..3  position (floats)
    words 4..6  rotation (integers, 65536 per turn)
    word 9      filled in by the game with the vehicle it created

Which stage a set belongs to is the slot its missions name at +8 of the JMDc block (SLOTS); the placed objects cannot
decide it, as the stages are districts of one city whose objects meet at the borders (this file guessed by a fit
before 2026-10-18).
"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

DATA_BASE = 0x8CDE0000
SET_BASE = 0x8CDE6000
IMAGE_BASE = 0x82000000

# Executable tables that turn a vehicle type into a model: (high detail model table, texture list table, entries).
# Every stage has a few more tables behind these (low detail model, a second set); stage 2 uses one model for all.
VEHICLE_TABLES = {
    "1": (0x82D7EBC0, 0x82D7EC50, 18),
    "3": (0x82CD02D8, 0x82CDCC18, 13),
    "5": (0x82C9EA50, 0x82CA5C60, 18),
    "6": (0x82C93A18, 0x82C9CEF0, 18),
}
SINGLE_VEHICLE = {"2": (0x82D7FD64, 0x82D80094)}


def vehicle_model(image, stage, kind):
    """(object address in the host form, list header) for a vehicle type, or None."""
    def u32(a):
        return struct.unpack_from(">I", image, a - IMAGE_BASE)[0]
    if stage in SINGLE_VEHICLE:
        model, lists = SINGLE_VEHICLE[stage]
        return u32(model), u32(lists)
    if stage not in VEHICLE_TABLES:
        return None
    model, lists, count = VEHICLE_TABLES[stage]
    if not 0 <= kind < count:
        return None
    return u32(model + 4 * kind), u32(lists + 4 * kind)


# Executable tables that turn a people type into a model: (model table, list table, entries, list entries, type base).
# The game picks the set from the stage; the entries of a character are the objects of the people blob loaded with it.
# Stage 1's list table is shorter than its model table (no type past it has a model) and stages 5 and 6 share a table
# of 18 characters that they count as types 59 and up.
PEOPLE_TABLES = {
    "1": (0x82D92A68, 0x82D92B40, 45, 24, 0),
    "2": (0x82D92C30, 0x82D92D10, 56, 56, 0),
    "3": (0x82D92E80, 0x82D92F70, 60, 60, 0),
    "5": (0x82D930D0, 0x82D93118, 18, 18, 59),
    "6": (0x82D930D0, 0x82D93118, 18, 18, 59),
}

# Executable tables of the walk cycles: one motion pointer per variant, each into the ENEMY member the stage's people
# models come from. Every stage holds the same 25 cycles (the tables differ, the motions are copies). A record whose
# variant byte is 0x19 or over is not spawned, so the table is read that far.
MOTION_TABLES = {
    "1": 0x82D92BA0,
    "2": 0x82D92DF0,
    "3": 0x82D93060,
    "5": 0x82D93160,
    "6": 0x82D93160,
}
SPEED_TABLE = 0x82D96DE0       # (float speed, ushort sound, ushort interval) per variant
VARIANTS = 0x19


def _image_u32(image, address):
    return struct.unpack_from(">I", image, address - IMAGE_BASE)[0]


def people(image, stage):
    """[(type, object pointer, list pointer or None)] of a stage, the types without a model left out."""
    if stage not in PEOPLE_TABLES:
        return []
    models, lists, count, list_count, base = PEOPLE_TABLES[stage]
    out = []
    for t in range(count):
        o = _image_u32(image, models + 4 * t)
        if 0x20000000 <= o < 0x22000000:
            out.append((base + t, o, _image_u32(image, lists + 4 * t) if t < list_count else None))
    return out


def people_types(image, stage):
    """The types of a stage that have a model."""
    return {t for t, _, _ in people(image, stage)}


def walk_motions(image, stage, blob):
    """[motion or None] per variant of a stage, read out of the blob that holds the stage's people models.

    The pointers of the table are pre-linked like the model pointers of the member: they are file-internal addresses
    of the people load area (a runtime address 0x6C000000 on), so they rebase by masking.
    """
    import motion
    out = []
    for variant in range(VARIANTS):
        p = _image_u32(image, MOTION_TABLES[stage] + 4 * variant)
        p = 0x8C000000 | (p & 0x01FFFFFF) if 0x20000000 <= p < 0x22000000 else None
        out.append(motion.read(blob, p, 11) if p else None)
    return out


def walk_speeds(image):
    """[(speed, sound, interval)] per variant: the distance one update covers, and the sound of the walk."""
    return [struct.unpack_from(">fHH", image, SPEED_TABLE + 8 * v - IMAGE_BASE) for v in range(VARIANTS)]


class Person:
    __slots__ = ("type", "variant", "b2", "b3", "waypoints", "pitch", "yaw", "roll", "mission")

    def __init__(self, type, variant, b2, b3, waypoints, pitch, yaw, roll, mission):
        self.type = type
        self.variant = variant
        self.b2 = b2
        self.b3 = b3
        self.waypoints = waypoints
        self.pitch = pitch
        self.yaw = yaw
        self.roll = roll
        self.mission = mission

    def key(self):
        return (self.type, self.variant, self.b2, self.b3, self.waypoints, self.pitch, self.yaw, self.roll)


def people_records(data):
    """[Person] of a set member: its crowds, one array per mission behind the block's table at +0x30.

    Each array is a run of 20-byte records that ends at the first type 0xFF or of 0x4C or more:

        byte 0      type (into the stage's people tables)
        byte 1      variant (chooses speed and walk motion; a variant of 0x19 or more is not spawned)
        byte 2      a flag the reactions read
        byte 3      number of waypoints
        word 1      address of the waypoint array (three floats each; the walk loops over them)
        words 2..4  pitch, yaw, roll in 16.16 turns (the model turns 0x8000 beyond the yaw)

    All blocks of a member share the table, so only the first block's is read.
    """
    n = len(data)
    if data[:4] != b"JMSc" or n < 0x34:
        return []

    def u(o):
        return struct.unpack_from(">I", data, o)[0]

    def off(p):
        o = p - SET_BASE
        return o if 0 <= o < n else None

    table = off(u(0x30))
    if table is None:
        return []
    out = []
    mission = 0
    while table + 4 * mission + 4 <= n:
        a = off(u(table + 4 * mission))
        if a is None:
            break
        while a + 20 <= n:
            if data[a] == 0xFF or data[a] >= 0x4C:
                break
            type, variant, b2, b3 = data[a], data[a + 1], data[a + 2], data[a + 3]
            p = off(u(a + 4))
            waypoints = []
            if p is not None and b3 <= 64 and p + 12 * b3 <= n:
                waypoints = tuple(struct.unpack_from(">3f", data, p + 12 * k) for k in range(b3))
            if variant < 0x19 and waypoints:
                out.append(Person(type, variant, b2, b3, waypoints,
                                  *struct.unpack_from(">3I", data, a + 8), mission))
            a += 20
        mission += 1
    return out


class Spawn:
    __slots__ = ("kind", "pos", "rot", "sector", "mission")

    def __init__(self, kind, pos, rot, sector, mission):
        self.kind = kind
        self.pos = pos
        self.rot = rot
        self.sector = sector
        self.mission = mission


def spawns(data, mission):
    """Spawn records of every block of a set member."""
    n = len(data)
    if data[:4] != b"JMSc":
        return []

    def u(o):
        return struct.unpack_from(">I", data, o)[0]

    def off(p):
        o = p - SET_BASE
        return o if 0 <= o < n else None

    out = []
    o = 0
    seen_blocks = set()
    while o is not None and o not in seen_blocks and len(seen_blocks) < 32:
        seen_blocks.add(o)
        table = off(u(o + 0x34)) if u(o + 0x34) else None
        if table is not None:
            for sector in range(72):
                if table + 4 * sector + 4 > n:
                    break
                w = u(table + 4 * sector)
                a = off(w) if w else None
                if a is None:
                    continue
                count = 0
                while a + 4 <= n and count < 200:
                    e = u(a)
                    if e == 0:
                        break
                    eo = off(e)
                    if eo is None or eo + 40 > n:
                        break
                    kind, = struct.unpack_from(">i", data, eo)
                    pos = struct.unpack_from(">3f", data, eo + 4)
                    rot = struct.unpack_from(">3i", data, eo + 16)
                    out.append(Spawn(kind, pos, rot, sector, mission))
                    a += 4
                    count += 1
        nx = u(o + 0x50)
        o = off(nx) if nx else None
    return out


# The slot a mission block names at +8 is the stage the mission belongs to: an index into the executable's mission
# table `0x82D82E38`, which holds the first MISSIONDATA member of each stage (0, 12, 24, 36, 40, 46, 52 for
# STAGE1.AFS up to STAGE6.AFS and the last stage), and the blocks of every member of a stage name that stage's slot.
# This release has no STAGE4 (slot 3), and the port builds no last stage (slot 6).
SLOTS = {0: "1", 1: "2", 2: "3", 4: "5", 5: "6"}

_cache = {}


class Mission:
    """One block of a MISSIONDATA member: one mission of one stage."""

    __slots__ = ("stage", "set", "start", "look", "block", "commands")

    def __init__(self, stage, set, start, look, block, commands):
        self.stage = stage
        self.set = set
        self.start = start
        self.look = look
        self.block = block      # the block of the stage that is switched on first
        self.commands = commands


def missions(game):
    """[Mission] of every script block of MISSIONDATA, in member order.

    A member is a chain of blocks (next pointer at +0xEC), and a block names its stage at +8 (SLOTS) and the set it
    runs in at +0x10, where the mission begins at +0x70, what the camera looks at at +0xA4, and its script (at
    +0x5C) is a run of 32-byte commands that ends at one whose first word is 0. Members 17, 22, 38, 39 and 50 of
    this disc are stored little-endian (the unconverted pass of the missions): their tag says JMDc, but the game
    would read their words as garbage, so they are skipped here too.
    """
    key = (game, "missions")
    if key in _cache:
        return _cache[key]
    import afs
    data = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONDATA.AFS"))
    out = []
    for member in range(len(data.members)):
        blob = data.read(member)
        off = 0
        seen = set()
        while off is not None and 0 <= off < len(blob) - 0x100 and off not in seen and blob[off:off + 4] == b"JMDc":
            seen.add(off)
            if struct.unpack_from(">I", blob, off + 4)[0] != 2:
                break
            place = struct.unpack_from(">I", blob, off + 0x5C)[0]
            place = place - DATA_BASE if place else None
            commands = []
            while place is not None and 0 <= place <= len(blob) - 32:
                words = struct.unpack_from(">8I", blob, place)
                if words[0] == 0:
                    break
                commands.append(words)
                place += 32
            set_id = struct.unpack_from(">I", blob, off + 0x10)[0]
            out.append(Mission(SLOTS.get(struct.unpack_from(">I", blob, off + 8)[0]), set_id if set_id < 0x100 else None,
                               struct.unpack_from(">3f", blob, off + 0x70),
                               struct.unpack_from(">3f", blob, off + 0xA4),
                               struct.unpack_from(">I", blob, off + 0xD4)[0], tuple(commands)))
            nxt = struct.unpack_from(">I", blob, off + 0xEC)[0]
            off = nxt - DATA_BASE if nxt else None
    _cache[key] = out
    return out


def stage_sets(game):
    """{stage: [set member, ...]}: the sets the missions of a stage run in."""
    key = (game, "stagesets")
    if key not in _cache:
        found = {}
        for m in missions(game):
            if m.stage and m.set is not None:
                found.setdefault(m.stage, set()).add(m.set)
        _cache[key] = {stage: sorted(sets) for stage, sets in found.items()}
    return _cache[key]


def stage_spawns(stage, game):
    """Distinct vehicle spawn records over the sets the missions of a stage run in."""
    import afs
    data = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONSET.AFS"))
    seen = {}
    for member in stage_sets(game).get(stage, []):
        for sp in spawns(data.read(member), member):
            key = (sp.kind, round(sp.pos[0]), round(sp.pos[2]), sp.rot[1])
            seen.setdefault(key, sp)
    return list(seen.values())


# Two records of one type, variant and waypoint count whose waypoints are this close are one person. Every set that
# uses a crowd array keeps its own copy of it, and the copies differ by the ground height under a record (up to a unit
# on a step: the same stage-1 tram crowd sits at 197.7 in some sets and 196.7 in others) or by a face of a yaw (the
# same person turned for another mission). The game runs one set at a time, so only one copy of each person belongs in
# the stage; the fold below keeps the copy of the first set that carries it.
SAME_PLACE = 0.25      # units a copy of a person may stand sideways from the record it repeats
SAME_HEIGHT = 1.1      # units it may stand above or below it


def same_person(a, b):
    """Whether two crowd records describe the same person of the stage."""
    if a.type != b.type or a.variant != b.variant or len(a.waypoints) != len(b.waypoints):
        return False
    for wa, wb in zip(a.waypoints, b.waypoints):
        if abs(wa[0] - wb[0]) > SAME_PLACE or abs(wa[2] - wb[2]) > SAME_PLACE or abs(wa[1] - wb[1]) > SAME_HEIGHT:
            return False
    return True


def stage_people(image, stage, game):
    """[Person] of a stage: the crowd arrays its missions spawn, every person once.

    A crowd array a mission never names with command 6 never reaches the stage (the people the game shows during a
    mission are the arrays registered then, plus the ones earlier missions registered for it), and records of a type
    the stage has no model for are created and thrown away again, so both are dropped here. Only the mission blocks
    of the stage's own slot name arrays for it: a set that two stages name contributes only what each stage's
    missions ask for.

    The sets hold near-identical copies of the shared arrays; the records of a copy whose person already stands in
    the stage are left out (`same_person`), so each person is placed once (the scene used to draw the whole 146
    record street crowd of stage 2 twice, from two copies a tenth of a unit apart).
    """
    key = (id(image), game, "stage", stage)
    if key in _cache:
        return _cache[key]
    import afs
    data = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONSET.AFS"))
    named = {}
    for m in missions(game):
        if m.stage == stage and m.set is not None:
            named.setdefault(m.set, set()).update(w[1] for w in m.commands if w[0] == 6)
    types = people_types(image, stage)
    taken = {}
    out = []
    for member in stage_sets(game).get(stage, []):
        if member not in named:
            continue
        by_mission = {}
        for person in people_records(data.read(member)):
            if person.mission in named[member] and person.type in types:
                by_mission.setdefault(person.mission, []).append(person)
        for records in by_mission.values():
            # the records of one array are the stage's own crowd and stay together; only the copies of another
            # member are folded into them
            fresh = []
            for person in records:
                bucket = taken.setdefault((person.type, person.variant, len(person.waypoints)), [])
                if not any(same_person(person, other) for other in bucket):
                    fresh.append(person)
            for person in fresh:
                taken[(person.type, person.variant, len(person.waypoints))].append(person)
            out.extend(fresh)
    _cache[key] = out
    return out


def cans(game, field=0x38, size=16):
    """{stage: [(x, y, z, kind), ...]} the spray cans of each stage.

    A set block holds a table (+0x38) of sector entries; each entry leads to a null-terminated array of pointers to
    16-byte records `{x, y, z, kind}`. The game creates one pickup task (size 0xD0, `0x82383588`) per record: kind 0
    is the small yellow can, which comes back after a minute, any other kind the larger teal one, which is taken for
    good. Every mission set of a stage has its own cans; the positions of all of them are joined here.
    """
    import afs
    arc = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONSET.AFS"))
    out = {}
    for stage, members in stage_sets(game).items():
        found = {}
        for member in members:
            data = arc.read(member)
            n = len(data)
            if data[:4] != b"JMSc":
                continue

            def u(o):
                return struct.unpack_from(">I", data, o)[0]

            def off(p):
                o = p - SET_BASE
                return o if 0 <= o < n else None

            o = 0
            seen_blocks = set()
            while o is not None and o not in seen_blocks and len(seen_blocks) < 32:
                seen_blocks.add(o)
                table = off(u(o + field)) if u(o + field) else None
                for sector in range(72 if table is not None else 0):
                    if table + 4 * sector + 4 > n:
                        break
                    w = u(table + 4 * sector)
                    a = off(w) if w else None
                    if a is None:
                        continue
                    count = 0
                    while a + 4 <= n and count < 200:
                        e = u(a)
                        if e == 0:
                            break
                        eo = off(e)
                        if eo is None or eo + size > n:
                            break
                        x, y, z = struct.unpack_from(">3f", data, eo)
                        kind = u(eo + 12)
                        if max(abs(x), abs(y), abs(z)) < 1e5 and kind < 8:
                            found.setdefault((round(x, 1), round(y, 1), round(z, 1)), kind)
                        a += 4
                        count += 1
                nx = u(o + 0x50)
                o = off(nx) if nx else None
        out[stage] = [(x, y, z, kind) for (x, y, z), kind in sorted(found.items())]
    return out


def start_candidates(game):
    """{stage: [(position, look at), ...]} where the missions of a stage begin, the most shared place first.

    A mission data block holds two points: its start position at +0x70 and what the camera looks at, at +0xA4.
    Missions of one stage begin in a few places; places closer than 60 units count as one. The placeholder blocks
    (mission 0) of the unconverted members name (0, 1000, 0), which is no place of a stage and is left out.
    """
    found = {}
    for m in missions(game):
        if m.stage and m.start != (0.0, 1000.0, 0.0) and all(abs(v) < 1e5 for v in m.start + m.look):
            found.setdefault(m.stage, []).append((m.start, m.look))

    def near(a, b):
        return sum((a[i] - b[i]) ** 2 for i in range(3)) <= 60.0 ** 2

    out = {}
    for stage, items in found.items():
        ranked = sorted(range(len(items)), key=lambda i: (-sum(1 for o in items if near(items[i][0], o[0])), i))
        chosen = []
        for i in ranked:
            if not any(near(items[i][0], c[0]) for c in chosen):
                chosen.append(items[i])
        out[stage] = chosen
    return out


def start_block(game, stage, start):
    """The block of the stage that is on when a mission begins at the point (+0xD4 of the mission data block)."""
    return next((m.block for m in missions(game) if m.stage == stage and m.start == start), -1)


def starts(game):
    """{stage: (position, look at)}: the place most missions of a stage begin at."""
    return {stage: items[0] for stage, items in start_candidates(game).items()}


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    wanted = argv[argv.index("--stage") + 1] if "--stage" in argv else None
    sets = stage_sets(game)
    for stage in ("1", "2", "3", "5", "6"):
        if wanted and stage != wanted:
            continue
        found = stage_spawns(stage, game)
        kinds = {}
        for sp in found:
            kinds[sp.kind] = kinds.get(sp.kind, 0) + 1
        print("stage %s: sets %s, %d vehicle spawn points, types %s" %
              (stage, sets.get(stage, []), len(found), dict(sorted(kinds.items()))))
    for stage, (pos, look) in sorted(starts(game).items()):
        print("stage %s starts at (%.0f %.0f %.0f) looking at (%.0f %.0f %.0f)" % ((stage,) + tuple(pos) + tuple(look)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))


def lane_points(game):
    """{stage: [[(x, y, z), ...], ...]} the point lists of the table at +0x1C of the set blocks.

    The table is a run of shape descriptors and points; the points come in chains whose neighbours are close together.
    A point list is read as the floats of the table that follow each other within `LANE_LINK` units.
    """
    import afs
    arc = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONSET.AFS"))
    out = {}
    for stage, members in stage_sets(game).items():
        chains = {}
        for member in members:
            data = arc.read(member)
            n = len(data)
            if data[:4] != b"JMSc":
                continue
            o = 0
            seen = set()
            while o is not None and o not in seen and len(seen) < 32:
                seen.add(o)
                fields = [struct.unpack_from(">I", data, o + k)[0] - SET_BASE for k in (0x10, 0x14, 0x18, 0x1C, 0x24, 0x28, 0x2C, 0x30)]
                start = struct.unpack_from(">I", data, o + 0x1C)[0] - SET_BASE
                if 0 < start < n:
                    later = [v for v in fields if start < v < n]
                    end = min(later) if later else min(n, start + 0x8000)
                    chain = []
                    p = start
                    while p + 12 <= end:
                        x, y, z = struct.unpack_from(">3f", data, p)
                        ok = max(abs(x), abs(z)) < 4000 and -400 < y < 1500 and (abs(x) + abs(z)) > 1.0
                        if ok and (not chain or sum((a - b) ** 2 for a, b in zip((x, y, z), chain[-1])) < 200.0 ** 2):
                            chain.append((x, y, z))
                            p += 12
                            continue
                        if len(chain) >= 3:
                            chains[tuple(chain)] = chain
                        chain = []
                        p += 4
                    if len(chain) >= 3:
                        chains[tuple(chain)] = chain
                nx = struct.unpack_from(">I", data, o + 0x50)[0]
                o = nx - SET_BASE if 0 <= nx - SET_BASE < n else None
        out[stage] = list(chains.values())
    return out
