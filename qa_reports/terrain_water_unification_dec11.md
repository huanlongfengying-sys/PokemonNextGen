# 2026-12-11 native GPU direct-owner acceptance and common terrain water path

Native RTX 5060 Laptop GPU, Godot 4.7.2 Compatibility, 12 paired views before this round terrain changes: direct_owner_gpu_dec11.log exit 0; 2244 direct instance records, zero duplicate individual meshes/materials/casters, old draws 7580 -> 3867, CPU submission 113056 -> 90946 us, main 34/460800 and shadow 43/1769472 differing samples, 12/12 exact resource picks, unchanged snapshot. This is the prior direct-owner architecture fully tested on GPU, not a new sustained FPS result.

Terrain changes: one water material spec for ground, live refresh and remote previews, including actual ice/pollution/marine depth; one fall-direction rule for active/remote. Water selection bypasses ground-art calculations. Refresh walks the smaller of water-key set and visible region cell area; existing water authority retained. Hidden 2D waterfall layer no longer builds cell/texture alternatives in continuous orbit (real animated OrbitTerrain face is the owner); flat view remains. Section refresh is consumed once by sync_actors and final mesh/depth is deferred to existing caller instead of redundant resource/cave/soil/water/nest/meat pass; reorient_view uses that same section entry point. No extra persistent index/manager.

Acceptance:
- water_terrain_owner_anchor_dec11.log exit 0, 6/6, four actual regions including initial anchor created via model.setup rather than remote-only create_at_epoch, 16898 water specs zero difference, 493 preview water samples zero mismatch, 2 natural falls, snapshots unchanged. Initial 3-region test missed falls and anchor remote factory returned null; expanded correct fixture, no weakened assertion.
- water_flat_falls_dec11.log GPU flat-view fall visible / culled / return all true, exit 0 (before final section dedup).
- water_orbit_fall_final_dec11.log headless actual scene natural fall (134,27), 3 animated face groups, 144 vertices, zero fallback cells/specs, snapshot unchanged, exit 0. Not a GPU pixel check.
- terrain_section_projection_dec11.log headless 12 views, 14478 resource comparisons, zero mismatch/scope changes, unchanged snapshot, exit 0.
- formal compile check passed. Scoped diff check clean.

Limits: GPU idle at turn start and direct-owner test ran; video generation python process resumed GPU load 100%, free RAM ~1.8-2.3 GiB. No unrelated process stopped. Current terrain changes not fully GPU pixel-tested, no post-change sustained 60 FPS/10x, dense/100-day, cave/bird tests. Original TileMap material source and mesh adapters remain. No official save changes, no Git push.
