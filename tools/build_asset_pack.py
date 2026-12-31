#!/usr/bin/env python3
"""Build a data-only .hannespack from a JSON manifest and local static GLBs.
Game performs the definitive geometry, role and license validation when importing.
"""
import argparse
import base64
import json
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("manifest", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
source = args.manifest.resolve(strict=True)
pack = json.loads(source.read_text(encoding="utf-8"))
if not isinstance(pack, dict) or pack.get("format") != "hannes-asset-pack" or pack.get("version") not in (1, 2, 3):
    parser.error("Expected a HANNES asset pack v1, v2 or v3 manifest.")
limit = {1:16, 2:24, 3:128}[pack["version"]]
models = pack.get("models", [])
if not isinstance(models, list) or len(models) > limit:
    parser.error(f"Expected at most {limit} models.")
if args.output.suffix != ".hannespack":
    parser.error("Output must end in .hannespack.")
for model in models:
    if not isinstance(model, dict) or not isinstance(model.get("file"), str):
        parser.error("Each model needs a relative file path.")
    relative = Path(model.pop("file"))
    if relative.is_absolute() or ".." in relative.parts or relative.suffix.lower() != ".glb":
        parser.error("Model paths must be relative GLBs beneath the manifest directory.")
    path = (source.parent / relative).resolve(strict=True)
    if not path.is_relative_to(source.parent):
        parser.error("Model path escapes manifest directory.")
    if path.stat().st_size > 4 * 1024 * 1024:
        parser.error(f"{relative}: maximum GLB size is 4 MiB.")
    raw = path.read_bytes()
    if not raw.startswith(b"glTF"):
        parser.error(f"{relative}: not a GLB.")
    model["glb"] = base64.b64encode(raw).decode("ascii")
data = json.dumps(pack, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
if len(data) > 12 * 1024 * 1024:
    parser.error("Pack exceeds the 12 MiB limit.")
with args.output.open("xb") as file:
    file.write(data)
print(f"Built {args.output} ({len(data):,} bytes). Import it in HANNES Game to validate.")
