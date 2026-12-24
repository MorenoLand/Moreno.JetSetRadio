"""Write an object tree as a skinned glTF mesh.

The vertices of a tree follow the object that wrote them (see ninja.read_tree), and the strips that join the
parts of a body refer to vertices of neighbouring objects. As a skin with one joint per vertex they stretch the
same way when the joints move.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import edges
import extract
import ninja
import pvr
import recipe

TURN = 6.283185307179586 / 65536.0
FPS = 30.0
ADDED = (4, 1)                                 # the factors of a strip that only makes things brighter


def _pictures(shown, keys):
    """The textures of a body for recipe.py, None when one of them has no place in the archives."""
    out = {}
    for texture, found in shown.items():
        origin = found and getattr(found[1], "origin", None)
        if found and not origin:
            return None
        if found:
            keys += [] if found[0] in keys else [found[0]]
            out[texture] = [keys.index(found[0]), *origin, int(bool(found[2]))]
    return out


def add_skinned_tree(builder, blob, objs, root, texture_for, name, translation=None, rotation=None, style=None, kind=None):
    """Add the tree at root to the builder.

    texture_for(texture id) returns (key, png bytes, has alpha) or None for an untextured polygon.
    style(primitive), when given, returns the name of its material or None to leave it out; it sees the volumes too.
    kind is the name of that style for recipe.py.
    Without it a strip that is added to what is behind it gets a material called "add".
    translation and rotation, when given, replace the position and angles of the root object.
    Returns [(object, node index)] in tree order, the joints of the skin.
    """
    shown = {}

    def asked(texture):
        shown[texture] = texture_for(texture)
        return shown[texture]

    with recipe.Note(builder) as note:
        order = _add_skinned_tree(builder, blob, objs, root, asked, name, translation, rotation, style)
        pictures, place = _pictures(shown, builder.keys), recipe.place(blob)
        if place and pictures is not None and (translation is None) == (rotation is None) and (style is None) == (kind is None):
            builder.bodies[len(builder.steps)] = [node for _, node in order]
            note.step = ["body", place, root, name, pictures] + ([[list(translation), list(rotation)]] if translation is not None else [[]] if kind else []) + ([kind] if kind else [])
    return order


def _add_skinned_tree(builder, blob, objs, root, texture_for, name, translation, rotation, style):
    nodes, prims = ninja.read_tree(blob, objs, root)
    worlds = ninja.world_matrices(nodes)
    index = {}
    order = []
    for n, (o, parent) in enumerate(nodes):
        angles = [0.0] * 3 if o.flags & 0x02 else [a * TURN for a in o.rot]
        rest = ninja.quaternion(ninja.rotation_matrix(angles, o.flags))
        pos = (0.0, 0.0, 0.0) if o.flags & 0x01 else o.pos
        scale = (1.0, 1.0, 1.0) if o.flags & 0x04 else o.scale
        if parent is None:
            node = builder.add_node(name, None, None, translation if translation is not None else pos,
                                    rotation if rotation is not None else rest, scale)
        else:
            node = builder.add_node("%s_part%02d" % (name, n), None, index[parent], pos, rest, scale)
        index[o.addr] = node
        order.append((o, node))

    groups = {}
    for p in prims:
        label = style(p) if style else "add" if p.blend == ADDED else None
        if not p.indices or (label is None if style else p.volume):
            continue
        # how much of a polygon without colours of its own is seen is up to its diffuse; what is all clear is not drawn
        seen = p.diffuse >> 24 if style is None and label is None and p.alpha and all(c is None for c in p.colors) else 255
        if seen == 0:
            continue
        fades = style is None and label is None and p.alpha and any(c is not None and c >> 24 < 255 for c in p.colors)
        reflects = style is not None and p.mirror >= 0 and label.startswith("glass")
        picture = p.mirror if reflects else p.texture
        found = texture_for(picture) if picture >= 0 else None
        if found:
            sheet = 0 if reflects else edges.settle(p, *edges.size(found[1]))
            png = pvr.png_bytes(*edges.mirrored(*edges.pixels(found[1]), sheet)) if sheet & (edges.ACROSS | edges.DOWN) else found[1]
            found = ((found[0], sheet), png, found[2])
        own = style is None and p.ignore_light          # drawn in its own colour whatever the light
        key = (found[0] if found else None, p.double_sided, label, seen < 255 or fades, own)
        g = groups.setdefault(key, {"positions": [], "uvs": [], "colors": [], "indices": [], "joints": [],
                                    "normals": [], "found": found})
        base = len(g["positions"])
        for pos, nrm, uv, col, owner in zip(p.positions, p.normals, p.uvs, p.colors, p.owners):
            g["positions"].append(ninja.transform_point(worlds[owner], pos))
            g["normals"].append(ninja.transform_normal(worlds[owner], nrm) if nrm is not None else None)
            g["uvs"].append(((nrm[0] + 1.0) * 0.5, (nrm[1] + 1.0) * 0.5) if reflects and nrm is not None else uv)
            g["colors"].append(extract._color(col, p.diffuse, found is not None and style is None, p.alpha))
            g["joints"].append(owner)
        g["indices"] += [base + i for i in p.indices]
    out = []
    for (key, double, label, clear, own), g in groups.items():
        image, mask = None, False
        if g["found"]:
            _, png, mask = g["found"]
            image = builder.image(key, png, key[1] == edges.HELD)
        lit = not own and all(n is not None for n in g["normals"])
        out.append({"positions": g["positions"], "uvs": g["uvs"], "colors": g["colors"], "indices": g["indices"],
                    "joints": g["joints"], "normals": g["normals"] if lit else None,
                    "material": builder.material(image, (1.0, 1.0, 1.0, 1.0), double, mask, clear or style is None and label == "add", unlit=not lit, name=label)})
    if out:
        mesh = builder.mesh("%s_body" % name, out)
        skin = builder.skin([n for _, n in order], [ninja.inverse_affine(w) for w in worlds])
        builder.add_node("%s_skin" % name, mesh, None, skin=skin)
    return order


def add_shadow(builder, blob, objs, root, joints, name):
    """The body that casts the shadow, a tree of volumes with the bones of the drawn one or the first of them: <name>_shadow on its joints."""
    with recipe.Note(builder) as note:
        _add_shadow(builder, blob, objs, root, joints, name)
        body, place = recipe.body(builder, joints), recipe.place(blob)
        note.step = ["shadow", body, place, root, name] if place and body is not None else None


def _add_shadow(builder, blob, objs, root, joints, name):
    nodes, prims = ninja.read_tree(blob, objs, root)
    worlds = ninja.world_matrices(nodes)
    if len(nodes) > len(joints):
        raise ValueError("%s: %d bones in the shadow, %d in the body" % (name, len(nodes), len(joints)))
    part = {"positions": [], "uvs": [], "colors": [], "indices": [], "joints": [], "normals": None}
    for p in prims:
        if p.volume:
            base = len(part["positions"])
            part["positions"] += [ninja.transform_point(worlds[owner], pos) for pos, owner in zip(p.positions, p.owners)]
            part["joints"] += p.owners
            part["indices"] += [base + i for i in p.indices]
    if part["indices"]:
        part["uvs"] = [(0.0, 0.0)] * len(part["positions"])
        part["colors"] = [(255, 255, 255, 255)] * len(part["positions"])
        part["material"] = builder.material(None, (1.0, 1.0, 1.0, 1.0), True, False, name="shadow")
        builder.add_node("%s_shadow" % name, builder.mesh("%s_shade" % name, [part]), None, skin=builder.skin(joints[:len(nodes)], [ninja.inverse_affine(w) for w in worlds]))


def add_motions(builder, nodes, motions, index):
    """The motions of a tree as animations m000, m001 ...; `index` has the node of every object address."""
    with recipe.Note(builder) as note:
        _add_motions(builder, nodes, motions, index)
        body, places = recipe.body(builder, [index[o.addr] for o, _ in nodes]), [m.place for m in motions]
        if body is not None and all(places) and len({id(blob) for blob, _, _ in places}) == 1 and recipe.place(places[0][0]):
            note.step = ["moves", body, recipe.place(places[0][0]), [recipe.motion(m) for m in motions]]


def _add_motions(builder, nodes, motions, index):
    # a channel a motion leaves out keeps the object's own value; every animation says so, because the player
    # keeps whatever the previous one set on a joint it does not key
    rest = []
    for o, _ in nodes:
        angles = [0.0] * 3 if o.flags & 0x02 else [a * TURN for a in o.rot]
        rest.append(((0.0, 0.0, 0.0) if o.flags & 0x01 else tuple(o.pos),
                     ninja.quaternion(ninja.rotation_matrix(angles, o.flags)),
                     (1.0, 1.0, 1.0) if o.flags & 0x04 else tuple(o.scale)))
    for k, m in enumerate(motions):
        channels = []
        for n, (o, _) in enumerate(nodes):
            entry = m.entries[n]
            node = index[o.addr]
            if "pos" not in entry:
                channels.append((node, "translation", [rest[n][0]]))
            if "ang" not in entry:
                channels.append((node, "rotation", [rest[n][1]]))
            if "scl" not in entry:
                channels.append((node, "scale", [rest[n][2]]))
            if "pos" in entry:
                channels.append((node, "translation", [tuple(v) for v in entry["pos"]]))
            if "ang" in entry:
                quats = []
                last = None
                for a in entry["ang"]:
                    q = ninja.quaternion(ninja.rotation_matrix([v * TURN for v in a], o.flags))
                    if last is not None and sum(x * y for x, y in zip(q, last)) < 0:
                        q = tuple(-x for x in q)
                    quats.append(q)
                    last = q
                channels.append((node, "rotation", quats))
            if "scl" in entry:
                channels.append((node, "scale", [tuple(v) for v in entry["scl"]]))
        if channels:
            builder.add_animation("m%03d" % k, channels, FPS)
