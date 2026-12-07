"""Materialize lossless native asset transport and exact rodent database slice."""
import base64
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "runtime/ecology/data"
DB = ROOT / "imported_database_v2/database"
ORIGINAL = ROOT.parent / "mkxp-z"
ASSETS = {
    "cave_native_atlas": "Graphics/Tilesets/FA_Caves.png",
    "RATTATA": "Graphics/Characters/FA_RATTATA.png",
    "RATICATE": "Graphics/Characters/FA_RATICATE.png",
    "RATTATA_shiny": "Graphics/Characters/NM_Followers shiny/RATTATA.png",
    "RATICATE_shiny": "Graphics/Characters/NM_Followers shiny/RATICATE.png",
}

def decode(v):
    if isinstance(v, list):
        return [decode(x) for x in v]
    if isinstance(v, dict):
        if "$symbol" in v:
            return str(v["$symbol"])
        if "$hash" in v:
            out = {}
            for k, x in v["$hash"]:
                k = decode(k)
                if isinstance(k, (list, dict)):
                    k = json.dumps(k, ensure_ascii=False)
                out[k] = decode(x)
            return out
        return {k: decode(x) for k, x in v.items()}
    return v

def select(name, ids):
    raw = json.loads((DB / (name + ".dat.json")).read_text(encoding="utf-8"))
    result = {}
    for _, row in raw["data"]["$hash"]:
        if not isinstance(row, dict):
            continue
        key = decode(row.get("id"))
        if key in ids:
            result[key] = decode(row)
    assert set(result) == set(ids), (name, set(ids)-set(result))
    return result

def main():
    manifest = {}
    for name, rel in ASSETS.items():
        raw = base64.b64decode((DATA / (name + ".b64.txt")).read_text().strip())
        source = (ORIGINAL / rel).read_bytes()
        assert raw == source, rel
        assert raw.startswith(b"\x89PNG\r\n\x1a\n")
        (DATA / (name + ".png")).write_bytes(raw)
        manifest[name] = {"source": rel, "sha256": hashlib.sha256(raw).hexdigest(),
                          "width": int.from_bytes(raw[16:20], "big"), "height": int.from_bytes(raw[20:24], "big")}
    species = select("species", {"RATTATA", "RATICATE"})
    moves = {m[1] for row in species.values() for m in row["moves"]}
    abilities = {a for row in species.values() for a in row["abilities"] + row["hidden_abilities"]}
    tables = {"species": species, "moves": select("moves", moves), "abilities": select("abilities", abilities)}
    out = DATA / "rodent_catalog.json"
    out.write_text(json.dumps({"schema": 1, "tables": tables}, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    manifest["rodent_catalog"] = {"sha256": hashlib.sha256(out.read_bytes()).hexdigest(), "species": sorted(species), "moves": len(moves), "abilities": len(abilities)}
    (DATA / "cave033_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(manifest, ensure_ascii=True))

if __name__ == "__main__":
    main()
