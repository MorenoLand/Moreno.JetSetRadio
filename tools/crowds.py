"""Export the crowds of the missions.

    python tools/crowds.py [--game build/xbla] [--exe build/exe] [--out assets]

A placement member (MISSIONSET.AFS) has a table at +0x30 with the crowds its missions put in a block of the stage (event 6). A crowd is a run
of 20 byte records, one a person, that ends at a type of 0x4C or more: type, way to walk, a flag for what follows a leap aside, how many
places the way has, the address of the places, and three angles. Most members share theirs, so every different crowd is written once.

Writes <out>/crowds.json {"lists": [[[type, walk, flag, pitch, yaw, roll, [place...]]...]...], "sets": [[list...]...],
"reacts": [the nine motions of those who leap aside, in the form of people.json],
"cries": [what a type says when it is startled: a sound of the bank of the stage, below 0 one of its sequences], "talks": [[sound or 0,
every so many ticks] for every walk]}.
"""
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import missions
import motion
import ninja
import program
import source

REACTS, KINDS = 0x90C09C, 9                    # the leaps of a bystander, a table of nine (FUN_00533340)
PEOPLE, PARTS, WALKS, TYPES = 0x8CAD0000, 11, 0x19, 0x4C
CRIES, TALKS = 0x910570, 0x9107D0              # what a type says when it is startled, and what is said with a walk every so often (FUN_00534270)
FIRST = 0x90C1F8                              # the walks of the first stage, to find the member the motions are in


def crowd(member, at):
    out = []
    while at + 20 <= len(member.raw) and member.raw[at] < TYPES:
        kind, walk, flag, count = member.raw[at:at + 4]
        if walk < WALKS:
            way = member.at(member.words(at + 4)[0])
            out.append([kind, walk, flag] + list(member.ints(at + 8, 3)) + [[member.floats(way + 12 * k, 3) for k in range(count)]])
        at += 20
    return out


def reacts(exe, game):
    image = program.Program(os.path.join(exe, "jetsetradio.exe"))
    here = lambda va: 0x8C000000 | (va & 0x01FFFFFF)
    wanted = [here(va) for va in image.i32(REACTS, KINDS)]
    walks = [here(va) for va in image.i32(FIRST, WALKS)]
    archive = afs.Archive(os.path.join(source.folder(game), "ENEMY.AFS"))
    for index in range(1, len(archive.members), 2):
        blob = ninja.Blob(archive.read(index), PEOPLE)
        found = [motion.read(blob, va, PARTS) for va in walks + wanted]
        if all(found):
            return [motion.as_json(m) for m in found[WALKS:]]
    raise ValueError("no member has the leaps")


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    game = option("--game", "build/xbla")
    archive = afs.Archive(os.path.join(source.folder(game), "MISSIONSET.AFS"))
    lists, places, sets = [], {}, []
    for index in range(len(archive)):
        member = missions.Member(archive.read(index), missions.SET, 1)
        sets.append([])
        for at in member.pointers(member.words(0x30)[0]) if member.raw[:4] == b"JMSc" and member.order == source.order else []:
            found = crowd(member, at)
            key = json.dumps(found)
            if key not in places:
                places[key] = len(lists)
                lists.append(found)
            sets[-1].append(places[key])
    image = program.Program(os.path.join(option("--exe", "build/exe"), "jetsetradio.exe"))
    cries = [image.i32(CRIES + 8 * k)[0] >> 16 for k in range(TYPES)]
    talks = [[word & 0xFFFF, word >> 16 & 0xFFFF] for word in (image.i32(TALKS + 8 * k + 4)[0] for k in range(WALKS))]
    leaps = reacts(option("--exe", "build/exe"), game)
    with open(os.path.join(option("--out", "assets"), "crowds.json"), "w") as f:
        json.dump({"lists": lists, "sets": sets, "reacts": leaps, "cries": cries, "talks": talks}, f, separators=(",", ":"))
    print("%d crowds with %d people, %d members, leaps of %s frames" % (len(lists), sum(len(c) for c in lists), sum(bool(s) for s in sets), [m["frames"] for m in leaps]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
