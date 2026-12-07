"""Inventory native walking-sheet candidates without substituting other species."""
import hashlib
import json
from pathlib import Path
from PIL import Image, UnidentifiedImageError

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT.parent / "mkxp-z/Graphics/Characters"
SCOPE = json.loads((ROOT / ".godotmaker/KANTO_SCOPE.json").read_text(encoding="utf-8"))
OUT = ROOT / "runtime/ecology/data/kanto_walking_inventory.json"
rows = {}
for species in SCOPE["species"]:
    options = []
    for folder in (SOURCE, SOURCE / "NM_Followers", SOURCE / "Followers"):
        if not folder.is_dir():
            continue
        for path in folder.glob(f"*{species}*.png"):
            if "shiny" in str(path).lower():
                continue
            stem = path.stem.upper()
            # Reject compound forms, costumes, and names containing another
            # creature. FA_, NM_, or bare names retain original identity.
            if stem not in (species.upper(), f"FA_{species.upper()}", f"NM_{species.upper()}"):
                continue
            raw = path.read_bytes()
            try:
                with Image.open(path) as image:
                    size = list(image.size)
                    image.verify()
                valid = size[0] % 4 == 0 and size[1] % 4 == 0
            except (UnidentifiedImageError, OSError, ValueError):
                size = None
                valid = False
            options.append({"path": str(path.relative_to(SOURCE.parent.parent)).replace("\\", "/"),
                            "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
                            "size": size, "four_by_four_cells": valid})
    rows[species] = options
OUT.write_text(json.dumps({"schema": 1, "source_root": str(SOURCE), "species": rows}, indent=2), encoding="utf-8")
missing = [name for name in SCOPE["species"] if not any(x["four_by_four_cells"] for x in rows[name])]
print(json.dumps({"species_with_valid_exact_sheet": 151 - len(missing), "missing": missing,
                  "output_sha256": hashlib.sha256(OUT.read_bytes()).hexdigest()}, indent=2))
