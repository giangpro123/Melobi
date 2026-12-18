#!/usr/bin/env python3
"""Copy the finals from art/accepted into assets/art, trimmed and resized.

Run from anywhere: python3 melobi-app/tool/prepare_art.py
Needs cwebp (brew install webp). Never writes to art/.

Characters: the 3 poses of a player share ONE crop box (the union of their
alpha bounds), so swapping poses keeps them aligned. Output is WebP with
alpha, longest side CHAR_MAX px (suits 2x phones and tablets).
Instruments: not cropped (play-screen zones are measured on the full frame),
only resized to INSTR_W px wide.
"""
import json, os, struct, subprocess, sys, zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "art", "accepted")
OUT = os.path.join(ROOT, "melobi-app", "assets", "art")
IDS = ["bau", "tranh", "sao", "trung", "trong", "gong"]
CHAR_MAX = 512
INSTR_W = 1280
ALPHA_MIN = 12  # ignore faint fringe when measuring bounds


def alpha_bounds(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos, idat = 8, b""
    while pos < len(data):
        n, t = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if t == b"IHDR":
            w, h, depth, ctype, _, _, il = struct.unpack(">IIBBBBB", body)
            assert depth == 8 and ctype == 6 and il == 0, "need 8-bit RGBA"
        elif t == b"IDAT":
            idat += body
        pos += 12 + n
    raw = zlib.decompress(idat)
    bpp, stride = 4, w * 4
    prev = bytearray(stride)
    x0, y0, x1, y1 = w, h, -1, -1
    p = 0
    for y in range(h):
        f = raw[p]
        line = bytearray(raw[p + 1:p + 1 + stride])
        p += 1 + stride
        if f == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 255
        elif f == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                pr = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        prev = line
        al = line[3::4]
        if max(al) >= ALPHA_MIN:
            xs = [i for i, v in enumerate(al) if v >= ALPHA_MIN]
            x0, x1 = min(x0, xs[0]), max(x1, xs[-1])
            y0, y1 = min(y0, y), max(y1, y)
    return x0, y0, x1 + 1, y1 + 1, w, h


def cwebp(src, dst, crop=None, size=None):
    cmd = ["cwebp", "-quiet", "-q", "88", "-alpha_q", "95", "-exact"]
    if crop:
        cmd += ["-crop", *map(str, crop)]
    if size:
        cmd += ["-resize", *map(str, size)]
    subprocess.run(cmd + [src, "-o", dst], check=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    manifest = {}

    def group(files, names, key):
        bs = [alpha_bounds(os.path.join(SRC, f)) for f in files]
        x0 = min(b[0] for b in bs); y0 = min(b[1] for b in bs)
        x1 = max(b[2] for b in bs); y1 = max(b[3] for b in bs)
        # small safety margin so squash/pose edges never touch the border
        m = 6
        x0, y0 = max(0, x0 - m), max(0, y0 - m)
        x1, y1 = min(bs[0][4], x1 + m), min(bs[0][5], y1 + m)
        w, h = x1 - x0, y1 - y0
        s = CHAR_MAX / max(w, h)
        ow, oh = round(w * s), round(h * s)
        for f, n in zip(files, names):
            cwebp(os.path.join(SRC, f), os.path.join(OUT, n),
                  crop=(x0, y0, w, h), size=(ow, oh))
        manifest[key] = {"crop": [x0, y0, w, h], "size": [ow, oh]}

    for i in IDS:
        group([f"final_player_{i}.png", f"final_player_{i}_pose1.png",
               f"final_player_{i}_pose2.png"],
              [f"player_{i}.webp", f"player_{i}_pose1.webp",
               f"player_{i}_pose2.webp"], f"player_{i}")
    group(["final_mascot_note.png"], ["mascot.webp"], "mascot")
    moods = ["happy", "tired", "surprised", "sad", "proud", "calm", "dizzy",
             "love", "angry", "cheer", "sleepy", "shy"]
    group([f"mascot_{m}.png" for m in moods], [f"mascot_{m}.webp" for m in moods],
          "mascot_moods")
    for i in IDS:
        cwebp(os.path.join(SRC, f"final_{i}.png"),
              os.path.join(OUT, f"instrument_{i}.webp"), size=(INSTR_W, 0))
    with open(os.path.join(OUT, "manifest.json"), "w") as fh:
        json.dump(manifest, fh, indent=1, sort_keys=True)
        fh.write("\n")
    print(json.dumps(manifest))


if __name__ == "__main__":
    sys.exit(main())
