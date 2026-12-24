"""Read the game's object motions.

A motion is a header of

    u16 flags        0x0011 (position and angle keys), 0x0015 adds scale keys
    u16 frames       number of frames
    u32 table        pointer to the key table

and a key table of one 16-byte entry per object of the tree the motion is meant for, in tree order:

    u32 mask         0x01 position keys, 0x10 angle keys, 0x04 scale keys
    u32 position     frames * 3 floats
    u32 angles       frames * 3 s16, 65536 per turn
    u32 scale        frames * 3 floats

A channel that is missing keeps the value of the object. The key data of a motion sits before its table and
the table sits right before the header. Pointers are whatever the blob holds: offsets for the character
containers, absolute addresses for the scene blobs.

The props of the first stages have some of their motions as keys on single frames (`read_keyed`):

    u32 table        per object the pointers of its channels, then their key counts
    u32 frames
    u16 kind         3 position and angle, 7 with scale
    u16 channels     2 or 3

with 16-byte keys {frame, three values}; the angles are s32. The frames between two keys are filled in here.

Camera motions of the scenes are a different, plainer layout (`read_camera`):

    u32 data         pointer to four channel pointers, then four key counts
    u32 frames
    u16 type         0x01C1: position, target, roll, field of view
    u16 interpolation

with 16-byte keys {frame, x, y, z} for position and target and 8-byte keys {frame, angle} for roll and view.
"""
import bisect
import source
import math
import struct


class Motion:
    """Frames, and per object a dict with optional "pos", "ang" and "scl" lists of one tuple per frame."""

    def __init__(self, frames, flags, entries):
        self.frames = frames
        self.flags = flags
        self.entries = entries
        self.place = None         # (blob, address, whether it has keys on single frames)


def read(blob, ptr, objects):
    """The object motion at ptr for a tree of `objects` objects, or None if it does not look like one."""
    if not blob.has(ptr, 4) or ptr - blob.base + 8 > blob.size:
        return None
    flags, frames, table = source.unpack_from("HHI", blob.data, ptr - blob.base)
    if flags not in (0x11, 0x15) or frames == 0 or not blob.has(table, 4):
        return None
    if table - blob.base + objects * 16 > blob.size:
        return None
    entries = []
    for i in range(objects):
        mask, pos, ang, scl = source.unpack_from("4I", blob.data, table - blob.base + i * 16)
        entry = {}
        if mask & 0x01 and blob.has(pos, 4) and pos - blob.base + frames * 12 <= blob.size:
            entry["pos"] = [blob.f32s(pos + f * 12, 3) for f in range(frames)]
        if mask & 0x10 and blob.has(ang, 2) and ang - blob.base + frames * 6 <= blob.size:
            entry["ang"] = [source.unpack_from("3h", blob.data, ang - blob.base + f * 6) for f in range(frames)]
        if mask & 0x04 and blob.has(scl, 4) and scl - blob.base + frames * 12 <= blob.size:
            entry["scl"] = [blob.f32s(scl + f * 12, 3) for f in range(frames)]
        entries.append(entry)
    return _placed(Motion(frames, flags, entries), blob, ptr, False)


def read_keyed(blob, ptr, objects):
    """The motion with keys on single frames at ptr, one key per frame filled in, or None."""
    if not blob.has(ptr, 4) or ptr - blob.base + 12 > blob.size:
        return None
    table, frames, kind, channels = source.unpack_from("IIHH", blob.data, ptr - blob.base)
    if kind not in (3, 7) or channels not in (2, 3) or not 0 < frames < 4000 or not blob.has(table, 4):
        return None
    entries = []
    for i in range(objects):
        at = table + i * 8 * channels
        entry = {}
        # the table ends where the header begins: objects after the last entry are not moved
        if at + 8 * channels <= ptr:
            words = source.unpack_from("%dI" % (2 * channels), blob.data, at - blob.base)
            for channel, address, count in zip(("pos", "ang", "scl"), words, words[channels:]):
                if address and count:
                    form = "I3i" if channel == "ang" else "I3f"
                    keys = [source.unpack_from(form, blob.data, address - blob.base + 16 * k) for k in range(count)]
                    entry[channel] = [_between(keys, f, channel == "ang") for f in range(frames)]
        entries.append(entry)
    return _placed(Motion(frames, kind, entries), blob, ptr, True)


def _placed(found, *place):
    found.place = place
    return found


def _between(keys, frame, whole):
    after = bisect.bisect_right(keys, frame, key=lambda key: key[0])
    a, b = keys[max(after - 1, 0)], keys[min(after, len(keys) - 1)]
    part = (frame - a[0]) / float(b[0] - a[0]) if b[0] > a[0] and frame > a[0] else 0.0
    values = [a[k] + (b[k] - a[k]) * part for k in (1, 2, 3)]
    return tuple(int(v) for v in values) if whole else tuple(values)


def as_json(m):
    """One entry per object of the tree with its channels, one key per frame."""
    nodes = [{channel: [[int(v) if channel == "ang" else round(float(v), 4) for v in key] for key in keys]
              for channel, keys in sorted(entry.items())} for entry in m.entries]
    return {"frames": m.frames, "nodes": nodes}


class Camera:
    """A camera path: per frame position and target, with roll and field of view keys (BAMS, 65536 per turn)."""

    def __init__(self, frames, position, target, roll, fov):
        self.frames = frames
        self.position = position      # [(frame, (x, y, z))]
        self.target = target
        self.roll = roll              # [(frame, angle)]
        self.fov = fov


def camera_keys(c):
    """A camera motion as it is exported: the keys of each channel by frame, counted from the first, the angles in radians."""
    turn = 2.0 * math.pi / 65536.0
    flat = lambda keys: [[f - keys[0][0]] + [round(x, 4) for x in v] for f, v in keys]
    angles = lambda keys: [[f - keys[0][0], round(a * turn, 6)] for f, a in keys]
    return {"frames": c.frames, "position": flat(c.position), "target": flat(c.target), "roll": angles(c.roll), "fov": angles(c.fov)}


def read_camera(blob, ptr):
    """The camera motion record at ptr, or None."""
    if not blob.has(ptr, 4) or ptr - blob.base + 12 > blob.size:
        return None
    data, frames, kind, interp = source.unpack_from("IIHH", blob.data, ptr - blob.base)
    if kind != 0x01C1 or not blob.has(data, 4) or data - blob.base + 32 > blob.size:
        return None
    pointers = source.unpack_from("4I", blob.data, data - blob.base)
    counts = source.unpack_from("4I", blob.data, data - blob.base + 16)
    if frames > 4000:
        return None

    def vec(p, n):
        if n > 4000 or not blob.has(p, 4) or p - blob.base + 16 * n > blob.size:
            return None
        return [(source.unpack_from("I", blob.data, p - blob.base + 16 * i)[0], blob.f32s(p + 16 * i + 4, 3))
                for i in range(n)]

    def ang(p):
        # the count word of these two channels is not reliable; the keys run to the last frame
        out = []
        while blob.has(p, 4) and p - blob.base + 8 * (len(out) + 1) <= blob.size and len(out) < 4000:
            key = source.unpack_from("Ii", blob.data, p - blob.base + 8 * len(out))
            if out and key[0] <= out[-1][0]:
                break
            out.append(key)
            if key[0] >= frames - 1:
                break
        return out

    position, target = vec(pointers[0], counts[0]), vec(pointers[1], counts[1])
    if position is None or target is None:
        return None
    return Camera(frames, position, target, ang(pointers[2]), ang(pointers[3]))
