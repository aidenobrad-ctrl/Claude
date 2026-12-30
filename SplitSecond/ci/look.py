"""Checks a screenshot shows a drawn game and not a blank or frozen screen.
Usage: look.py <shot.png> [<earlier shot.png> that it must differ from]
       look.py --preview <shot.png>   prints a small copy as base64, to see it from the log alone
       look.py --button <text>        reads a uiautomator dump and prints where that button is"""
import base64
import re
import struct
import sys
import zlib


def rows(path):
    """Decodes an 8-bit RGB or RGBA PNG into (channels, list of rows)."""
    d = open(path, "rb").read()
    assert d[:8] == b"\x89PNG\r\n\x1a\n", path + " is not a PNG"
    w, _h, depth, kind = struct.unpack(">IIBB", d[16:26])
    assert depth == 8 and kind in (2, 6), "unexpected PNG format"
    n = 4 if kind == 6 else 3
    data, i = b"", 8
    while i < len(d):
        size = struct.unpack(">I", d[i:i + 4])[0]
        if d[i + 4:i + 8] == b"IDAT":
            data += d[i + 8:i + 8 + size]
        i += size + 12
    raw = zlib.decompress(data)
    stride = w * n
    out, prev = [], bytearray(stride)
    for y in range(0, len(raw), stride + 1):
        f, line = raw[y], bytearray(raw[y + 1:y + 1 + stride])
        for x in range(stride):
            a = line[x - n] if x >= n else 0
            b = prev[x]
            c = prev[x - n] if x >= n else 0
            if f == 1:
                line[x] = (line[x] + a) & 255
            elif f == 2:
                line[x] = (line[x] + b) & 255
            elif f == 3:
                line[x] = (line[x] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        out.append(line)
        prev = line
    return n, out


def grid(path):
    n, r = rows(path)
    return [tuple(line[x:x + 3]) for line in r[::12] for x in range(0, len(line), 12 * n)]


def preview(path, step=5):
    n, r = rows(path)
    small = [b"".join(bytes(line[x:x + 3]) for x in range(0, len(line), step * n)) for line in r[::step]]

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    head = struct.pack(">IIBBBBB", len(small[0]) // 3, len(small), 8, 2, 0, 0, 0)
    body = zlib.compress(b"".join(b"\0" + line for line in small), 9)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", body) + chunk(b"IEND", b"")


if sys.argv[1] == "--preview":
    print("PREVIEW", sys.argv[2], base64.b64encode(preview(sys.argv[2])).decode())
    sys.exit(0)

if sys.argv[1] == "--button":
    for node in re.findall(r"<node[^>]*>", sys.stdin.read()):
        at = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
        if at and f'text="{sys.argv[2]}"' in node:
            x0, y0, x1, y1 = map(int, at.groups())
            print((x0 + x1) // 2, (y0 + y1) // 2)
            break
    sys.exit(0)

now = grid(sys.argv[1])
colours = len({(r >> 4, g >> 4, b >> 4) for r, g, b in now})
lit = sum(max(p) > 40 for p in now) / len(now)
mean = [round(sum(p[i] for p in now) / len(now)) for i in range(3)]
print(f"{sys.argv[1]}: {colours} colours, {lit:.0%} lit, average {mean}")
ok = colours >= 40 and lit >= 0.05
if len(sys.argv) > 2:
    then = grid(sys.argv[2])
    moved = sum(max(abs(a - b) for a, b in zip(p, q)) > 24 for p, q in zip(now, then)) / len(now)
    print(f"  {moved:.0%} of it changed since {sys.argv[2]}")
    ok = ok and moved >= 0.02
sys.exit(0 if ok else 1)
