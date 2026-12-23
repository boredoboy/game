"""Scale screenshot previews for API-side visual audit; full-quality originals remain artifacts."""
import base64
import glob
import io
import os

from PIL import Image

CHUNK = 1800
PREVIEW_EDGE = 480

for path in sorted(glob.glob("Screenshots/*.jpg")):
    name = os.path.basename(path)
    with Image.open(path) as source:
        source.thumbnail((PREVIEW_EDGE, PREVIEW_EDGE), Image.Resampling.LANCZOS)
        buffer = io.BytesIO()
        source.convert("RGB").save(buffer, format="JPEG", quality=48, optimize=True)
        payload = base64.b64encode(buffer.getvalue()).decode("ascii")
    chunks = [payload[i:i + CHUNK] for i in range(0, len(payload), CHUNK)]
    print(f"::warning::SHOTMETA {name} parts={len(chunks)}; full-resolution original is in the artifact")
    for index, chunk in enumerate(chunks):
        print(f"::warning::SHOT {name} part {index + 1}/{len(chunks)}: {chunk}")
print("Screenshot previews encoded.")
