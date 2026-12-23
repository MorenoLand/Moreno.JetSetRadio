"""Reads words of the PC executable (`jetsetradio.exe`) by their address."""
import struct


class Program:
    def __init__(self, path):
        with open(path, "rb") as f:
            self.data = f.read()
        head = struct.unpack_from("<I", self.data, 0x3C)[0]
        count, optional = struct.unpack_from("<H", self.data, head + 6)[0], struct.unpack_from("<H", self.data, head + 20)[0]
        base = struct.unpack_from("<I", self.data, head + 52)[0]
        self.sections = []
        for i in range(count):
            _, va, size, start = struct.unpack_from("<4I", self.data, head + 24 + optional + 40 * i + 8)
            self.sections.append((va + base, size, start))

    def place(self, va):
        for at, size, start in self.sections:
            if at <= va < at + size:
                return start + va - at
        raise ValueError("0x%08X is not in the executable" % va)

    def i32(self, va, count=1):
        return struct.unpack_from("<%di" % count, self.data, self.place(va))

    def f32(self, va, count=1):
        return [float("%.7g" % x) for x in struct.unpack_from("<%df" % count, self.data, self.place(va))]

    def text(self, va):
        at = self.place(va)
        return self.data[at:self.data.index(b"\0", at)].decode("ascii")
