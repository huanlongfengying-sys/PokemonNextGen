# Infinite world donor audit, 2026-12-06

Downloaded actual source via sparse git checkout into D:/PKSA-final/ecology_donors_20261203/infinite-world-dec06. No production scripts or formal saves modified in this research task.

| donor | pinned commit | source and use | license |
|---|---|---|---|
| https://github.com/Zylann/godot_voxel | 44ef4bf1e9914fed7c02b5577c494ff11342d2d2 | terrain/variable_lod/voxel_lod_terrain_update_clipbox_streaming.cpp (viewer window differences/load/unload); util/math/box3i.h, util/tasks/task_priority.h, threaded_task_runner.cpp; storage/voxel_data_map.cpp. Adapt 2D window and task admission; no 3D engine replacement. | MIT, retain copyright/license |
| https://github.com/mearnest-dev/infinite-generation-demo | 63f7400d58f5bdc1bba5fdb33e01016389ff46e4 | Scripts/procedural_generation.gd: generate_chunk, check_chunk_loading, process_chunk_queue. Floor/posmod negative coordinates and deduplicated request pattern; do not adopt randomized noise seed, global RNG tile selection, monolithic generation or missing persistence. | MIT |
| https://github.com/luanti-org/luanti | e1def15f58944c3862d0fb419f93763549a300ad | src/mapgen/mapgen.cpp getBlockSeed/getBlockSeed2; src/emerge.cpp enqueueBlockEmergeEx/popBlockEmerge; servermap.cpp and database/database-sqlite3.cpp. Reference only until license-compatible integration reviewed. | LGPL-2.1-or-later for selected files |
| https://github.com/CleverRaven/Cataclysm-DDA | bcacb73eff8166202258e2ec3a6b2a2a446dbc0c | src/overmapbuffer.cpp get_existing/fix_mongroups; src/overmap.cpp; src/mongroup.h, doc/JSON/OVERMAP.md. Learn distinction between existing and generate-on-demand, group migration; do not replace individual Pokemon with newly sampled group members. Reference only. | CC BY-SA 3.0, LICENSE.txt |
| Local RimWorld study | retained local reference | WildAnimalSpawner.cs: weighted ecological capacity, infrequent spawn eligibility, no forced delete; TickList/ThingGrid/LongEventHandler. Architecture only. | proprietary; no verbatim code copy |

## Integration blockers verified in current production code
- Atlas.valid_id currently restricts x to 0..7 and y to 0..5; neighbor rejects outside. Atlas.tile old climate formula uses HEIGHT and preserves original 48 maps.
- Existing UID allocation uses modulo BLOCK_STRIDE=49 and blocks of 1,000,000; next_uid and snapshots require exact JSON-safe numeric IDs below 2^53. Cannot simply remove bounds or change WIDTH/HEIGHT. Preserve old origins/IDs and allocate new permanent namespace from a compatible versioned registry; avoid new duplicate owner or renaming migrants.
- Session.validate_envelope v1/v2 rejects dormant count >=48 and validates all maps on main thread. Must version/migrate in memory, preserve original journal and all visited maps; do not change official save until actual roundtrip acceptance.
- Session.next_remote scans all 48 coordinates, including never generated ones; cannot enumerate an infinite plane. Separate existing-region index and bounded frontier request admission; ungenerated terrain has no simulated individuals, discovered regions maintain authoritative clocks. Prioritize oldest debt with fair near/far tasks. No frozen remote worlds, fake time or invisible respawn.
- formal_ecology.gd atlas UI currently renders fixed grid. Reuse bounded viewport over sparse coordinates. Existing region worker and exact transfer receipt are the ownership mechanism, not a second simulation or save.
- New-area procedural noise must be world-coordinate continuous while original 48 maps keep their generation parameters. Actual hydrology/seam connectivity, ecology budgets and deterministic resource/animal identities need tests. Near simulation retains existing complete physics; far coarse event execution needs separate conservation and transition proofs.

## Acceptance before release
Negative/outside coordinates; same seed same map independent of discovery order; old v1/v2 identity and existing snapshots unchanged; unique births/migrations with return and reload; no premature allocation of arbitrary unvisited regions; bounded memory under repeated travel; preserved food/water and time accounting; real 3/5/10x results. No claim of completed infinite world or direct integration yet.
