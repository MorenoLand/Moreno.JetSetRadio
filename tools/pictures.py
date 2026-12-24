"""Find where the pictures of assets/images and the sheets of assets/ui come from and write assets/pictures.json.

    python tools/pictures.py [--game DIR] [--out DIR]

The game reads these pictures from its archives itself; the listing gives for each file the archive, the member and the number of
the texture in the member; what several languages have is taken from the English one. Run it after the tools that write pictures, with the release they were written from.
"""
import glob
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import afs
import edges
import pvr
import source


def find(game, out_dir):
    wanted = {}
    for path in sorted(sum((glob.glob(os.path.join(out_dir, *where)) for where in (("images", "*", "*.png"), ("ui", "*.png"), ("ui", "patterns", "*.png"))), [])):
        with open(path, "rb") as f:
            w, h, rgba = edges.pixels(f.read())
        wanted.setdefault((w, h), {}).setdefault(bytes(rgba), []).append(os.path.relpath(path, out_dir).replace("\\", "/"))
    listing = {}
    archives = glob.glob(os.path.join(source.folder(game), "*.AFS"))
    for path in sorted(archives, key=lambda path: (not os.path.basename(path).startswith("E_"), path)):
        archive = afs.Archive(path)
        for member in range(len(archive)):
            data = archive.read(member)
            for n, (_, _, at, end) in enumerate(pvr.locate(data)):
                size = struct.unpack_from("<HH", data, at + 12)
                if size not in wanted:
                    continue
                try:
                    rgba = pvr.decode(data[at + 8], data[at + 9], *size, data[at + 16:end])
                except (pvr.PvrError, struct.error):
                    continue
                for file in wanted[size].get(rgba, ()):
                    listing.setdefault(file, [os.path.basename(path), member, n])
    missing = [file for same in wanted.values() for files in same.values() for file in files if file not in listing]
    with open(os.path.join(out_dir, "pictures.json"), "w") as f:
        json.dump(dict(sorted(listing.items())), f, indent=0)
    return listing, missing


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    game = argv[argv.index("--game") + 1] if "--game" in argv else "build/xbla"
    out = argv[argv.index("--out") + 1] if "--out" in argv else "assets"
    listing, missing = find(game, out)
    print("%d pictures found, %d not in the archives %s" % (len(listing), len(missing), " ".join(missing)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
