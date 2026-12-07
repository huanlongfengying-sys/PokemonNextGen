"""Author missing capability declarations from the retained native species
catalog and existing anatomical profiles. This is a gameplay balance policy,
not an assertion that every species canonically knows an attack at birth.
Existing hand-authored capabilities are preserved. Runtime reads declarations
only; no level-up/tutor move name is needed to create a capability recipe.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "runtime/ecology/data"
PATH = ROOT / "species_profiles.json"
profiles = json.loads(PATH.read_text(encoding="utf8"))
native = json.loads((ROOT / "kanto_catalog.json").read_text(encoding="utf8"))["tables"]["species"]
# Energy can express only compatible initial material carrier geometries.
# Physical-only elements need not have a remote emission technique.
forms = {
    "FIRE": ("line", "ball", "cloud"), "WATER": ("line", "ball"),
    "ELECTRIC": ("line", "ball"), "GRASS": ("net", "ball"),
    "ICE": ("line", "ball"), "POISON": ("cloud", "ball"),
    "GROUND": ("ball",), "FLYING": ("line", "cloud"),
    "PSYCHIC": ("ball", "line"), "BUG": ("net",),
    "ROCK": ("ball",), "GHOST": ("ball", "cloud"),
    "DRAGON": ("line", "ball"), "DARK": ("cloud",),
    "STEEL": ("ball",), "FAIRY": ("ball",),
}
parts = {"mouth", "beak", "wing", "claw", "tail", "talon", "body"}
heal_elements = {"GRASS", "WATER", "FAIRY", "PSYCHIC"}
changed = 0
for species, profile in profiles.items():
    if profile["innate_energy"] and profile["techniques"]:
        continue
    energy = profile["innate_energy"] or list(native[species]["types"])
    assert energy
    techniques = []
    if profile["mobile"] and profile["body"] != "fixed":
        if parts.intersection(profile["parts"]):
            techniques.append("part_contact")
        for t in energy:
            for form in forms.get(t, ()):
                if form not in techniques:
                    techniques.append(form)
        # Aquatic profiles already have a water medium and need a carrier
        # in the current underwater executor; pure physical anatomy is
        # still available in compatible venues.
        if profile["body"] == "aquatic" and not any(f in techniques for f in ("line", "ball", "net", "cloud")):
            techniques.append("line")
        techniques.append("self_boost")
        if heal_elements.intersection(energy):
            techniques.append("self_heal")
    else:
        # Immobile life stages use self-maintenance, not locomotor attacks.
        techniques = ["self_heal"]
    profile["innate_energy"] = energy
    profile["techniques"] = techniques
    changed += 1
assert len(profiles) == 151 and all(v["innate_energy"] and v["techniques"] for v in profiles.values())
PATH.write_text(json.dumps(profiles, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
print(f"Capability declarations added: {changed}; total: {len(profiles)}")
