"""Read only native/profile census for the 79 Kanto founder roots."""
import json
from pathlib import Path

base = Path(__file__).resolve().parents[1]
catalog = json.loads((base / "runtime/ecology/data/kanto_catalog.json").read_text(encoding="utf-8"))
profiles = json.loads((base / "runtime/ecology/data/species_profiles.json").read_text(encoding="utf-8"))
native = catalog["tables"]["species"]
groups = {}
for name, profile in profiles.items():
    groups.setdefault(profile["tribe_family"], []).append(name)
rows = []
for family, members in sorted(groups.items()):
    roots = [name for name in members if profiles[name].get("offspring") == name]
    root = roots[0] if roots else members[0]
    species = native[root]
    sexes = {native[name]["gender_ratio"] for name in members}
    egg_groups = sorted({group for name in members for group in native[name]["egg_groups"]})
    eligible = [name for name in members if "Undiscovered" not in native[name]["egg_groups"] and "Ditto" not in native[name]["egg_groups"]]
    regular = any(native[name]["gender_ratio"] not in ("Genderless", "AlwaysMale", "AlwaysFemale") for name in eligible)
    female = any(native[name]["gender_ratio"] in ("AlwaysFemale", "Female50Percent", "FemaleOneEighth", "Female25Percent", "Female75Percent", "FemaleSevenEighths") for name in eligible)
    male = any(native[name]["gender_ratio"] in ("AlwaysMale", "Female50Percent", "FemaleOneEighth", "Female25Percent", "Female75Percent", "FemaleSevenEighths") for name in eligible)
    if family == "ditto":
        classification = "Ditto partner only; Ditto x Ditto impossible"
    elif not eligible:
        classification = "impossible: Undiscovered"
    elif female and male:
        classification = "natural two-sex egg-group pair"
    elif regular:
        classification = "natural two-sex egg-group pair"
    else:
        classification = "Ditto or cross-family partner required"
    if any(len(native[name].get("offspring", [])) > 1 for name in members):
        classification += "; multiple native offspring"
    outside = sorted({str(edge) for name in members for edge in profiles[name].get("outside_scope_evolutions", [])})
    rows.append({"family": family, "root": root, "members": members, "eligible_members": eligible,
                 "native_egg_groups": egg_groups, "gender_ratios": sorted(sexes), "classification": classification,
                 "out_of_scope_evolutions": outside})
assert len(rows) == 79 and len(profiles) == 151 and len(native) == 151
out = base / ".codex-maker/KANTO_BREEDING_FAMILY_AUDIT.json"
out.write_text(json.dumps({"source": "native kanto_catalog.json and species_profiles.json", "families": rows}, indent=2), encoding="utf-8")
print(f"Audited {len(rows)} roots, {sum(map(lambda x: len(x['members']), rows))} descendant profiles")
for category in sorted({row["classification"] for row in rows}):
    print(category, sum(row["classification"] == category for row in rows))
