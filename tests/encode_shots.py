"""Scale and annotate compact JPEG previews; full-resolution shots are stored as artifacts."""
import base64
import glob
import io
import os

from PIL import Image

CHUNK = 1800
MAX_EDGE = 480

for path in sorted(glob.glob("shots/*.jpg")):
    name = os.path.basename(path)
    with Image.open(path) as source:
        source.thumbnail((MAX_EDGE, MAX_EDGE), Image.Resampling.LANCZOS)
        preview = io.BytesIO()
        source.convert("RGB").save(preview, format="JPEG", quality=48, optimize=True)
        data = preview.getvalue()
    encoded = base64.b64encode(data).decode("ascii")
    chunks = [encoded[i:i + CHUNK] for i in range(0, len(encoded), CHUNK)]
    print(f"::warning::SHOTMETA {name} bytes={len(data)} parts={len(chunks)} preview=480px; full resolution is in the screenshots artifact")
    for idx, piece in enumerate(chunks):
        print(f"::warning::SHOT {name} part {idx + 1}/{len(chunks)}: {piece}")
print("Screenshot previews encoded.")
