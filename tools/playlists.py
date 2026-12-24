"""Export the playlists of the game's music from the PC executable.

    python tools/playlists.py --exe "path/to/PC release" [--out DIR]

The music is started by numbers. A number selects a record of 12 bytes at 0x820D78, {first entry, mode, flag}; an entry is
{track, next entry}, and the last one leads back to a place in the list (what comes before it is an introduction) or to
nothing. A track is an index into the names at 0x804000 (24 bytes: two words, then the name). Mode 0 plays a list, 2 and 4 a
single stream.

Writes <out>/playlists.json: for each number {"tracks": [files], "again": index the list goes back to or -1}.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import program

LISTS, COUNT, NAMES = 0x820D78, 200, 0x804000


def read(exe):
    out = []
    for number in range(COUNT):
        entry, mode, _ = exe.i32(LISTS + 12 * number, 3)
        entries, tracks = [], []
        while entry and entry not in entries:
            entries.append(entry)
            track, entry = exe.i32(entry, 2)
            tracks.append(exe.text(NAMES + 24 * track + 8).lower().replace(".adx", ".ogg"))
        out.append({"tracks": tracks, "again": entries.index(entry) if entry else 0 if mode else -1})
    return out


def main(argv):
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default
    out = option("--out", "assets")
    lists = read(program.Program(os.path.join(option("--exe", "build/exe"), "jetsetradio.exe")))
    with open(os.path.join(out, "playlists.json"), "w") as f:
        json.dump(lists, f, separators=(",", ":"))
    music = os.path.join(out, "audio", "music")
    missing = sorted({t for l in lists for t in l["tracks"] if not os.path.exists(os.path.join(music, t))})
    print("%d playlists; not among the streams of this release: %s" % (len(lists), " ".join(missing) or "none"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
