"""What a model file is made of, for the game to make it from the archives itself (scripts/core/made_models.gd).

While tools/rig.py adds trees, shadows and motions to a builder it notes where in the archives they are; a file that has nothing else in
it is listed in assets/models.json when it is saved:

    ["body", [archive, member, base], address, name, {texture: [number, archive, member, place, clear]}, [place, turn], kind]    (the last two only when given)
    ["shadow", number of the body, [archive, member, base], address, name]
    ["clip", number of the body, [archive, member, base], address or [address], name]    (only what the motion moves)
    ["names", {material: name}]
    ["shot", name, frames, [[number of the body, [archive, member, base], [shot, object], whether it starts again], ...]]    one animation of them all
    The bodies of a scene of the story have [shot, object] for an address as well: the block itself says where these are.
    ["items", [archive, member, base], [archive, member, place], [[name, address, address of the motion or 0], ...]]    the whole file of the cans
    ["letters", [[[archive, member, base], [address, ...]], ...]]    the whole file of the letters: the trees of the shapes of each
    ["moves", number of the body, [archive, member, base], [address, or [address] with keys on single frames, ...]]

The number of a texture tells the ones that are the same in the file. The addresses are those of the block the member is loaded at.
"""
import atexit
import json
import os

_listed = {}


class Stage:
    """The recipe of a stage, recipes/stage<n>.json:

    sources    [archive, member, base]
    bindings   {texture: [archive, member, place]}, by number
    steps      ["place", source, [[address, place or null, group or null, binding or [[address, binding], ...]], ...]]
                   the objects of trees go to groups of triangles; without a group only their closed bodies count
               ["cards", group, height, [[archive, member, place], ...]]    triangles above the height go
               ["group", group, name, [x, y, z] or null, whether it is split]    a mesh of a group, the last two its origin
               ["figure", source, address, name, binding], ["node", name]
               ["tree", source, address, name, binding]    an object a node, below the last node
    """

    def __init__(self):
        self.sources, self.bindings, self.steps, self._known, self._places = [], [], [], {}, {}

    def source(self, blob):
        at = place(blob)
        if at not in self.sources:
            self.sources.append(at)
        return self.sources.index(at)

    def binding(self, slots):
        key = tuple(sorted((texture, tuple(bound[:3])) for texture, bound in slots.items() if bound))
        if key not in self._known:
            self._known[key] = len(self.bindings)
            self.bindings.append({texture: list(bound) for texture, bound in key})
        return self._known[key]

    def placed(self, matrix, pos, rot=(0, 0, 0), scl=(1.0, 1.0, 1.0)):
        """Remembers what a matrix is made of: a place, angles and, when it is not one, a size."""
        short = lambda values: [float("%.9g" % v) for v in values]
        self._places[id(matrix)] = matrix, short(pos) + list(rot) + (short(scl) if tuple(scl) != (1.0, 1.0, 1.0) else [])
        return matrix

    def made_of(self, matrix):
        return self._places[id(matrix)][1] if matrix is not None else None

    def save(self, out_dir, name):
        os.makedirs(os.path.join(out_dir, "recipes"), exist_ok=True)
        with open(os.path.join(out_dir, "recipes", name + ".json"), "w") as f:
            json.dump({"sources": self.sources, "bindings": self.bindings, "steps": self.steps}, f, separators=(",", ":"))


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


def shot(builder, name, length, moves):
    """The step for the animation of a scene of the story; moves has (nodes, motion, whether it starts again)."""
    rows = [[body(builder, nodes), m.place and place(m.place[0]), m.place and motion(m), int(bool(loops))] for nodes, m, loops in moves]
    return ["shot", name, length, rows] if all(row[0] is not None and row[1] for row in rows) else None


def listed(out_dir, file, steps):
    """Lists a file that is no model."""
    _listed.setdefault(out_dir.replace("\\", "/").rstrip("/") + "/", {})[file] = steps


def whole(builder, steps):
    """The steps of a file whose exporter knows them all."""
    builder.steps, builder.noted, builder.named = steps, sizes(builder), names(builder)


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
