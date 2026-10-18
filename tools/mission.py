"""Read where mission sets put vehicles.

    python tools/mission.py [--exe build/exe] [--game build/xbla] [--stage 1]

The game keeps its mission data in two archives. MISSIONDATA.AFS holds one script per mission (tag JMDc); its word at
+0x10 names the MISSIONSET.AFS member (tag JMSc) the mission uses. A set is a chain of blocks (next pointer at +0x50);
the pointer at +0x34 of a block leads to a table with one entry per sector of the stage, and each entry to a
null-terminated array of pointers to spawn records:

    word 0      vehicle type (an index into the stage's vehicle tables)
    words 1..3  position (floats)
    words 4..6  rotation (integers, 65536 per turn)
    word 9      filled in by the game with the vehicle it created

Which stage a set belongs to is not stored next to it. A set is given to the stage whose placed objects lie close
to nearly all of its spawn records; sets that fit two stages equally well are left out.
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


def set_of(data):
    """MISSIONSET member named by a mission data member, or None."""
    if data[:4] != b"JMDc":
        return None
    value = struct.unpack_from(">I", data, 0x10)[0]
    return value if value < 0x100 else None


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


def _grid(points):
    grid = {}
    for x, z in points:
        grid.setdefault((int(x // 100), int(z // 100)), []).append((x, z))
    return grid


def _near(grid, x, z, radius=100.0):
    cx, cz = int(x // 100), int(z // 100)
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            for px, pz in grid.get((cx + i, cz + j), ()):
                if (px - x) ** 2 + (pz - z) ** 2 <= radius * radius:
                    return True
    return False


_cache = {}


def stage_grids(image, game):
    """{stage: grid of the placed objects} of every stage the layout covers."""
    key = (id(image), game, "grids")
    if key not in _cache:
        import afs
        import layout
        root = os.path.join(game, "DATA_BE", "JETRADIO")
        grids = {}
        for stage, (name, member) in layout.STAGE_ARCHIVES.items():
            data = afs.Archive(os.path.join(root, name)).read(member)
            grids[stage] = _grid([(p.pos[0], p.pos[2]) for p in layout.read(stage, image, data)])
        _cache[key] = grids
    return _cache[key]


def assign_sets(image, game):
    """{stage: [(set member, [Spawn, ...])]} from how well the spawn records fit the placed objects of each stage."""
    key = (id(image), game)
    if key in _cache:
        return _cache[key]
    import afs
    root = os.path.join(game, "DATA_BE", "JETRADIO")
    grids = stage_grids(image, game)
    sets = afs.Archive(os.path.join(root, "MISSIONSET.AFS"))
    out = {stage: [] for stage in grids}
    for m in range(len(sets.members)):
        found = spawns(sets.read(m), m)
        if not found:
            continue
        scores = sorted(((sum(1 for sp in found if _near(g, sp.pos[0], sp.pos[2])) / len(found), st)
                         for st, g in grids.items()), reverse=True)
        best, stage = scores[0]
        runner = scores[1][0] if len(scores) > 1 else 0.0
        if best >= 0.8 and runner <= best - 0.1:
            out[stage].append((m, found))
    _cache[key] = out
    return out


def assign_people(image, game):
    """{stage: [set member]} of the crowds of each stage.

    A crowd belongs to the stage whose people tables cover at least half of its records (a record of a type without
    a model is spawned and thrown away by the game) and whose placed objects lie close to its waypoints, provided
    that stage fits its waypoints best and by at least 0.8 of them. Sets that fit two stages alike stay out.
    """
    key = (id(image), game, "people")
    if key in _cache:
        return _cache[key]
    import afs
    root = os.path.join(game, "DATA_BE", "JETRADIO")
    grids = stage_grids(image, game)
    covers = {stage: people_types(image, stage) for stage in grids}
    sets = afs.Archive(os.path.join(root, "MISSIONSET.AFS"))
    out = {stage: [] for stage in grids}
    for m in range(len(sets.members)):
        records = people_records(sets.read(m))
        if not records:
            continue
        points = [w for r in records for w in r.waypoints]
        scores = []
        for stage, g in grids.items():
            cover = sum(1 for r in records if r.type in covers[stage]) / len(records)
            pos = sum(1 for w in points if _near(g, w[0], w[2])) / len(points)
            scores.append((pos, cover, stage))
        contenders = sorted(((pos, stage) for pos, cover, stage in scores if cover >= 0.5), reverse=True)
        if contenders and contenders[0][0] >= 0.8:
            out[contenders[0][1]].append(m)
    _cache[key] = out
    return out


def mission_groups(game):
    """{set member: {crowd array index, ...}} of every mission script block.

    A MISSIONDATA member is a chain of script blocks (next pointer at +0xEC); each block is one mission of the stage
    it names at +0x10, and its script (offset +0x5C, 32-byte command records) spawns crowds with command 6, whose
    second word is the index of an array in the set's table at +0x30 and whose third word is the mission the array
    is registered to. So the crowds a set ever puts on the stage are the arrays its missions name.
    """
    key = (game, "missiongroups")
    if key in _cache:
        return _cache[key]
    import afs
    data = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONDATA.AFS"))
    out = {}
    for member in range(len(data.members)):
        blob = data.read(member)
        off = 0
        seen = set()
        while off is not None and 0 <= off < len(blob) - 0x100 and off not in seen and blob[off:off + 4] == b"JMDc":
            seen.add(off)
            name = struct.unpack_from(">I", blob, off + 0x10)[0]
            o = struct.unpack_from(">I", blob, off + 0x5C)[0]
            o = o - DATA_BASE if o else None
            while o is not None and 0 <= o <= len(blob) - 32:
                words = struct.unpack_from(">8I", blob, o)
                if words[0] == 0:
                    break
                if words[0] == 6:
                    out.setdefault(name, set()).add(words[1])
                o += 32
            nxt = struct.unpack_from(">I", blob, off + 0xEC)[0]
            off = nxt - DATA_BASE if nxt else None
    _cache[key] = out
    return out


def stage_spawns(image, stage, game):
    """Distinct vehicle spawn records over the mission sets that belong to a stage."""
    seen = {}
    for _, found in assign_sets(image, game).get(stage, []):
        for sp in found:
            key = (sp.kind, round(sp.pos[0]), round(sp.pos[2]), sp.rot[1])
            seen.setdefault(key, sp)
    return list(seen.values())


def stage_people(image, stage, game):
    """[Person] of a stage: the crowd arrays its missions spawn, the arrays whose records repeat as a whole left out.

    A crowd array a mission never names with command 6 never reaches the stage (the people the game shows during a
    mission are the arrays registered then, plus the ones earlier missions registered for it), and records of a type
    the stage has no model for are created and thrown away again, so both are dropped here.
    """
    key = (id(image), game, "stage", stage)
    if key in _cache:
        return _cache[key]
    import afs
    root = os.path.join(game, "DATA_BE", "JETRADIO")
    sets = afs.Archive(os.path.join(root, "MISSIONSET.AFS"))
    named = mission_groups(game)
    types = people_types(image, stage)
    groups = []
    for member in assign_people(image, game).get(stage, []):
        data = sets.read(member)
        by_mission = {}
        for person in people_records(data):
            if person.mission in named.get(member, ()) and person.type in types:
                by_mission.setdefault(person.mission, []).append(person)
        groups.extend(by_mission.values())
    seen = set()
    out = []
    for records in groups:
        group = tuple(r.key() for r in records)
        if group in seen:
            continue
        seen.add(group)
        out.extend(records)
    _cache[key] = out
    return out


def cans(image, game, field=0x38, size=16):
    """{stage: [(x, y, z, kind), ...]} the spray cans of each stage.

    A set block holds a table (+0x38) of sector entries; each entry leads to a null-terminated array of pointers to
    16-byte records `{x, y, z, kind}`. The game creates one pickup task (size 0xD0, `0x82383588`) per record: kind 0
    is the small yellow can, which comes back after a minute, any other kind the larger teal one, which is taken for
    good. Every mission set of a stage has its own cans; the positions of all of them are joined here.
    """
    import afs
    sets = assign_sets(image, game)
    arc = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONSET.AFS"))
    out = {}
    for stage, items in sets.items():
        found = {}
        for member, _ in items:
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


def start_candidates(image, game):
    """{stage: [(position, look at), ...]} where the missions of a stage begin, the most shared place first.

    A mission data block holds two points: its start position at +0x70 and what the camera looks at, at +0xA4.
    Missions of one stage begin in a few places; places closer than 60 units count as one.
    """
    import afs
    sets = assign_sets(image, game)
    stage_of = {m: st for st, items in sets.items() for m, _ in items}
    data = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONDATA.AFS"))
    found = {}
    for member in range(len(data.members)):
        blob = data.read(member)
        off = 0
        seen = set()
        while off is not None and 0 <= off < len(blob) - 0x100 and off not in seen and blob[off:off + 4] == b"JMDc":
            seen.add(off)
            stage = stage_of.get(struct.unpack_from(">I", blob, off + 0x10)[0])
            pos = struct.unpack_from(">3f", blob, off + 0x70)
            look = struct.unpack_from(">3f", blob, off + 0xA4)
            if stage and all(abs(v) < 1e5 for v in pos + look):
                found.setdefault(stage, []).append((pos, look))
            nxt = struct.unpack_from(">I", blob, off + 0xEC)[0]
            off = nxt - DATA_BASE if nxt else None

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


def starts(image, game):
    """{stage: (position, look at)}: the place most missions of a stage begin at."""
    return {stage: items[0] for stage, items in start_candidates(image, game).items()}


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    exe = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    wanted = argv[argv.index("--stage") + 1] if "--stage" in argv else None
    image = open(os.path.join(exe, "image.bin"), "rb").read()
    assigned = assign_sets(image, game)
    for stage in ("1", "2", "3", "5", "6"):
        if wanted and stage != wanted:
            continue
        found = stage_spawns(image, stage, game)
        kinds = {}
        for sp in found:
            kinds[sp.kind] = kinds.get(sp.kind, 0) + 1
        print("stage %s: sets %s, %d vehicle spawn points, types %s" %
              (stage, [m for m, _ in assigned[stage]], len(found), dict(sorted(kinds.items()))))
    for stage, (pos, look) in sorted(starts(image, game).items()):
        print("stage %s starts at (%.0f %.0f %.0f) looking at (%.0f %.0f %.0f)" % ((stage,) + tuple(pos) + tuple(look)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))


def lane_points(image, game):
    """{stage: [[(x, y, z), ...], ...]} the point lists of the table at +0x1C of the set blocks.

    The table is a run of shape descriptors and points; the points come in chains whose neighbours are close together.
    A point list is read as the floats of the table that follow each other within `LANE_LINK` units.
    """
    import afs
    sets = assign_sets(image, game)
    arc = afs.Archive(os.path.join(game, "DATA_BE", "JETRADIO", "MISSIONSET.AFS"))
    out = {}
    for stage, items in sets.items():
        chains = {}
        for member, _ in items:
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
