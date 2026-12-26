"""colour_png.py FILE: rewrites an 8-bit grey PNG in colour format, which the Kindle's home screen shows.
KOReader's own PNG writer always picks the grey format for a grey picture."""
import struct, sys, zlib
data = open(sys.argv[1], "rb").read()
pos, idat = 8, b""
while pos < len(data):
    size, kind = struct.unpack(">I4s", data[pos:pos + 8]); body = data[pos + 8:pos + 8 + size]; pos += size + 12
    if kind == b"IHDR": w, h, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
    if kind == b"IDAT": idat += body
if colour == 2: sys.exit("already in colour format")
assert (depth, colour, interlace) == (8, 0, 0)
raw, last, rows = zlib.decompress(idat), bytearray(w), []
for y in range(h):
    f, line = raw[y * (w + 1)], bytearray(raw[y * (w + 1) + 1:(y + 1) * (w + 1)])
    for x in range(w):
        a, b, c = line[x - 1] if x else 0, last[x], last[x - 1] if x else 0
        p = a + b - c
        near = min((abs(p - a), 0, a), (abs(p - b), 1, b), (abs(p - c), 2, c))[2]
        line[x] = (line[x] + (0, a, b, (a + b) // 2, near)[f]) & 255
    last = line
    rows.append(b"\0" + bytes(v for v in line for _ in range(3)))
def chunk(kind, body): return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
open(sys.argv[1], "wb").write(data[:8] + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))
