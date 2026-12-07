"""Inventory the inherited pose vocabulary without claiming visual acceptance."""
import csv
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ACTIONS = ROOT / "runtime/ecology/ecology_actions.gd"
PRIMITIVES = ROOT / "runtime/ecology/ecology_pose_primitives.gd"
OUTPUT = ROOT / "runtime/ecology/KANTO_ANIMATION_MATRIX.csv"
BODIES = ("worm", "fixed", "winged", "bird", "biped", "quadruped", "serpent", "aquatic", "floating")


def action_clips(source: str) -> dict[str, float]:
    clips: dict[str, float] = {}
    for name, length in re.findall(r'"([a-z_]+)":\[([0-9.]+),"', source):
        clips[name] = float(length)
    return clips


def action_groups(source: str) -> dict[str, str]:
    groups: dict[str, str] = {}
    head = source.split("static func group", 1)[0]
    for group, values in re.findall(r'"([a-z_]+)":\[([^\]]*)\]', head):
        for action in re.findall(r'"([a-z_]+)"', values):
            groups[action] = group
    return groups


def main() -> None:
    clips = action_clips(ACTIONS.read_text(encoding="utf-8"))
    groups = action_groups(PRIMITIVES.read_text(encoding="utf-8"))
    aliases = {"eat_waste": "eat_meat", "absorb_charge": "sunbathe", "absorb_gas": "drink", "absorb_life_energy": "nectar", "absorb_root_light": "sunbathe", "absorb_fruit": "eat_seed"}
    for action, source in aliases.items():
        if source in groups:
            groups[action] = groups[source]
    missing = sorted(set(clips) - set(groups))
    if missing or len(clips) < 90:
        raise SystemExit(f"Incomplete shared vocabulary: {len(clips)} clips; ungrouped {missing}")
    with OUTPUT.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("body", "action", "primitive", "clip_seconds", "recipe", "natural_trigger", "visual_acceptance"))
        for body in BODIES:
            for action, seconds in sorted(clips.items()):
                # Every body inherits the recipe, but capability and actual
                # world contact decide whether a natural trigger is legal.
                writer.writerow((body, action, groups[action], seconds, "shared_pose", "requires_world_receipt_or_activity", "unverified"))
    print(f"matrix={OUTPUT.relative_to(ROOT)} bodies={len(BODIES)} clips={len(clips)} rows={len(BODIES) * len(clips)}")


if __name__ == "__main__":
    main()
