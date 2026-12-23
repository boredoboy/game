"""Expose compact Godot-generated screenshot previews through check-run annotations."""
import base64
import glob
import os

CHUNK = 1800

for path in sorted(glob.glob("shots/*_preview.jpg")):
    name = os.path.basename(path)
    with open(path, "rb") as stream:
        encoded = base64.b64encode(stream.read()).decode("ascii")
    chunks = [encoded[i:i + CHUNK] for i in range(0, len(encoded), CHUNK)]
    print(f"::warning::SHOTMETA {name} parts={len(chunks)}; full-resolution JPEG is attached as artifact")
    for idx, piece in enumerate(chunks):
        print(f"::warning::SHOT {name} part {idx + 1}/{len(chunks)}: {piece}")
print("Screenshot previews encoded.")
