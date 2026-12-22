"""Кодирует скриншоты из shots/*.jpg в base64 и печатает их как ::warning-аннотации
(которые можно прочитать через GitHub API без доступа к artifact-хранилищу).
Формат строки: ::warning::SHOT <имя> part <i>/<n>: <кусок base64>
"""
import base64
import glob
import os
import sys

CHUNK = 2500

for path in sorted(glob.glob("shots/*.jpg")):
    name = os.path.basename(path)
    data = open(path, "rb").read()
    encoded = base64.b64encode(data).decode("ascii")
    chunks = [encoded[i:i + CHUNK] for i in range(0, len(encoded), CHUNK)]
    print(f"::warning::SHOTMETA {name} bytes={len(data)} parts={len(chunks)}")
    for idx, piece in enumerate(chunks):
        print(f"::warning::SHOT {name} part {idx + 1}/{len(chunks)}: {piece}")
print("Аннотации скриншотов готовы.")
