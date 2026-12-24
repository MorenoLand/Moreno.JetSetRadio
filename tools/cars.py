"""What happens to the parked cars of a stage (FUN_0042A920 and FUN_00427360): what each kind reacts to, what is left of it, and the
sparks, the puff and the flames.

Usage:
    python tools/cars.py [--game build/xbla] [--exe build/exe] [--out assets]

The cars themselves, their wrecks and the flat ones are in the model of the stage (tools/extract.py), their usual solids in
props/stage<N>.json (tools/props.py)."""
import json
import os
import struct
import sys

import glb
import motion
import ninja
import props
import rig
import texbind

# in the memory image: the models and the texture lists of the wrecks and of the flat cars, and how many kinds there are
WRECKS = {"1": (0x82D7EC98, 0x82D7ED28, 9), "3": (0x82CD0340, 0x82CDCC40, 10), "5": (0x82C9EAE0, 0x82CA5CA0, 17)}
FLATS = {"1": (0x82D7ED70, 0x82D7EE00, 9), "3": (0x82CD03A8, 0x82CDCC68, 10)}
# in the program: the solids of the flat cars, and whether a kind reacts to a blast, to a tank, to fire, and rocks when it is touched;
# the tables of the stages 5 and 6 that are not here are never written, so they are 0. A kind
# without a model has nothing but its solid
REACTS = {"1": (0x8F85F8, 0x8F8640, 0x8F8688, 0x8F86D0, 0x8F8718, 9), "3": (0x8456F4, 0x84571C, 0x845744, 0x84576C, 0x845794, 10),
          "5": (0, 0x812380, 0, 0, 0x8123C8, 18), "6": (0, 0, 0, 0, 0x806BE8, 17)}
JUMPS = {"1": 0x8F76BC, "3": 0x8457BC, "5": 0x81111C}
# {name: (model, motion) in the program, the texture list in the image}; the puff has no pictures
EFFECTS = {"1": {"spark": (0x8F7954, 0x8F8760, 0x82D7EFFC), "puff": (0x8F8774, 0x8F8778, 0)},
           "3": {"spark": (0x8457C0, 0x8457C4, 0x82CD6CCC), "puff": (0x8457D0, 0x8457D4, 0)},
           "5": {"spark": (0x81123C, 0x811324, 0x82CA5CE0), "puff": (0x8115DC, 0x81172C, 0)}}
FLAMES = {"1": 0x82D7F018, "3": 0x82CDCC90}


def word(image, address):
    return struct.unpack_from(">I", image, address - texbind.BASE)[0]


def host(address):
    return 0x8C000000 | (address & 0x01FFFFFF) if address else 0


def reacts(stage, stand):
    """Per kind: the solid of the flat car, and what it reacts to."""
    if stage not in REACTS:
        return []
    *tables, count = REACTS[stage]
    hulls, blast, tank, fire, rocks = [stand.program_words(at, count) if at else (0,) * count for at in tables]
    return [{"flat": stand.shapes(hulls[k]) if tank[k] else [], "blast": blast[k] != 0, "tank": tank[k] != 0, "fire": fire[k] != 0, "rocks": rocks[k] != 0}
            for k in range(count)]


def remains(image, stage, stand):
    """What a kind can turn into: {name of the node: (root, list)}."""
    out = {}
    for kind, how in enumerate(reacts(stage, stand)):
        for name, tables, wanted in (("wreck", WRECKS, how["blast"] or how["fire"]), ("flat", FLATS, how["tank"])):
            if wanted and stage in tables and kind < tables[stage][2]:
                model, listed, _ = tables[stage]
                out["%s_%d" % (name, kind)] = (host(word(image, model + 4 * kind)), word(image, listed + 4 * kind))
    return out


def effect(bindings, pictures, stand, stage, name, out_dir):
    tree, move, listed = EFFECTS[stage][name]
    root = host(stand.program_words(tree, 1)[0])
    nodes = ninja.tree_nodes(stand.objects, root)
    slots = bindings.choose(bindings.header(word(bindings.image, listed)), "STAGE" + stage) if listed else {}

    def picture(number):
        bound = slots.get(number)
        return (bound[:3],) + pictures.get(*bound[:3]) if bound else None

    builder = glb.Builder()
    order = rig.add_skinned_tree(builder, stand.blob, stand.objects, root, picture, name)
    found = stand.motion(stand.program_words(move, 1)[0], len(nodes))
    rig.add_motions(builder, nodes, [found], {o.addr: node for o, node in order})
    file = "models/cars/stage%s_%s.glb" % (stage, name)
    builder.save(os.path.join(out_dir, file))
    return {"file": file, "frames": found.frames}


def flames(bindings, pictures, stage, out_dir):
    slots = bindings.choose(bindings.header(word(bindings.image, FLAMES[stage])), "STAGE" + stage) if stage in FLAMES else {}
    files = ["images/cars/stage%s_flame%d.png" % (stage, n) for n in sorted(slots)]
    for n, file in zip(sorted(slots), files):
        with open(os.path.join(out_dir, file), "wb") as f:
            f.write(pictures.get(*slots[n][:3])[0])
    return files


def export(game, exe, out_dir):
    from extract import Pictures      # that one takes the wrecks from here
    bindings = texbind.Bindings(exe, game)
    pictures = Pictures(os.path.join(game, "DATA_BE", "JETRADIO"))
    for folder in ("models", "images"):
        os.makedirs(os.path.join(out_dir, folder, "cars"), exist_ok=True)
    out = {}
    for stage in REACTS:
        stand = props.Stage(stage, game, exe)
        out[stage] = {"kinds": reacts(stage, stand), "flames": flames(bindings, pictures, stage, out_dir)}
        if stage in JUMPS:
            out[stage]["jump"] = motion.as_json(stand.motion(stand.program_words(JUMPS[stage], 1)[0], 3))
            out[stage].update({name: effect(bindings, pictures, stand, stage, name, out_dir) for name in EFFECTS[stage]})
    with open(os.path.join(out_dir, "cars.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, separators=(",", ":"))
    return out


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    option = lambda name, other: argv[argv.index(name) + 1] if name in argv else other
    for stage, known in export(option("--game", "build/xbla"), option("--exe", "build/exe"), option("--out", "assets")).items():
        print("stage %s: %d kinds, %d react to a blast, %d to a tank, %d to fire, %d rock" % (
            stage, len(known["kinds"]), *(sum(k[what] for k in known["kinds"]) for what in ("blast", "tank", "fire", "rocks"))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
