"""Reads words of the PC executable (`jetsetradio.exe`) by their address."""
import os
import struct

NAME = "jetsetradio.exe"


def load(folder):
    return Program(os.path.join(folder, NAME))


class Program:
    def __init__(self, path):
        with open(path, "rb") as f:
            self.data = f.read()
        head = struct.unpack_from("<I", self.data, 0x3C)[0]
        count, optional = struct.unpack_from("<H", self.data, head + 6)[0], struct.unpack_from("<H", self.data, head + 20)[0]
        base = struct.unpack_from("<I", self.data, head + 52)[0]
        self.sections, self.rooms = [], []
        for i in range(count):
            room, va, size, start = struct.unpack_from("<4I", self.data, head + 24 + optional + 40 * i + 8)
            self.sections.append((va + base, size, start))
            self.rooms.append((va + base, max(room, size)))

    def place(self, va):
        for at, size, start in self.sections:
            if at <= va < at + size:
                return start + va - at
        raise ValueError("0x%08X is not in the executable" % va)

    def i32(self, va, count=1):
        return struct.unpack_from("<%di" % count, self.data, self.place(va))

    def u32(self, va):
        """One word; what the file leaves out of a section is 0 when the program starts."""
        if any(at <= va < at + size for at, size, _ in self.sections):
            return self.i32(va)[0] & 0xFFFFFFFF
        if any(at <= va < at + room for at, room in self.rooms):
            return 0
        raise ValueError("0x%08X is not in the executable" % va)

    def f32(self, va, count=1):
        return [float("%.7g" % x) for x in struct.unpack_from("<%df" % count, self.data, self.place(va))]

    def data_words(self):
        """Every word of the sections with data, one after the other: [(address, words)]."""
        return [(at, struct.unpack_from("<%dI" % (size // 4), self.data, start)) for at, size, start in self.sections[1:3]]

    def text(self, va):
        at = self.place(va)
        return self.data[at:self.data.index(b"\0", at)].decode("ascii")
