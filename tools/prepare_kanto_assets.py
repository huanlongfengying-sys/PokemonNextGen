"""Copy exact native walking sheets and cries into an isolated Kanto intake.

Original project art stays byte-for-byte intact. This step only prepares
assets; runtime admission and visual QA are separate gates.
"""
import hashlib
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ORIGINAL = ROOT.parent / "mkxp-z"
DATA = ROOT / "runtime/ecology/data"
OUT = DATA / "kanto"
OUT.mkdir(exist_ok=True)
SCOPE = json.loads((ROOT / ".godotmaker/KANTO_SCOPE.json").read_text(encoding="utf-8"))
INVENTORY = json.loads((DATA / "kanto_walking_inventory.json").read_text(encoding="utf-8"))["species"]


def put(name, path, image=True):
    raw = path.read_bytes()
    target = OUT / name
    target.write_bytes(raw)
    assert target.read_bytes() == raw
    row = {"path": f"res://runtime/ecology/data/kanto/{name}",
           "source": str(path.relative_to(ORIGINAL)).replace("\\", "/"),
           "source_sha256": hashlib.sha256(raw).hexdigest(),
           "output_sha256": hashlib.sha256(target.read_bytes()).hexdigest()}
    if image:
        with Image.open(path) as sheet:
            sheet.load()
            assert sheet.size == (256, 256), (path, sheet.size)
            assert sheet.mode in ("RGBA", "P")
            alpha = sheet.convert("RGBA").getchannel("A")
            row["size"] = [256, 256]
            row["layout"] = "4 directions x 4 frames, 64 x 64 cell"
            row["foot_anchor"] = [32, 64]
            row["opaque_bounds"] = list(alpha.getbbox() or (0, 0, 0, 0))
    else:
        assert raw.startswith(b"OggS"), path
    return row


manifest = {"schema": 1, "scope": "Kanto 001-151 standard forms",
            "license_status": "native project art; external redistribution rights not established",
            "operation": "byte-for-byte copy; nearest sampling in ecology renderer",
            "species": {}}
for species in SCOPE["species"]:
    candidates = [x for x in INVENTORY[species] if x["four_by_four_cells"]]
    assert candidates, species
    candidates.sort(key=lambda x: (0 if Path(x["path"]).name.upper() == f"FA_{species}.PNG".upper() else
                                   1 if "NM_Followers/" in x["path"] else 2, x["path"]))
    normal = ORIGINAL / candidates[0]["path"]
    shiny = ORIGINAL / "Graphics/Characters/NM_Followers shiny" / f"{species}.png"
    cry = ORIGINAL / "Audio/SE/NM_Cries" / f"{species}.ogg"
    manifest["species"][species] = {
        "normal": put(f"{species}.png", normal),
        "shiny": put(f"{species}_shiny.png", shiny),
        "cry": put(f"se_cry_{species}.ogg", cry, False),
    }

path = DATA / "kanto_asset_manifest.json"
path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps({"species": len(manifest["species"]), "assets": len(manifest["species"]) * 3,
                  "bytes": sum(p.stat().st_size for p in OUT.iterdir() if p.is_file()),
                  "manifest_sha256": hashlib.sha256(path.read_bytes()).hexdigest()}, indent=2))
