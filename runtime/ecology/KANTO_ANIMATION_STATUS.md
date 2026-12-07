# Universal Kanto animation, attempt 1

## Attempt 2, 2026-12-06

The strict native gate now parses its atlas path strings with explicit types;
attempt 1's raw log showed a parse failure at those two declarations. It also
checks that mere chick-food collection cannot authorize a feeding pose and that
the existing local prey atlas can yield a cropped handoff image.

The formal presentation owner now derives a whole-prey handoff sprite from the
paid `feed_chick` receipt's prey UID. It lasts only during the existing paid
feeding window and travels between the parent's and child's measured mouths.
For cave care, the contact line may reach one adjacent cave cell only when both
animals are stationary in the same cave and the real receipt names that cave.
The sprite and contact line are limited to already visible camera-section
actors. No food, position, activity or save state is written by this work.

Native and GPU verification is pending: actual Godot processes occupied the
machine at each test decision. The supervisor's serial next command is
`D:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path D:\PKSA-final\PokemonNextGen --script res://tools/qa_kanto_universal_animation_live.gd`.
Keep its exit code and raw log, then run continuous GPU normal-zoom samples
with real `feed_chick` cave and whole-prey receipts. Independent no-text
recognition, audio, natural coverage of 36 leisure modes, all 79 actions and
all nine body types remain open. The matrix records inherited pose recipes,
not completed behavioral or visual acceptance.

The shipped formal scene still uses `ecology_scene.gd` and its shared readable
animator. No new behavior state machine or art was introduced. The action
inventory is `KANTO_ANIMATION_MATRIX.csv`: 9 bodies × 106 distinct inherited
pose recipes. Each cell marks natural triggering and visual acceptance as
unverified; a recipe is not proof that the world can perform the action.

This attempt aligned meat and burrower seed receipts with their visible action
names, anchored paid feeding props at the measured mouth, added parent to child
contact from an actual `feed_chick` receipt when both actors are visible, and
made biped, serpent and aquatic gait frames follow measured displacement.
Meat fed to chicks uses the existing raw meat image. All added contact and
pose work is local to visible actors; world positions, stock and payment stay
with the existing model.

`tools/qa_kanto_universal_animation_live.gd` is the strict native technical
gate. It checks the formal entry, 384 × 288 world and 296 founders, 146 active
profiles, all nine body templates, 36 leisure definitions, inherited clips,
asset source hashes, event name mapping, and visible actors in the camera
section. It prints `KANTO_UNIVERSAL_ANIMATION_LIVE_OK` only if every assertion
passes. It disables autosave and does not open a player save.

Native execution and GPU capture remain pending because other Godot processes
were running throughout the attempt. No native pass, screenshot, sound capture,
natural 36-mode coverage, per-action physical contact acceptance, or independent
no-text visual acceptance is claimed. The next serial run is the native gate,
then normal zoom GPU continuous samples with real world receipts and audio.
The child contact line currently covers visible surface pairs; cave care and
whole-prey transfer still need independent visual inspection and any necessary
repair. Existing Kanto assets remain byte-for-byte local copies with source and
SHA-256 entries in `data/kanto_asset_manifest.json`; that manifest states that
external redistribution rights have not been established. No donor code or
new external asset was copied in this attempt.
