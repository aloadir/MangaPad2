"""Generate an opaque open-book test icon at each required iPad size."""
import struct
import zlib


def chunk(kind, data):
    return (struct.pack(">I", len(data)) + kind + data
            + struct.pack(">I", zlib.crc32(kind + data)))


def pixel(x, y):
    distance = abs(x - .5)
    if .023 < distance < .35 and .28 < y + distance * .22 < .77:
        return (255, 250, 231) if x < .5 else (105, 222, 195)
    return (26, 38, 65)


def generate(app):
    names = []
    for points in (29, 40, 76):
        name = f"Icon-{points}"
        names.append(name)
        for scale in (1, 2):
            size = points * scale
            raw = bytearray()
            for row in range(size):
                raw.append(0)
                for col in range(size):
                    raw.extend(pixel((col + .5) / size, (row + .5) / size))
            header = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
            filename = name + ("@2x" if scale == 2 else "") + ".png"
            (app / filename).write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
    return names
