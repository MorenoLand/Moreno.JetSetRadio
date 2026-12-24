"""What a strip shows past the edge of its picture (FUN_0058B540): the last row held, the picture mirrored, or the picture again.

A model file has one rule for both directions of a picture. A mirrored direction gets a picture twice as long, a picture held in
both directions the rule for that, and strips that are held one way only are cut at the edge.
"""
import struct
import zlib

ACROSS, DOWN, HELD = 1, 2, 4            # the picture is doubled, the picture is held
EDGE = 1.0 / 512.0


def size(png):
    return struct.unpack_from(">II", png, 16)


def mirrored(w, h, rgba, sheet):
    """The picture followed by its mirror image. Returns (width, height, RGBA bytes)."""
    rows = [rgba[y * w * 4:(y + 1) * w * 4] for y in range(h)]
    if sheet & ACROSS:
        rows = [row + b"".join(row[x * 4:x * 4 + 4] for x in range(w - 1, -1, -1)) for row in rows]
    if sheet & DOWN:
        rows += rows[::-1]
    return len(rows[0]) // 4, len(rows), b"".join(rows)


def pixels(png):
    """(width, height, RGBA bytes) of a file pvr.png_bytes wrote."""
    w, h = size(png)
    body, at = b"", 8
    while at < len(png):
        n, tag = struct.unpack_from(">I4s", png, at)
        body += png[at + 8:at + 8 + n] if tag == b"IDAT" else b""
        at += 12 + n
    raw = zlib.decompress(body)
    return w, h, b"".join(raw[y * (w * 4 + 1) + 1:(y + 1) * (w * 4 + 1)] for y in range(h))


def settle(prim, w, h):
    """Bring the texture coordinates of a strip to its rule and return the sheet it needs. A strip is only settled once."""
    if prim.sheet is not None:
        return prim.sheet
    prim.sheet = 0
    if not prim.uvs:
        return 0
    rules = []
    for axis, length in enumerate((w, h)):
        low, high = min(uv[axis] for uv in prim.uvs), max(uv[axis] for uv in prim.uvs)
        within = low >= -EDGE and high <= 1.0 + EDGE
        rule = "held" if prim.wrap & (2 >> axis) else "mirrored" if prim.wrap & (8 >> axis) else "again"
        rule = "held" if rule == "mirrored" and within else rule
        rules.append("any" if low >= 0.5 / length and high <= 1.0 - 0.5 / length else rule)
    if "held" in rules and all(rule in ("held", "any") for rule in rules):
        prim.sheet = HELD
        return prim.sheet
    for axis, length in enumerate((w, h)):
        if rules[axis] == "held":
            _hold(prim, axis, 0.5 / length, 1.0 - 0.5 / length)
    prim.sheet = (ACROSS if rules[0] == "mirrored" else 0) | (DOWN if rules[1] == "mirrored" else 0)
    if prim.sheet:
        prim.uvs = [(u * 0.5 if prim.sheet & ACROSS else u, v * 0.5 if prim.sheet & DOWN else v) for u, v in prim.uvs]
    return prim.sheet


def _hold(prim, axis, low, high):
    """Cut the triangles where one coordinate leaves low..high, and hold it there."""
    corners = list(zip(prim.positions, prim.normals, prim.uvs, prim.colors, prim.owners, prim.numbers))
    out = []
    for k in range(0, len(prim.indices), 3):
        parts = [[corners[i] for i in prim.indices[k:k + 3]]]
        leaves = min(c[2][axis] for c in parts[0]) < -EDGE or max(c[2][axis] for c in parts[0]) > 1.0 + EDGE
        # corners that follow different objects have no line between them
        if leaves and len({c[4] for c in parts[0]}) == 1:
            for line in (low, high):
                parts = [side for part in parts for side in _cut(part, axis, line)]
        for part in parts:
            for n in range(1, len(part) - 1):
                out += [part[0], part[n], part[n + 1]]
    hold = lambda uv: tuple(min(max(c, low), high) if a == axis else c for a, c in enumerate(uv))
    prim.positions, prim.normals, prim.uvs, prim.colors, prim.owners, prim.numbers = (list(x) for x in zip(*((c[0], c[1], hold(c[2]), c[3], c[4], c[5]) for c in out)))
    prim.indices = list(range(len(out)))


def _cut(part, axis, line):
    """The two sides of a flat part, each with its corners in the same order."""
    below, above = [], []
    for n, a in enumerate(part):
        b = part[(n + 1) % len(part)]
        da, db = a[2][axis] - line, b[2][axis] - line
        if da <= 0.0:
            below.append(a)
        if da >= 0.0:
            above.append(a)
        if da * db < 0.0:
            t = da / (da - db)
            mix = lambda x, y: None if x is None or y is None else tuple(p + (q - p) * t for p, q in zip(x, y))
            color = a[3] if a[3] is None or b[3] is None else sum(round((a[3] >> s & 255) + ((b[3] >> s & 255) - (a[3] >> s & 255)) * t) << s for s in (0, 8, 16, 24))
            middle = (mix(a[0], b[0]), mix(a[1], b[1]), mix(a[2], b[2]), color, a[4], None)
            below.append(middle)
            above.append(middle)
    return [side for side in (below, above) if len(side) > 2]
