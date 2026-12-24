"""Convert game data from the unpacked package into files the engine project loads.

    python tools/extract.py [--stage NAME ...] [--game DIR] [--exe DIR] [--out DIR] [--flip-z]

--game   the unpacked package (default build/xbla)
--exe    the folder with jetsetradio.exe and what manifest.py wrote (default build/exe)
--out    the assets folder (default assets)
--stage  stage geometry to export as assets/models/stage<NAME>.glb: 1 2 3 5 6 last (default: 1 2 3 5 6)
--flip-z mirror the geometry on the Z axis
"""
import json
import math
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import cars
import collision
import edges
import glb
import layout
import mission
import motion
import ninja
import props
import program
import pvr
import recipe
import shades
import source
import spots
import traffic
import texbind

# stem, label, exported by default (the last stage is a boss arena that the placement tables do not cover)
STAGES = [("1", "Stage 1", True), ("2", "Stage 2", True), ("3", "Stage 3", True), ("5", "Stage 5", True),
          ("6", "Stage 6", True), ("last", "Last stage", False)]
STAGE_BASE = 0x8CB00000
BACKDROP_EXTENT = 3000.0   # trees larger than this are exported as a separate node

# Texture lists of the sky trees. Each stage's set-up routine calls one function (FUN_82403DD8 of the retail image)
# with up to three sky objects and, for each, the list that textures it; the tables the lists of other objects
# come from do not cover them (the guess for the dome of stage 1 was a car). Stage 5 and the shell of stage 1 are
# filled in at run time or untextured, and keep what the tables give.
SKY_LISTS = {
    "1": {0x8CCE2EBC: 0x82A498},
    "2": {0x8CC93634: 0x83ACB8, 0x8CC93454: 0x83ACB0},
    "3": {0x8CCC5AF4: 0x84C470, 0x8CCC7B98: 0x84C470},
    "6": {0x8CC3D9B8: 0x80FC98},
}


class Pictures:
    """Decoded texture images of the packs, as PNG bytes, loaded as they are asked for."""

    def __init__(self, root):
        self.root = root
        self._members = {}
        self._pictures = {}
        self._sheer = {}

    def settled(self, bound, prim):
        """The key of the picture of a strip, laid out for what the strip shows past the edge."""
        return bound[:3] + (edges.settle(prim, *edges.size(self.get(*bound[:3])[0])),) if bound else None

    def get(self, pack, member, index, sheet=0):
        if sheet & (edges.ACROSS | edges.DOWN):
            key = (pack, member, index, sheet)
            if key not in self._pictures:
                png, alpha = self.get(pack, member, index)
                self._pictures[key] = (pvr.png_bytes(*edges.mirrored(*edges.pixels(png), sheet)), alpha)
            return self._pictures[key]
        key = (pack, member, index)
        if key not in self._pictures:
            if (pack, member) not in self._members:
                data = afs.Archive(os.path.join(self.root, pack)).read(member)
                self._members[(pack, member)] = (data, list(pvr.locate(data)))
            data, found = self._members[(pack, member)]
            _, gbix, pvrt, end = found[index]
            pixel, fmt = data[pvrt + 8], data[pvrt + 9]
            w = int.from_bytes(data[pvrt + 12:pvrt + 14], "little")
            h = int.from_bytes(data[pvrt + 14:pvrt + 16], "little")
            rgba = pvr.decode(pixel, fmt, w, h, pvr.known(data[pvrt + 16:end], (pack, member, index)))
            alpha = any(rgba[i] != 255 for i in range(3, len(rgba), 4))
            self._pictures[key] = (pvr.png_bytes(w, h, rgba), alpha)
            self._sheer[key] = sum(CLEAR < rgba[i] < 255 - CLEAR for i in range(3, len(rgba), 4)) > w * h * SHEER
        return self._pictures[key]

    def sheer(self, pack, member, index, _sheet=0):
        """Whether much of a picture is neither solid nor empty, as water and shadows are."""
        self.get(pack, member, index)
        return self._sheer[(pack, member, index)]


CLEAR, SHEER = 20, 0.1


def _fades(g):
    """Whether corners of a group are clear by their colour."""
    return any(c[3] < 255 for c in g["colors"])


def _clear(p):
    """0 for a strip that hides what is behind it, 1 for one its picture makes clear, 2 for one that is clear all over."""
    return 0 if not p.alpha else 1 if (p.diffuse >> 24) == 255 else 2


# flat facade cards of the far skyline that float in the air (every corner above 20 units): the PC release has none of them.
# stage -> {(pack, member, picture index)}
FLOATING_CARDS = {
    "1": {("STAGE1TXP_ALL.AFS", 0, 74), ("STAGE1TXP_ALL.AFS", 0, 77), ("STAGE1TXP_ALL.AFS", 0, 126)},
}


# families that are not always drawn (FUN_0043F890): scenery for one district only, and a hall that shows while the skater is in a box
# stage -> {family: name of the node}
AT_TIMES = {"1": {4: "far_3", 5: "inside"}}
INSIDE = {"1": 0x828964}                 # six points and six normals inwards


def _quat(m):
    # rotation part of a row-major 4x4 matrix as a quaternion (x, y, z, w)
    r = [row[:3] for row in m[:3]]
    t = r[0][0] + r[1][1] + r[2][2]
    if t > 0:
        k = math.sqrt(t + 1.0) * 2.0
        return ((r[2][1] - r[1][2]) / k, (r[0][2] - r[2][0]) / k, (r[1][0] - r[0][1]) / k, 0.25 * k)
    if r[0][0] > r[1][1] and r[0][0] > r[2][2]:
        k = math.sqrt(1.0 + r[0][0] - r[1][1] - r[2][2]) * 2.0
        return (0.25 * k, (r[0][1] + r[1][0]) / k, (r[0][2] + r[2][0]) / k, (r[2][1] - r[1][2]) / k)
    if r[1][1] > r[2][2]:
        k = math.sqrt(1.0 + r[1][1] - r[0][0] - r[2][2]) * 2.0
        return ((r[0][1] + r[1][0]) / k, 0.25 * k, (r[1][2] + r[2][1]) / k, (r[0][2] - r[2][0]) / k)
    k = math.sqrt(1.0 + r[2][2] - r[0][0] - r[1][1]) * 2.0
    return ((r[0][2] + r[2][0]) / k, (r[1][2] + r[2][1]) / k, 0.25 * k, (r[1][0] - r[0][1]) / k)


def _inverse(m):
    """Inverse of a 4x4 matrix whose bottom row is (0, 0, 0, 1)."""
    a, b, c = m[0][:3], m[1][:3], m[2][:3]
    d = (a[0] * (b[1] * c[2] - b[2] * c[1]) - a[1] * (b[0] * c[2] - b[2] * c[0])
         + a[2] * (b[0] * c[1] - b[1] * c[0]))
    inv = [[0.0] * 4 for _ in range(4)]
    inv[0][:3] = [(b[1] * c[2] - b[2] * c[1]) / d, (a[2] * c[1] - a[1] * c[2]) / d, (a[1] * b[2] - a[2] * b[1]) / d]
    inv[1][:3] = [(b[2] * c[0] - b[0] * c[2]) / d, (a[0] * c[2] - a[2] * c[0]) / d, (a[2] * b[0] - a[0] * b[2]) / d]
    inv[2][:3] = [(b[0] * c[1] - b[1] * c[0]) / d, (a[1] * c[0] - a[0] * c[1]) / d, (a[0] * b[1] - a[1] * b[0]) / d]
    inv[3][3] = 1.0
    for i in range(3):
        inv[i][3] = -(inv[i][0] * m[0][3] + inv[i][1] * m[1][3] + inv[i][2] * m[2][3])
    return inv


def _node_transform(o):
    """(translation, rotation quaternion, scale) of an object, as the game's flag bits rule it."""
    at = None if o.flags & 0x01 else tuple(o.pos)
    ang = [0.0, 0.0, 0.0] if o.flags & 0x02 else [v * 2.0 * math.pi / 65536.0 for v in o.rot]
    return at, ninja.quaternion(ninja.rotation_matrix(ang, o.flags)), None if o.flags & 0x04 else tuple(o.scale)


def _prims(builder, pictures, used, groups):
    """Material-bound primitives of the vertex groups of a mesh."""
    out = []
    for (bound, double, blend, *lit), g in sorted(groups.items(), key=lambda kv: (kv[0][0] or ("", 0, 0), kv[0][1:])):
        image = None
        mask = False
        if bound:
            png, has_alpha = pictures.get(*bound)
            image = builder.image(bound, png, bound[3] == edges.HELD)
            mask = has_alpha
            used.add(bound[:3])
        # cut-out cards (bicycles, leaves, grilles) are seen from both sides; the game does not cull them
        sheer = blend == 1 and (_fades(g) or bound is not None and pictures.sheer(*bound))
        mat = builder.material(image, (1.0, 1.0, 1.0, 1.0), double or mask, mask, blend == 2, unlit=not any(lit), name="sheer" if sheer else None)
        out.append({"positions": g["positions"], "uvs": g["uvs"], "colors": g["colors"], "normals": g["normals"] if any(lit) else None,
                    "indices": g["indices"], "joints": g.get("joints"), "material": mat})
    return out


def _s16(word):
    """The low half of a 32-bit word as the signed value the angle code of the game reads."""
    return (word & 0xFFFF) - 0x10000 if word & 0x8000 else word & 0xFFFF


def _add_people(builder, bindings, pictures, used, prims_for, blob, objs, cast, told):
    """One figure per people type, its bones named `people_<type>_<n>`. The game copies a figure per person of a crowd and
    moves its bones with the walk motion of the variant."""
    for type, model, list_at in cast:
        p = 0x8C000000 | (model & 0x01FFFFFF) if 0x20000000 <= model < 0x22000000 else model
        if p in objs:
            slots = bindings.choose(bindings.header(list_at), "ENEMY") if list_at else {}
            _add_figure(builder, pictures, prims_for, blob, objs, p, slots, "people_%d" % type)
            told.steps.append(["figure", told.source(blob), p, "people_%d" % type, told.binding(slots)])


def _add_figure(builder, pictures, prims_for, blob, objs, root, slots, name):
    """A tree with one skin over its objects: the triangles that join the limbs to the body have corners that follow
    different objects."""
    nodes, prims = ninja.read_tree(blob, objs, root)
    worlds = ninja.world_matrices(nodes)
    groups = {}
    for pr in prims:
        if pr.volume or not pr.indices:
            continue
        bound = slots.get(pr.texture) if pr.texture >= 0 else None
        lit = not pr.ignore_light and all(n is not None for n in pr.normals)
        g = groups.setdefault((pictures.settled(bound, pr), pr.double_sided, _clear(pr), lit),
                              {"positions": [], "uvs": [], "colors": [], "normals": [], "indices": [], "joints": []})
        base = len(g["positions"])
        g["positions"] += [ninja.transform_point(worlds[owner], pos) for pos, owner in zip(pr.positions, pr.owners)]
        g["normals"] += [ninja.transform_normal(worlds[owner], n) if lit else None for n, owner in zip(pr.normals, pr.owners)]
        g["uvs"] += pr.uvs
        g["colors"] += [_color(c, pr.diffuse, bound is not None, pr.alpha) for c in pr.colors]
        g["joints"] += pr.owners
        g["indices"] += [base + i for i in pr.indices]
    # a parent of its own, or the engine makes one skeleton of all of them
    holder = builder.add_node("figure_" + name)
    index, ids = {}, []
    for i, (o, up) in enumerate(nodes):
        at, rot, scale = _node_transform(o)
        ids.append(builder.add_node("%s_%d" % (name, i), parent=index.get(up, holder), translation=at, rotation=rot, scale=scale))
        index[o.addr] = ids[-1]
    if groups:
        skin = builder.skin(ids, [_inverse(w) for w in worlds])
        builder.add_node(name, builder.mesh(name, prims_for(groups)), holder, skin=skin)


def _add_props(builder, images, bindings, prims_for, blob, objs, stem, slots_for, fallback, game, exe, told):
    """One node tree per prop type of the stage, `prop_<type>` with the objects `prop_<type>_<n>` below it (tools/props.py has
    where they stand and what they do). A prop that shows pictures in turn has a tree per picture."""
    done = set()
    for pl in props.Stage(stem.upper(), game, exe).places:
        if pl.id in done or pl.root not in objs:
            continue
        done.add(pl.id)
        slots = slots_for(bindings.header(pl.list) if pl.list else fallback)
        name = "prop_%d" % pl.id
        top = builder.add_node(name)
        told.steps.append(["node", name])
        pictures = props.TYPES[stem.upper()][pl.id].get("pictures", 0)
        if not pictures:
            _add_tree(builder, images, prims_for, blob, objs, pl.root, slots, name, top, told)
        for k in range(pictures):
            same = {number: slots.get(k) for number in range(64)}
            _add_tree(builder, images, prims_for, blob, objs, pl.root, same, "%s_%d" % (name, k), top, told)
    return done


def _add_tree(builder, pictures, prims_for, blob, objs, root, slots, name, top, told):
    """The objects of a tree as nodes: `<name>` is the first (below `top`, if there is one, they are all `<name>_<n>`).

    The parts keep the local matrices of the model objects. Every triangle goes to the part that owns its first vertex;
    a strip may take vertices an earlier part wrote (that is how the limbs are joined to the body), which are brought
    into the part's own space here.
    """
    told.steps.append(["tree", told.source(blob), root, name, told.binding(slots)])
    nodes, prims = ninja.read_tree(blob, objs, root)
    worlds = ninja.world_matrices(nodes)
    back = [_inverse(w) for w in worlds]
    groups = {}
    for pr in prims:
        if pr.volume:
            continue
        bound = slots.get(pr.texture) if pr.texture >= 0 else None
        key = (pictures.settled(bound, pr), pr.double_sided, _clear(pr))
        for k in range(0, len(pr.indices), 3):
            tri = pr.indices[k:k + 3]
            part = pr.owners[tri[0]]
            g = groups.setdefault((part, key), {"positions": [], "uvs": [], "colors": [], "indices": []})
            base = len(g["positions"])
            for i in tri:
                q = ninja.transform_point(back[part], ninja.transform_point(worlds[pr.owners[i]], pr.positions[i]))
                g["positions"].append(q)
                g["uvs"].append(pr.uvs[i])
                g["colors"].append(_color(pr.colors[i], pr.diffuse, bound is not None, pr.alpha))
            g["indices"] += [base, base + 1, base + 2]
    index = {o.addr: i for i, (o, _) in enumerate(nodes)}
    parent = [index.get(up) for _, up in nodes]
    ids = []
    for i, (o, _) in enumerate(nodes):
        parts = {key: g for (part, key), g in groups.items() if part == i}
        mesh = builder.mesh("%s_%d" % (name, i), prims_for(parts)) if parts else None
        at, rot, scale = _node_transform(o)
        ids.append(builder.add_node(name if i == 0 and top is None else "%s_%d" % (name, i), mesh=mesh,
                                    parent=ids[parent[i]] if parent[i] is not None else top,
                                    translation=at, rotation=rot, scale=scale))


def export_stage(bindings, pictures, game, exe, out_dir, stem, label, flip_z):
    archive_name = "STAGE%s.AFS" % stem.upper()
    prefix = "STAGE%s" % stem.upper()
    members = bindings.raw.get(archive_name) or [0]
    root = source.folder(game)
    data = afs.Archive(os.path.join(root, archive_name)).read(members[0])
    blob = ninja.Blob(data, STAGE_BASE)
    objs = ninja.find_objects(blob)
    told, placed, groups_of = recipe.Stage(), [], {}
    told.steps.append(["place", told.source(blob), placed])
    models = {}
    for o in objs.values():
        if o.model and o.model not in models:
            models[o.model] = ninja.read_model(blob, o.model)

    valid = [a for a, o in objs.items() if models.get(o.model)]
    object_list = bindings.object_lists(valid)
    for sky_root, sky_list in SKY_LISTS.get(stem, {}).items():
        if sky_root in objs:
            for o, _ in ninja.tree_nodes(objs, sky_root):
                object_list[o.addr] = bindings.header(sky_list)
    fallback = bindings.main_list(prefix)
    chosen = {}

    def slots_for(header):
        if header not in chosen:
            chosen[header] = bindings.choose(header, prefix) if header else {}
        return chosen[header]

    # what to draw: every placement of the stage, plus unplaced trees of backdrop size; stages without a
    # placement table (and trees nobody places) are drawn where they are modelled
    placements = layout.read(stem.upper(), bindings.image, data) if stem.upper() in layout.FAMILIES else []
    instances = []
    placed_roots = set()
    vehicles = 0
    last = len(layout.FAMILIES.get(stem.upper(), [])) - 1      # the props: node trees of their own, see _add_props
    car_trees = {}
    at_times = {name: {} for name in AT_TIMES.get(stem, {}).values()}
    # the objects some missions put there and take away: a node per bit and way
    swapped = [row for row in layout.swaps(stem.upper(), bindings.image, data)
               if row[0] != last and row[3].root in objs]
    swap_groups = {"%s_%d" % (way, bit): {} for _, bit, way, _ in swapped}
    leaving = {(number, layout.key(p)): swap_groups["%s_%d" % (way, bit)] for number, bit, way, p in swapped if way == "off"}
    for pl in placements:
        if pl.root in objs:
            placed_roots.add(pl.root)
            if pl.family == last:
                continue
            instances.append((pl.root, told.placed(layout.matrix(pl.pos, pl.rot, pl.scl), pl.pos, pl.rot, pl.scl), bindings.header(pl.list) if pl.list else None, False,
                              leaving.get((pl.family, layout.key(pl)), at_times.get(AT_TIMES.get(stem, {}).get(pl.family))), None))
    for _, bit, way, pl in swapped:
        if way == "on":
            placed_roots.add(pl.root)
            instances.append((pl.root, told.placed(layout.matrix(pl.pos, pl.rot, pl.scl), pl.pos, pl.rot, pl.scl), bindings.header(pl.list) if pl.list else None, False,
                              swap_groups["%s_%d" % (way, bit)], None))
    if placements:
        # the parked vehicles the missions of the stage put in the world: one template a kind, placed by the game (tools/missions.py)
        for kind in sorted({sp.kind for sp in mission.stage_spawns(stem.upper(), game)}):
            model = mission.vehicle_model(bindings.image, stem.upper(), kind)
            if not model or not model[0]:
                continue
            p = model[0]
            root = 0x8C000000 | (p & 0x01FFFFFF) if 0x20000000 <= p < 0x22000000 else p
            if root in objs:
                header = bindings.header(model[1]) if model[1] else None
                placed_roots.add(root)
                car_trees["car_%d" % kind] = (root, header)
                vehicles += 1
    # the vehicle types of the moving traffic (tools/traffic.py): one template each, copied by the game per car
    traffic_groups = {}
    lamps = {}
    if stem in traffic.TABLES:
        models_at, lists_at, kinds, _ = traffic.TABLES[stem]
        image = bindings.image
        for kind in range(kinds):
            model = image.u32(models_at + 4 * kind)
            model = 0x8C000000 | (model & 0x01FFFFFF) if 0x20000000 <= model < 0x22000000 else model
            header = image.u32(lists_at + 4 * kind)
            if model in objs:
                traffic_groups[kind] = {}
                parts = ninja.tree_nodes(objs, model)
                sides = [o for o, parent in parts if parent == model]
                # the fifth and the sixth part of a car that has them grow when it sounds its horn (FUN_00429C30)
                flares = sides[4:6] if len(sides) > 5 else []
                instances.append((model, None, bindings.header(header) if header else None, False,
                                  traffic_groups[kind], {o.addr for o, _ in parts} - {o.addr for o in flares}))
                for n, flare in enumerate(flares):
                    lamps[kind, n] = (tuple(flare.pos), {})
                    instances.append((model, None, bindings.header(header) if header else None, False, lamps[kind, n][1], {flare.addr}))
    train_group = {}
    if stem in traffic.TRAINS:
        tree, header, *_ = traffic.TRAINS[stem]
        tree = 0x8C000000 | (tree & 0x01FFFFFF)
        line = traffic.read(bindings.image, game, stem)["paths"]["train_0"]["line"]
        for (o, _), at in zip(ninja.tree_nodes(objs, tree), line):
            instances.append((tree, told.placed(_shift(at - o.pos[2]), (0.0, 0.0, at - o.pos[2])), header, False, train_group, {o.addr}))
    for r in ninja.find_roots(objs):
        if r not in placed_roots:
            instances.append((r, None, None, bool(placements), None, None))

    builder = glb.Builder()
    stage_groups = {}
    backdrop_groups = {}
    zones_geometry = {"positions": [], "indices": []}
    triangles = 0
    unbound = 0
    for r, place, header, only_far, target, node_filter in instances:
        tree = ninja.walk_tree(blob, objs, r, place)
        placed.append([r, told.made_of(place), None, None])
        meshes = [(o.addr, world, [p for p in models.get(o.model) if not p.volume] if models.get(o.model) else None)
                  for o, world in tree if models.get(o.model)]
        # volume chunks (types 56 to 58) of placed objects: the shadows of the buildings, closed bodies whose inside is dark (tools/shades.py)
        if place is not None:
            for o, world in tree:
                for p in models.get(o.model) or []:
                    if p.volume:
                        base = len(zones_geometry["positions"])
                        zones_geometry["positions"] += [ninja.transform_point(world, v) for v in p.positions]
                        zones_geometry["indices"] += [base + i for i in p.indices]
        meshes = [m for m in meshes if m[2]]
        if node_filter is not None:
            meshes = [m for m in meshes if m[0] in node_filter]
        if not meshes:
            continue
        # the list of the tree is the first one found for any of its objects
        tree_header = header or next((object_list[a] for a, _, _ in meshes if a in object_list), fallback)
        # the largest extent decides whether the tree is stage geometry or the far backdrop
        lo = [1e30] * 3
        hi = [-1e30] * 3
        for _, world, prims in meshes:
            for p in prims:
                for pos in p.positions:
                    q = ninja.transform_point(world, pos)
                    for k in range(3):
                        lo[k] = min(lo[k], q[k])
                        hi[k] = max(hi[k], q[k])
        far = max(hi[k] - lo[k] for k in range(3)) > BACKDROP_EXTENT
        if only_far and not far:
            continue
        groups = target if target is not None else (backdrop_groups if far else stage_groups)
        bound_by = [[addr, told.binding(slots_for(header or object_list.get(addr, tree_header)))] for addr, _, _ in meshes]
        whole = len(bound_by) == len([o for o, _ in tree if [p for p in models.get(o.model) or [] if not p.volume]]) and len({n for _, n in bound_by}) == 1
        placed[-1][2:] = [groups_of.setdefault(id(groups), len(groups_of)), bound_by[0][1] if whole else bound_by]
        for addr, world, prims in meshes:
            slots = slots_for(header or object_list.get(addr, tree_header))
            for p in prims:
                bound = slots.get(p.texture) if p.texture >= 0 else None
                if p.texture >= 0 and bound is None:
                    unbound += len(p.indices) // 3
                translucent = _clear(p)
                key = (pictures.settled(bound, p), p.double_sided, translucent)
                g = groups.setdefault(key, {"positions": [], "uvs": [], "colors": [], "indices": []})
                base = len(g["positions"])
                for pos, uv, col in zip(p.positions, p.uvs, p.colors):
                    x, y, z = ninja.transform_point(world, pos)
                    if flip_z:
                        z = -z
                    g["positions"].append((x, y, z))
                    g["uvs"].append(uv)
                    g["colors"].append(_color(col, p.diffuse, bound is not None, p.alpha))
                if flip_z:
                    for i in range(0, len(p.indices), 3):
                        a, b, c = p.indices[i:i + 3]
                        g["indices"] += [base + a, base + c, base + b]
                else:
                    g["indices"] += [base + i for i in p.indices]
                triangles += len(p.indices) // 3
    if os.environ.get("JETSET_DEBUG_GROUPS"):
        import collections as _c
        for key, g in stage_groups.items():
            if key[0] is None:
                cc = _c.Counter(tuple(c) for c in g["colors"])
                print("untextured", key, len(g["indices"]) // 3, cc.most_common(6))
            ys = g["positions"]
            floating = sum(1 for k in range(0, len(g["indices"]), 3)
                           if min(ys[g["indices"][k + m]][1] for m in range(3)) > 20.0)
            print("group", key, len(g["indices"]) // 3, "floating", floating,
                  "x", round(min(v[0] for v in ys)), round(max(v[0] for v in ys)),
                  "z", round(min(v[2] for v in ys)), round(max(v[2] for v in ys)))
    used = set()

    def prims_for(groups):
        return _prims(builder, pictures, used, groups)

    cards = FLOATING_CARDS.get(stem, set())
    if cards:
        for key, g in stage_groups.items():
            if key[0] and key[0][:3] in cards:
                pos = g["positions"]
                keep = []
                for k in range(0, len(g["indices"]), 3):
                    tri = g["indices"][k:k + 3]
                    if min(pos[i][1] for i in tri) > 20.0:
                        continue
                    keep += tri
                g["indices"] = keep
        told.steps.append(["cards", groups_of.get(id(stage_groups)), 20.0, sorted(cards)])
        kept = groups_of.get(id(stage_groups))
        stage_groups = {key: g for key, g in stage_groups.items() if g["indices"]}
        groups_of[id(stage_groups)] = kept

    def tell(groups, name, at=None, split=False):
        told.steps.append(["group", groups_of.get(id(groups)), name, at, split])

    builder.add_mesh("stage", prims_for(stage_groups))
    tell(stage_groups, "stage", split=True)
    for name, groups in swap_groups.items():
        builder.add_node(name, mesh=builder.mesh(name, prims_for(groups)))
        tell(groups, name)
    # the people of the stage: one node tree per type its crowd spawns (tools/mission.py), for the game to copy per
    # person, and the walk cycles of the variants for assets/people.json
    motions = []
    people = sorted({person.type for person in mission.stage_people(bindings.image, stem.upper(), game)})
    if people:
        cast = [c for c in mission.people(bindings.image, stem.upper()) if c[0] in people]
        archive = afs.Archive(os.path.join(source.folder(game), "ENEMY.AFS"))
        wanted = {0x8C000000 | (o & 0x01FFFFFF) for _, o, _ in cast}
        for member in range(1, len(archive.members), 2):
            data = archive.read(member)
            enemy = ninja.Blob(data, 0x8CAD0000)
            eobjs = ninja.find_objects(enemy)
            if wanted <= set(eobjs):
                _add_people(builder, bindings, pictures, used, prims_for, enemy, eobjs, cast, told)
                motions = mission.walk_motions(bindings.image, stem.upper(), enemy)
                break
    for name, groups in at_times.items():
        builder.add_node(name, mesh=builder.mesh(name, prims_for(groups)))
        tell(groups, name)
    for kind, groups in traffic_groups.items():
        builder.add_node("traffic_%d" % kind, mesh=builder.mesh("traffic_%d" % kind, prims_for(groups)))
        tell(groups, "traffic_%d" % kind)
    for (kind, n), (at, groups) in lamps.items():
        for g in groups.values():
            g["positions"] = [tuple(p[k] - at[k] for k in range(3)) for p in g["positions"]]
        builder.add_node("lamp_%d_%d" % (kind, n), mesh=builder.mesh("lamp_%d_%d" % (kind, n), prims_for(groups)), translation=at)
        tell(groups, "lamp_%d_%d" % (kind, n), list(at))
    if train_group:
        builder.add_node("train", mesh=builder.mesh("train", prims_for(train_group)))
        tell(train_group, "train")
    if placements:
        # the parked cars and what can be left of them, each a tree of its own as the props are: they jump (tools/cars.py)
        left = {name: what for name, what in cars.remains(bindings.image, stem.upper(), props.Stage(stem.upper(), game, exe)).items()
                if "car_" + name.split("_")[1] in car_trees}
        for name, (root, header) in {**car_trees, **left}.items():
            slots = slots_for(bindings.header(header) if header else object_list.get(root, fallback))
            top = builder.add_node(name)
            told.steps.append(["node", name])
            _add_tree(builder, pictures, prims_for, blob, objs, root, slots, name, top, told)
        _add_props(builder, pictures, bindings, prims_for, blob, objs, stem, slots_for, fallback, game, exe, told)
        props.export(game, exe, out_dir, stem.upper())
    os.makedirs(os.path.join(out_dir, "models"), exist_ok=True)
    path = os.path.join(out_dir, "models", "stage%s.glb" % stem)
    builder.save(path)
    if not flip_z:
        told.save(out_dir, "stage%s" % stem)
    zones_path = os.path.join(out_dir, "models", "stage%s_zones.glb" % stem)
    if zones_geometry["indices"]:
        zones = glb.Builder()
        material = zones.material(None, (1.0, 1.0, 1.0, 1.0), True, False, False)
        zones.add_mesh("zones", [{"positions": zones_geometry["positions"], "uvs": [(0.0, 0.0)] * len(zones_geometry["positions"]),
                                  "colors": None, "indices": zones_geometry["indices"], "material": material}])
        zones.save(zones_path)
        shades.write(os.path.join(out_dir, "shades", "stage%s.bin" % stem), shades.faces(zones_path))
    elif os.path.exists(zones_path):
        os.remove(zones_path)
    return path, triangles, len(used), unbound, vehicles, motions


def export_gallery(bindings, pictures, out_dir, file_name, blob, models_of, items, prefix):
    """Lay objects out in a grid, each with its own texture list, and write them as a glTF file.

    blob is a ninja.Blob, items a list of (object address in the host form, list header or None).
    """
    objs = ninja.find_objects(blob)
    rows = []
    widest = 1.0
    trees = {}
    for root, header in items:
        p = 0x8C000000 | (root & 0x01FFFFFF) if 0x20000000 <= root < 0x22000000 else root
        if p not in objs:
            continue
        nodes, prims = ninja.read_tree(blob, objs, p)
        if not prims:
            continue
        worlds = ninja.world_matrices(nodes)
        pts = [ninja.transform_point(worlds[o], v) for pr in prims if not pr.volume
               for v, o in zip(pr.positions, pr.owners)]
        if not pts:
            continue
        xs = [q[0] for q in pts]
        zs = [q[2] for q in pts]
        widest = max(widest, max(xs) - min(xs), max(zs) - min(zs))
        trees[p] = (nodes, prims)
        rows.append((p, header))
    spacing = widest * 1.4
    columns = max(1, int(round(len(rows) ** 0.5 * 1.3)))
    builder = glb.Builder()
    groups = {}
    for n, (p, header) in enumerate(rows):
        place = [[1.0, 0.0, 0.0, (n % columns) * spacing], [0.0, 1.0, 0.0, 0.0],
                 [0.0, 0.0, 1.0, (n // columns) * spacing], [0.0, 0.0, 0.0, 1.0]]
        slots = bindings.choose(bindings.header(header), prefix) if header else {}
        nodes, prims = trees[p]
        worlds = ninja.world_matrices(nodes, place)
        for pr in prims:
            if not pr.indices or pr.volume:
                continue
            bound = slots.get(pr.texture) if pr.texture >= 0 else None
            key = (pictures.settled(bound, pr), pr.double_sided, min(_clear(pr), 1))
            g = groups.setdefault(key, {"positions": [], "uvs": [], "colors": [], "indices": []})
            base = len(g["positions"])
            for pos, uv, col, owner in zip(pr.positions, pr.uvs, pr.colors, pr.owners):
                g["positions"].append(ninja.transform_point(worlds[owner], pos))
                g["uvs"].append(uv)
                g["colors"].append(_color(col, pr.diffuse, bound is not None, pr.alpha))
            g["indices"] += [base + i for i in pr.indices]
    out = []
    for (bound, double, blend), g in sorted(groups.items(), key=lambda kv: (kv[0][0] or ("", 0, 0))):
        image, mask = None, False
        if bound:
            png, has_alpha = pictures.get(*bound)
            image = builder.image(bound, png, bound[3] == edges.HELD)
            mask = has_alpha
        out.append({"positions": g["positions"], "uvs": g["uvs"], "colors": g["colors"], "indices": g["indices"],
                    "material": builder.material(image, (1.0, 1.0, 1.0, 1.0), double, mask, name="sheer" if blend and (_fades(g) or bound and pictures.sheer(*bound)) else None)})
    builder.add_mesh("stage", out)
    os.makedirs(os.path.join(out_dir, "models"), exist_ok=True)
    path = os.path.join(out_dir, "models", file_name)
    builder.save(path)
    return path, sum(len(g["indices"]) // 3 for g in groups.values()), len(rows)


def export_cast(bindings, pictures, game, out_dir, stem):
    """Vehicles and people of a stage as two lineups. Returns [(label suffix, file, triangles, count)]."""
    out = []
    stage = stem.upper()
    root = source.folder(game)
    if stage in mission.VEHICLE_TABLES or stage in mission.SINGLE_VEHICLE:
        data = afs.Archive(os.path.join(root, "STAGE%s.AFS" % stage)).read(
            (bindings.raw.get("STAGE%s.AFS" % stage) or [0])[0])
        blob = ninja.Blob(data, STAGE_BASE)
        kinds = [0] if stage in mission.SINGLE_VEHICLE else range(mission.VEHICLE_TABLES[stage][2])
        items, seen = [], set()
        for k in kinds:
            model = mission.vehicle_model(bindings.image, stage, k)
            if model and model[0] and model[0] not in seen:
                seen.add(model[0])
                items.append((model[0], model[1]))
        path, tris, n = export_gallery(bindings, pictures, out_dir, "stage%s_vehicles.glb" % stem, blob, None, items,
                                       "STAGE%s" % stage)
        if n and tris >= 20:     # stage 2 has one flat decal only
            out.append(("vehicles", "models/stage%s_vehicles.glb" % stem, tris, n))
        elif os.path.exists(path):
            os.remove(path)
    cast = mission.people(bindings.image, stage)
    if cast:
        arc = afs.Archive(os.path.join(root, "ENEMY.AFS"))
        wanted = {0x8C000000 | (o & 0x01FFFFFF) for _, o, _ in cast}
        for member in range(1, len(arc.members), 2):
            data = arc.read(member)
            blob = ninja.Blob(data, 0x8CAD0000)
            if wanted <= set(ninja.find_objects(blob)):
                items = [(o, l) for _, o, l in cast]
                path, tris, n = export_gallery(bindings, pictures, out_dir, "stage%s_people.glb" % stem, blob, None,
                                               items, "ENEMY")
                if n:
                    out.append(("people", "models/stage%s_people.glb" % stem, tris, n))
                break
    return out


def _shift(z):
    """The matrix that moves along z."""
    return [[1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0], [0.0, 0.0, 1.0, z], [0.0, 0.0, 0.0, 1.0]]


def _color(word, diffuse, textured, use_alpha):
    """Vertex colour as RGBA bytes from the 0xAARRGGBB words of the model.

    A vertex colour is used when the model has one. Otherwise a textured polygon is left white (its
    diffuse is a lighting term that is not applied here) and an untextured one takes the diffuse.
    Alpha only counts when the polygon asks for it.
    """
    if word is not None:
        c = word
    elif textured:
        c = 0xFFFFFFFF if not use_alpha else 0x00FFFFFF | (diffuse & 0xFF000000)
    else:
        c = diffuse
    alpha = (c >> 24) & 0xFF if use_alpha else 255
    return ((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF, alpha)


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    exe = argv[argv.index("--exe") + 1] if "--exe" in argv else "build/exe"
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    flip_z = "--flip-z" in argv
    wanted = []
    i = 0
    while i < len(argv):
        if argv[i] == "--stage":
            wanted.append(argv[i + 1].lower())
            i += 1
        i += 1
    chosen = [s for s in STAGES if (s[0] in wanted if wanted else s[2])]
    os.makedirs(out_dir, exist_ok=True)
    open(os.path.join(out_dir, ".gdignore"), "a").close()
    bindings = texbind.Bindings(exe, game)
    pictures = Pictures(source.folder(game))
    index_path = os.path.join(out_dir, "index.json")
    index = []
    if os.path.exists(index_path) and wanted:
        with open(index_path) as f:
            index = [m for m in json.load(f).get("models", [])
                     if m["name"].split(" vehicles")[0].split(" people")[0] not in {s[1] for s in chosen}]
    people_motions = []
    for stem, label, _ in chosen:
        path, tris, images, unbound, listed, motions = export_stage(bindings, pictures, game, exe, out_dir, stem, label, flip_z)
        print("%s: %d triangles, %d textures, %d vehicles, %d triangles without a texture -> %s" %
              (label, tris, images, listed, unbound, path))
        if motions and not people_motions:
            people_motions = motions
        index.append({"name": label, "file": "models/stage%s.glb" % stem, "triangles": tris})
        for kind, file_name, tris2, n in export_cast(bindings, pictures, game, out_dir, stem):
            print("   %s %s: %d models, %d triangles" % (label, kind, n, tris2))
            index.append({"name": "%s %s" % (label, kind), "file": file_name, "triangles": tris2})
    begin = mission.start_candidates(game)
    if people_motions:
        # the walk cycles the crowds are moved with: the same 25 motions in every stage's people pack
        with open(os.path.join(out_dir, "people.json"), "w") as f:
            json.dump({"speeds": [round(s, 4) for s, _, _ in mission.walk_speeds(bindings.image)],
                       "motions": [motion.as_json(m) for m in people_motions]}, f, indent=1)
    cans = mission.cans(game)
    lanes = mission.lane_points(game)
    items_b = mission.cans(game, 0x3C, 20)
    items_c = mission.cans(game, 0x40, 24)
    info = {}
    for stem, label, _ in STAGES:
        entry = {"label": label}
        if stem.upper() in begin:
            pos, look = begin[stem.upper()][0]
            entry["start"] = [round(v, 2) for v in pos]
            entry["block"] = mission.start_block(game, stem.upper(), pos)
            entry["look"] = [round(v, 2) for v in look]
            # the other places missions begin at, for when the first has no ground under it
            entry["others"] = [[round(v, 2) for v in p] + [round(v, 2) for v in lk] for p, lk in begin[stem.upper()][1:6]]
        if cans.get(stem.upper()):
            entry["cans"] = [[round(c[0], 1), round(c[1], 1), round(c[2], 1), c[3]] for c in cans[stem.upper()]]
        if stem in INSIDE:
            entry["inside"] = [round(v, 4) for v in program.Program(os.path.join(exe, "jetsetradio.exe")).f32(INSIDE[stem], 36)]
        found_spots = spots.find(game, stem.upper()) if stem.upper() in layout.STAGE_ARCHIVES else []
        if found_spots:
            entry["spots"] = found_spots
        driven = traffic.read(bindings.image, game, stem.upper()) if stem.upper() in traffic.TABLES else None
        if driven:
            entry["traffic"] = driven
        crowd = mission.stage_people(bindings.image, stem.upper(), game)
        if crowd:
            entry["people"] = [{"type": p.type, "variant": p.variant, "b2": p.b2, "n": p.b3,
                                "pitch": _s16(p.pitch), "yaw": _s16(p.yaw), "roll": _s16(p.roll),
                                "way": [[round(v, 1) for v in w] for w in p.waypoints]} for p in crowd]
        if lanes.get(stem.upper()):
            entry["points"] = [[[round(v, 1) for v in p] for p in chain] for chain in lanes[stem.upper()]]
        for key, table in (("items_b", items_b), ("items_c", items_c)):
            if table.get(stem.upper()):
                entry[key] = [[round(c[0], 1), round(c[1], 1), round(c[2], 1), c[3]] for c in table[stem.upper()]]
        info[stem] = entry
    with open(os.path.join(out_dir, "stages.json"), "w") as f:
        json.dump(info, f, indent=1)
    order = {label: n for n, (_, label, _) in enumerate(STAGES)}
    index.sort(key=lambda m: (order.get(m["name"].split(" vehicles")[0].split(" people")[0], 99),
                              m["name"].endswith("vehicles") + 2 * m["name"].endswith("people")))
    with open(index_path, "w") as f:
        json.dump({"models": index}, f, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
