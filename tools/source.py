"""Where the files of a game lie and how their numbers are written: the PC release keeps them in DATA with the low byte first, the console
release in DATA_BE with the high byte first. The files have the same layout otherwise.
"""
import os
import struct

order = ">"


def folder(game):
    """The folder of the archives of a game. What is unpacked from then on is read in its byte order."""
    global order
    high = os.path.join(game, "DATA_BE", "JETRADIO")
    order = ">" if os.path.isdir(high) else "<"
    return high if order == ">" else os.path.join(game, "DATA", "JETRADIO")


def unpack_from(form, data, at=0):
    return struct.unpack_from(order + form, data, at)
