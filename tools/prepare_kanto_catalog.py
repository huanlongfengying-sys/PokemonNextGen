"""Prepare the exact native Gen I slice for the isolated Kanto ecology profile.

Uses the same decoded table shape as prepare_ecology_catalog.py. This is a
data artifact only; it does not enable species, evolutions, or encounters.
"""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "imported_database_v2/database"
SCOPE = json.loads((ROOT / ".godotmaker/KANTO_SCOPE.json").read_text(encoding="utf-8"))
OUT = ROOT / "runtime/ecology/data/kanto_catalog.json"


def decode(value):
    if isinstance(value, list):
        return [decode(x) for x in value]
    if isinstance(value, dict):
        if "$symbol" in value:
            return value["$symbol"]
        if "$hash" in value:
            return {str(decode(k)): decode(v) for k, v in value["$hash"]}
        return {k: decode(v) for k, v in value.items()}
    return value


def load(name):
    raw = (SOURCE / f"{name}.dat.json").read_bytes()
    rows = json.loads(raw)["data"]["$hash"]
    table = {decode(row[1]["id"]): decode(row[1]) for row in rows
             if isinstance(row[1], dict) and "id" in row[1]}
    return table, hashlib.sha256(raw).hexdigest()


species_all, hs = load("species")
assert hs == SCOPE["source_sha256"], "native species source drifted from scope"
ids = SCOPE["species"]
assert len(ids) == len(set(ids)) == 151
species = {name: species_all[name] for name in ids}
assert all(row["species"] == name and row["form"] == 0
           for name, row in species.items()), "scope includes nonstandard forms"

move_ids = set()
ability_ids = set()
native_edges = []
outside_edges = []
evolution_item_ids = set()
evolution_item_ids.add("POKEBALL")  # PokemonIndividual.create default ball
for name, row in species.items():
    move_ids.update(move for _, move in row["moves"])
    move_ids.update(row["tutor_moves"])
    move_ids.update(row["egg_moves"])
    ability_ids.update(row["abilities"] + row["hidden_abilities"])
    for edge in row["evolutions"]:
        assert len(edge) == 4 and isinstance(edge[3], bool), (name, edge)
        if edge[3]:
            continue  # native predecessor reference, not a forward evolution
        record = [name, *edge[:3]]
        (native_edges if edge[0] in species else outside_edges).append(record)
        if edge[1] in ("Item", "TradeItem", "DayHoldItem"):
            evolution_item_ids.add(edge[2])

moves_all, hm = load("moves")
abilities_all, ha = load("abilities")
items_all, hi = load("items")
assert move_ids <= moves_all.keys(), "missing native move dependencies"
assert ability_ids <= abilities_all.keys(), "missing native ability dependencies"
assert evolution_item_ids <= items_all.keys(), "missing evolution item dependencies"
assert len(outside_edges) == len(SCOPE["outside_scope_evolution_links"])
assert len(SCOPE["families"]) == 79
assert sum(f["initial_count"] for f in SCOPE["families"]) == 316
assert {member for family in SCOPE["families"] for member in family["members"]} == set(ids)
assert {family["root"] for family in SCOPE["families"]} == set(
    family["members"][0] for family in SCOPE["families"])

result = {
    "schema": 1,
    "scope": "Kanto 001-151 standard forms, native records only",
    "source_sha256": {"species": hs, "moves": hm, "abilities": ha, "items": hi},
    "founder_roots": [family["root"] for family in SCOPE["families"]],
    "native_evolution_edges": native_edges,
    "outside_scope_evolution_edges": outside_edges,
    "tables": {
        "species": species,
        "moves": {name: moves_all[name] for name in sorted(move_ids)},
        "abilities": {name: abilities_all[name] for name in sorted(ability_ids)},
        "items": {name: items_all[name] for name in sorted(evolution_item_ids)},
    },
}
OUT.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps({"species": len(species), "families": 79, "founders": 316,
                  "moves": len(move_ids), "abilities": len(ability_ids),
                  "evolution_items": len(evolution_item_ids),
                  "native_edges": len(native_edges), "outside_edges": len(outside_edges),
                  "output_sha256": hashlib.sha256(OUT.read_bytes()).hexdigest()}, indent=2))
