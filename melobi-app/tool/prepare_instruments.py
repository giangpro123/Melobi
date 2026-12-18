#!/usr/bin/env python3
"""Converts the Max instruments to FLAC for the app: assets/instruments/.

Only samples the .sfz files use are included. Files in Melobi/ are never changed.
Needs ffmpeg. Usage: tool/prepare_instruments.py [16|24]   (bits, default 16)

Writes files.txt (the list the app extracts) and version.txt (a hash of the
contents; the app re-extracts when it changes).
"""
import hashlib
import pathlib
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

APP = pathlib.Path(__file__).resolve().parent.parent
SOURCE = APP.parent / "Melobi"
OUT = APP / "assets" / "instruments"
IDS = ["bau", "tranh", "sao", "trung", "trong", "gong"]
BITS = sys.argv[1] if len(sys.argv) > 1 else "16"

shutil.rmtree(OUT, ignore_errors=True)
OUT.mkdir(parents=True)
jobs = set()
for name in IDS:
    text = (SOURCE / f"{name}.sfz").read_text()
    folder = re.search(r"default_path=(\S+)", text)[1]
    for sample in re.findall(r"sample=(.+?\.wav)", text):
        jobs.add((SOURCE / folder / sample, OUT / folder / sample))
    (OUT / f"{name}.sfz").write_text(text.replace(".wav", ".flac"))


def convert(job):
    source, target = job
    target = target.with_suffix(".flac")
    target.parent.mkdir(parents=True, exist_ok=True)
    depth = (["-sample_fmt", "s16"] if BITS == "16"
             else ["-sample_fmt", "s32", "-bits_per_raw_sample", "24"])
    subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", source, "-map", "0:a",
         "-map_metadata", "-1", *depth, "-compression_level", "12", target],
        check=True)


with ThreadPoolExecutor(8) as pool:
    list(pool.map(convert, jobs))
files = sorted(p.relative_to(OUT).as_posix() for p in OUT.rglob("*")
               if p.suffix in (".sfz", ".flac"))
(OUT / "files.txt").write_text("\n".join(files) + "\n")
digest = hashlib.sha256()
for name in files:
    digest.update(name.encode())
    digest.update((OUT / name).read_bytes())
(OUT / "version.txt").write_text(digest.hexdigest()[:16] + "\n")
size = sum(p.stat().st_size for p in OUT.rglob("*") if p.is_file())
print(f"{len(jobs)} samples, {size / 1e6:.1f} MB at {BITS}-bit")
