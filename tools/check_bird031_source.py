"""Source/asset integrity only. Does not launch or compile Godot."""
import hashlib
import json
import re
import struct
from pathlib import Path

root = Path(__file__).resolve().parents[1]
ecology = root / 'runtime/ecology'
files = [
    'ecology_bird_life.gd', 'ecology_birds.gd', 'ecology_motor.gd',
    'ecology_realtime_combat.gd', 'ecology_combat.gd', 'ecology_environment.gd',
    'ecology_defense.gd', 'ecology_spatial_motion.gd', 'ecology_activity_tasks.gd',
    'ecology_leisure.gd', 'ecology_tribes.gd', 'ecology_experience.gd',
    'ecology_actions.gd', 'ecology_pose_primitives.gd', 'ecology_animator.gd',
    'ecology_inspector.gd', 'caterpie_lab.gd', 'caterpie_world.gd',
]
paths = [ecology / f for f in files] + [root / 'tools/qa_bird031.gd']
errors = []
for path in paths:
    source = path.read_text(encoding='utf-8-sig')
    # Lexical checks deliberately do not claim GDScript compilation.
    tokens = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|#[^\n]*', '', source)
    stack = []
    for char in tokens:
        if char in '([{':
            stack.append(char)
        elif char in ')]}':
            if not stack or stack.pop() != {')':'(', ']':'[', '}':'{'}[char]:
                errors.append(f'{path.name}: bracket mismatch')
                break
    if stack:
        errors.append(f'{path.name}: unclosed brackets')
    names = re.findall(r'^(?:static )?func\s+(\w+)\(', source, re.M)
    if len(names) != len(set(names)):
        errors.append(f'{path.name}: duplicate function names')
    for ref in re.findall(r'preload\("res://([^"\n]+)"\)', source):
        if not (root / ref).is_file():
            errors.append(f'{path.name}: missing preload {ref}')

hooks = {
    'caterpie_world.gd': ['Habitat.install_bird_cover(self)', 'Motor.recover_air(self', 'Birds.valid_food_ledger(self', 'Birds.tick(self,a)'],
    'ecology_birds.gd': ['Life.nursery_tick(', 'Life.fledge(', 'Life.territory_tick(', 'Life.detail_tick(', 'w.Combat.start_air(', 'prey_carried'],
    'ecology_realtime_combat.gd': ['Motor.contact3(', 'Motor.touching3(', 'step_air_actor(', 'Stamina.spend('],
    'ecology_tribes.gd': ['formation_flight', 'bird_last_patrol', 'food_score(w,home,g.family)'],
    'ecology_defense.gd': ['Habitat.sight_clear(', 'Habitat.fits_cover('],
    'caterpie_lab.gd': ['shrub_refuge', 'bird_dust_ground', 'bird_carry_asset'],
}
for name, required in hooks.items():
    text = (ecology / name).read_text(encoding='utf-8-sig')
    for hook in required:
        if hook not in text:
            errors.append(f'{name}: absent hook {hook}')

manifest = json.loads((ecology / 'data/manifest.json').read_text(encoding='utf-8-sig'))
for name in ('shrub_refuge', 'bird_dust_ground'):
    entry = manifest['assets'][name]
    data = (root / entry['path'].removeprefix('res://')).read_bytes()
    if data[:8] != b'\x89PNG\r\n\x1a\n' or list(struct.unpack('>II', data[16:24])) != entry['size']:
        errors.append(f'{name}: PNG dimensions or header mismatch')
    if hashlib.sha256(data).hexdigest() != entry['sha256']:
        errors.append(f'{name}: asset digest mismatch')
    print(name, entry['size'], entry['sha256'])
print('BIRD031_SOURCE_ONLY', len(paths), 'scripts,', sum(map(len, hooks.values())), 'hooks, 2 assets')
for error in errors:
    print('FAIL', error)
print('PASS source/asset integrity' if not errors else 'FAIL source/asset integrity')
print('Godot compilation and runtime tests: NOT RUN')
raise SystemExit(bool(errors))
