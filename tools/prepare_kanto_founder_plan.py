"""Declare exact Kanto founding slots and unsupported evolution requirements.

This is an admission plan, not spawned actors. The runtime must consume and
validate it before the isolated world can be considered populated.
"""
import hashlib
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "runtime/ecology/data"
SCOPE = json.loads((ROOT / ".godotmaker/KANTO_SCOPE.json").read_text(encoding="utf-8"))
CATALOG = json.loads((DATA / "kanto_catalog.json").read_text(encoding="utf-8"))
SPECIES = CATALOG["tables"]["species"]

GENDERS = {
    "Genderless": ["GENDERLESS"] * 4,
    "AlwaysMale": ["MALE"] * 4,
    "AlwaysFemale": ["FEMALE"] * 4,
    "FemaleOneEighth": ["FEMALE", "MALE", "MALE", "MALE"],
    "Female25Percent": ["FEMALE", "MALE", "MALE", "MALE"],
    "Female50Percent": ["FEMALE", "MALE", "FEMALE", "MALE"],
    "Female75Percent": ["FEMALE", "FEMALE", "FEMALE", "MALE"],
    "FemaleSevenEighths": ["FEMALE", "FEMALE", "FEMALE", "MALE"],
}
founders = []
for family in SCOPE["families"]:
    root = family["root"]
    record = SPECIES[root]
    ratio = record["gender_ratio"]
    assert ratio in GENDERS, (root, ratio)
    groups = record["egg_groups"]
    for slot, gender in enumerate(GENDERS[ratio], 1):
        founders.append({"root": root, "species": root, "slot": slot,
                         "gender": gender, "native_gender_ratio": ratio,
                         "egg_groups": groups,
                         "breeding_review_required": ratio in ("Genderless", "AlwaysMale", "AlwaysFemale")
                             or "Undiscovered" in groups or "Ditto" in groups})

assert len(founders) == 316
assert Counter(row["root"] for row in founders) == {f["root"]: 4 for f in SCOPE["families"]}
assert all(row["root"] == row["species"] for row in founders)

existing_level_paths = {("CATERPIE", "METAPOD"), ("METAPOD", "BUTTERFREE"),
                        ("PIDGEY", "PIDGEOTTO"), ("PIDGEOTTO", "PIDGEOT"),
                        ("RATTATA", "RATICATE")}
requirements = []
for source, target, method, parameter in CATALOG["native_evolution_edges"]:
    requirements.append({"source": source, "target": target, "method": method,
                         "parameter": parameter,
                         "ecology_status": "existing_level_path" if (source, target) in existing_level_paths and method == "Level"
                             else "unsupported_trigger_or_species_pending",
                         "regional_form_risk": parameter in ("ALORASTONE", "GALARSTONE")})

result = {"schema": 1, "status": "admission plan; no founders spawned",
          "founders": founders, "native_evolution_requirements": requirements,
          "outside_scope_evolution_links": CATALOG["outside_scope_evolution_edges"]}
path = DATA / "kanto_founder_plan.json"
path.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps({"roots": len(set(x["root"] for x in founders)), "founders": len(founders),
                  "gender_counts": dict(Counter(x["gender"] for x in founders)),
                  "breeding_review_slots": sum(x["breeding_review_required"] for x in founders),
                  "native_edges": len(requirements), "outside_links": len(result["outside_scope_evolution_links"]),
                  "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}, indent=2))
