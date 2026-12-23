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


def tabs(app):
    from math import atan2, cos, hypot

    def mark(name, x, y):
        if name == 'library':
            return 4 <= y <= 22 and (3 <= x <= 7 or 9 <= x <= 13 or 15 <= x-.22*(y-4) <= 19)
        if name == 'sources':
            return 7 < hypot(x-10,y-10) < 9.5 or (15<x<23 and abs(y-x)<1.9)
        if name == 'files':
            return (2<x<23 and 7<y<21) or (2<x<11 and 4<y<=7)
        if name == 'updates':
            return (9<y<12 and 4<x<21) or (13<y<16 and 4<x<21) or (5<y<8 and 4<x<21) or (17<y<20 and 4<x<15)
        return 4 < hypot(x-12.5,y-12.5) < 9.5+1.6*cos(8*atan2(y-12.5,x-12.5))

    for name in ('library','sources','files','updates','settings'):
        for scale in (1, 2):
            size = 25*scale
            data = bytearray()
            for y in range(size):
                data.append(0)
                for x in range(size):
                    alpha = sum(mark(name,(x+i/4+.125)/scale,(y+j/4+.125)/scale)
                                for i in range(4) for j in range(4))
                    data.extend((0,0,0,255*alpha//16))
            header = struct.pack(">IIBBBBB", size,size,8,6,0,0,0)
            path = app/(name+('@2x' if scale==2 else '')+'.png')
            path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',header)
                             +chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b''))
