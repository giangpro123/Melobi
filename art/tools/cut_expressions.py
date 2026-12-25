#!/usr/bin/env python3
"""Cut Melobi's expression sheet (art/brand/mascot_expressions.png: 4x3 cells, a
white note on coral) into one die-cut sticker per expression: the white Melobi
exactly as drawn, on a coral backing a few pixels wider than the figure, so the
face (cut out of the white) shows coral like in the sheet. Transparent outside.
Needs ffmpeg. Writes art/accepted/mascot_<name>.png (one per cell)."""
import pathlib, subprocess
from collections import deque

ROOT = pathlib.Path(__file__).resolve().parent.parent
SHEET = ROOT / "brand/mascot_expressions.png"
NAMES = ["happy", "tired", "surprised", "sad",
         "proud", "calm", "dizzy", "love",
         "angry", "cheer", "sleepy", "shy"]
BG = (255, 134, 113)        # the sheet's coral
CORAL = (255, 135, 114)     # backing colour (the brand coral)
RAD = 11                    # backing border, px at sheet scale

def load():
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=width,height",
                          "-of", "csv=p=0", str(SHEET)], capture_output=True, text=True).stdout
    w, h = [int(v) for v in out.strip().split(",")[:2]]
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(SHEET), "-f", "rawvideo",
                          "-pix_fmt", "rgb24", "-"], capture_output=True).stdout
    return w, h, raw

def cell(w, raw, x0, y0, cw, ch, corner):
    n = cw * ch
    A = [0.0] * n; C = [None] * n
    for i in range(n):
        x, y = x0 + i % cw, y0 + i // cw
        r, g, b = raw[3 * (y * w + x):3 * (y * w + x) + 3]
        # how far from the coral ground, towards white or any accent colour
        a = max((g - 150) / 100, (BG[2] - b) / 90 if b < BG[2] - 25 else 0, (b - 170) / 70)
        a = max(0.0, min(1.0, a))
        if corner and i % cw > cw * 0.68 and i // cw > ch * 0.62:
            a = 0.0  # the generator's sparkle in the sheet's corner
        A[i] = a
        if a > 0.02:
            C[i] = tuple(max(0, min(255, round((v - bgv * (1 - a)) / a))) for v, bgv in zip((r, g, b), BG))
    solid = [a > 0.4 for a in A]
    # backing: dilate the figure by RAD with a round brush ...
    back = solid[:]
    offs = [(dx, dy) for dx in range(-RAD, RAD + 1) for dy in range(-RAD, RAD + 1) if dx * dx + dy * dy <= RAD * RAD]
    for i in range(n):
        if not solid[i]:
            continue
        x, y = i % cw, i // cw
        if all(0 <= j < n and solid[j] for j in (i - 1, i + 1, i - cw, i + cw)):
            continue
        for dx, dy in offs:
            xx, yy = x + dx, y + dy
            if 0 <= xx < cw and 0 <= yy < ch:
                back[yy * cw + xx] = True
    # ... and fill everything it encloses (face, the gap by the string).
    out_ = [False] * n
    q = deque(i for i in range(n) if not back[i] and (i % cw in (0, cw - 1) or i // cw in (0, ch - 1)))
    for i in q: out_[i] = True
    while q:
        i = q.popleft(); x = i % cw
        for j in (i - 1, i + 1, i - cw, i + cw):
            if 0 <= j < n and abs(j % cw - x) <= 1 and not back[j] and not out_[j]:
                out_[j] = True; q.append(j)
    buf = bytearray(4 * n)
    for i in range(n):
        if out_[i]:
            continue
        a = A[i]
        if a > 0.02:
            c = C[i]
            px = tuple(round(cv * a + bv * (1 - a)) for cv, bv in zip(c, CORAL))
        else:
            px = CORAL
        buf[4 * i:4 * i + 4] = bytes((*px, 255))
    return buf

def main():
    w, h, raw = load()
    cw, ch = w // 4, h // 3
    for k, name in enumerate(NAMES):
        data = cell(w, raw, (k % 4) * cw, (k // 4) * ch, cw, ch, corner=(k == 11))
        dst = ROOT / "accepted" / f"mascot_{name}.png"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba",
                        "-s", f"{cw}x{ch}", "-i", "-", str(dst)], input=bytes(data), check=True)
        print(name, end=" ", flush=True)
    print()

if __name__ == "__main__":
    main()
