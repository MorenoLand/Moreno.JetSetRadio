"""What a model file is made of, for the game to make it from the archives itself (scripts/core/made_models.gd).

While tools/rig.py adds trees, shadows and motions to a builder it notes where in the archives they are; a file that has nothing else in
it is listed in assets/models.json when it is saved:

    ["body", [archive, member, base], address, name, {texture: [number, archive, member, place, clear]}, [place, turn]]    (the last only when given)
    ["shadow", number of the body, [archive, member, base], address, name]
    ["clip", number of the body, [archive, member, base], address or [address], name]    (only what the motion moves)
    ["names", {material: name}]
    ["moves", number of the body, [archive, member, base], [address, or [address] with keys on single frames, ...]]

The number of a texture tells the ones that are the same in the file. The addresses are those of the block the member is loaded at.
"""
import atexit
import json
import os

_listed = {}


def sizes(builder):
    return [len(part) for part in (builder.nodes, builder.meshes, builder.materials, builder.animations, builder.skins)]


def names(builder):
    return [m.get("name") for m in builder.materials]


def place(blob):
    origin = getattr(blob.data, "origin", None)
    return [*origin, blob.base] if origin else None


class Note:
    """Around a step of rig.py: what the step adds to the builder is accounted for when all of it is known."""

    def __init__(self, builder):
        self.builder, self.before, self.step = builder, sizes(builder), None

    def __enter__(self):
        return self

    def __exit__(self, *failed):
        if self.step and not failed[0]:
            self.builder.steps.append(self.step)
            self.builder.noted = [n + after - before for n, before, after in zip(self.builder.noted, self.before, sizes(self.builder))]
            self.builder.named += names(self.builder)[len(self.builder.named):]


def body(builder, order):
    """The number of the body whose joints these nodes are."""
    return next((n for n, nodes in builder.bodies.items() if nodes[:len(order)] == list(order)), None)


def motion(m):
    blob, at, keyed = m.place
    return [at] if keyed else at


def clip(builder, nodes, m, name):
    """The step for one motion that is added under a name of its own."""
    number, at = body(builder, nodes), m.place and place(m.place[0])
    return ["clip", number, at, motion(m), name] if at and number is not None else None


def saved(builder, path):
    out_dir, _, file = path.replace("\\", "/").partition("models/")
    if file and builder.steps and builder.noted == sizes(builder):
        given = {n: name for n, (name, before) in enumerate(zip(names(builder), builder.named)) if name != before}
        _listed.setdefault(out_dir, {})["models/" + file] = builder.steps + ([["names", given]] if given else [])
    elif file:
        _listed.setdefault(out_dir, {})["models/" + file] = None


@atexit.register
def write():
    for out_dir, files in _listed.items():
        path = os.path.join(out_dir, "models.json")
        known = {}
        if os.path.exists(path):
            with open(path) as f:
                known = json.load(f)
        known.update(files)
        with open(path, "w") as f:
            f.write("{\n" + ",\n".join("%s:%s" % (json.dumps(name), json.dumps(steps, separators=(",", ":"))) for name, steps in sorted(known.items()) if steps) + "\n}\n")
