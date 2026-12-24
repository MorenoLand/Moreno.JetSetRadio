"""Write the motion table of the skaters: assets/motions.json.

    python tools/motions.py [--exe DIR] [--game DIR] [--out FILE]

A motion id of the player is a record of 0x40 bytes at 0x902488 of the executable (the half at 0x9024a8 is
used while a trick is running). The first half is

    +0  int    kind        the animation handler: 0 a loop, 1 rolling, 2 gesture, 3 skate, 4 boost, 5 a loop,
                           6 a clip and the one after it, 7 a clip once, 8 and 9 the stairs
    +4  float  rate        playback rate of the clip, before the speed factor
    +8  int    anim        the animation number, an index into the table at 0x9019e8; -1 for the motions
                           that are played procedurally (4 to 8)
    +c  int    anim_b      a second clip, for the handlers that blend two
    +10 float  scale       how much of the fade into the motion a tick adds
    +1c int    flags       bit 0 and 1 fold the root angle on the way out, bit 6 on the way in

The table at 0x9019e8 holds 16-byte entries per animation number:

    +0  int    normal      the slot in the character file, with energy left
    +4  int    alternate   the slot without energy, -1 for none
    +8  int    always      the entry is a real animation
    +c  int    root        root flags

So a motion id reaches its clip in two hops: T2[id].anim -> T1[anim].normal. The motions without a clip
(4 to 8) use their own id as the animation number.

The slots are the `m%03d` names of the exported characters. The root yaw of every slot comes from the
character files (build/rootyaw.py prints the same); only the reverts turn the skater around.
"""
import csv
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import ninja
import play
import source

T1 = 0x9019E8          # 16-byte entries: slot, slot without energy, always, root flags
T2 = 0x902488          # 0x40-byte records, two 0x20 halves
T2_ALT = 0x9024A8
MOTIONS = 169
ANIMS = 170
SLOTS = 176
PROCEDURAL = range(4, 11)   # the motions whose clips are chosen by their own handler


def offset(data, va):
    """File offset of a virtual address of the executable."""
    rva = va - 0x400000
    if 0x1000 <= rva < 0x2162E6:
        return 0x400 + (rva - 0x1000)
    if 0x218000 <= rva < 0x404000:
        return 0x216800 + (rva - 0x218000)
    if 0x404000 <= rva < 0xA19CF8:
        return 0x401E00 + (rva - 0x404000)
    raise ValueError("address %08x is not in a section" % va)


def record(data, base, index):
    at = offset(data, base) + index * 0x40
    kind, = struct.unpack_from("<i", data, at)
    rate, = struct.unpack_from("<f", data, at + 4)
    anim, anim_b = struct.unpack_from("<ii", data, at + 8)
    scale, = struct.unpack_from("<f", data, at + 0x10)
    flags, = struct.unpack_from("<i", data, at + 0x1C)
    blend_kind, = struct.unpack_from("<i", data, at + 0x14)
    blend_step, = struct.unpack_from("<f", data, at + 0x18)
    return {"kind": kind, "rate": rate, "anim": anim, "anim_b": anim_b, "scale": scale, "flags": flags,
            "blend_kind": blend_kind, "blend_step": blend_step}


def wrap(v):
    return struct.unpack("<h", struct.pack("<H", v & 0xFFFF))[0]


def member_of(exe_dir, index):
    """PLAY container member of a character, in character id order."""
    found = []
    with open(os.path.join(exe_dir, "load_lists.tsv"), newline="") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            if row["partition"] == "4" and row["type"] == "6" and row["destination"] == "20801000":
                found.append(int(row["member"]))
            if len(found) == 16:
                break
    return found[index]


def slots_of(game_dir, exe_dir):
    """Frame count and net root yaw of every animation slot, from the first character."""
    arc = afs.Archive(os.path.join(source.folder(game_dir), "PLAYER.AFS"))
    c = play.Character(arc.read(member_of(exe_dir, 0)), arc.read(member_of(exe_dir, 0) + 1))
    motions = c.motions(len(ninja.tree_nodes(c.objects, c.trees[0])))
    out = []
    for m in motions:
        entry = m.entries[0].get("ang")
        keys = [sum(bit for name, bit in (("pos", 1), ("ang", 2), ("scl", 4)) if name in e) for e in m.entries]
        out.append({"frames": m.frames, "yaw": wrap(entry[-1][1] - entry[0][1]) if entry else 0, "keys": keys})
    while len(out) < SLOTS:
        out.append({"frames": 0, "yaw": 0, "keys": []})
    return out


def main(argv):
    exe_dir = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    game_dir = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    out = argv[argv.index("--out") + 1] if "--out" in argv else "assets/motions.json"
    with open(os.path.join(exe_dir, "jetsetradio.exe"), "rb") as f:
        data = f.read()
    t1 = offset(data, T1)
    table = []
    for i in range(ANIMS):
        normal, alternate, always, root = struct.unpack_from("<4i", data, t1 + i * 0x10)
        table.append({"normal": normal, "alternate": alternate, "always": always, "root": root})
    slots = slots_of(game_dir, exe_dir)
    motions = []
    for i in range(MOTIONS):
        entry = {"normal_def": record(data, T2, i), "alternate_def": record(data, T2_ALT, i)}
        for half in ("normal_def", "alternate_def"):
            anim = entry[half]["anim"]
            if anim < 0:
                anim = i if i in PROCEDURAL else -1
            if 0 <= anim < ANIMS:
                entry[half]["slot"] = table[anim]["normal"]
                entry[half]["slot_alt"] = table[anim]["alternate"]
                entry[half]["root_flags"] = table[anim]["root"]
                entry[half]["once"] = table[anim]["always"]
            else:
                entry[half]["slot"] = -1
                entry[half]["slot_alt"] = -1
                entry[half]["root_flags"] = 0
                entry[half]["once"] = 0
            # the second clip of a kind 6 motion, which follows the first
            b = entry[half]["anim_b"]
            if 0 <= b < ANIMS:
                entry[half]["slot_b"] = table[b]["normal"]
                entry[half]["slot_b_alt"] = table[b]["alternate"]
                entry[half]["once_b"] = table[b]["always"]
            else:
                entry[half]["slot_b"] = -1
                entry[half]["slot_b_alt"] = -1
                entry[half]["once_b"] = 0
        motions.append(entry)
    with open(out, "w") as f:
        json.dump({"motions": motions, "slots": slots, "anims": table, "tick": 1.0 / 30.0}, f, indent=1)
    for i, m in enumerate(motions):
        d = m["normal_def"]
        yaw = slots[d["slot"]]["yaw"] if 0 <= d["slot"] < len(slots) else 0
        print("%3d  kind %d  rate %.2f  anim %4d  slot %3d %3d  frames %3d  root %+6d  flags %2d" % (
            i, d["kind"], d["rate"], d["anim"], d["slot"], d["slot_alt"],
            slots[d["slot"]]["frames"] if 0 <= d["slot"] < len(slots) else 0, yaw, d["flags"]))
    print("%d motions, %d slots -> %s" % (len(motions), len(slots), out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
