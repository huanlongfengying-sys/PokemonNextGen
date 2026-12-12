# FPS optimization pass — 2026-12-10

## Production changes
- `ecology_rain_impacts.gd`: use the existing shared MultiMesh impact renderer; sample every fourth landing, cap impact pool at 96 and spray pool at 192, water uses ripples, dry impacts emit 1/2 spray particles in rain/storm, mist sampled. Rain streak spawning and canonical weather/soil/biology unchanged.
- `caterpie_lab.gd`: reuse authoritative height grid, sparse edits and one projection transform in orbit reprojection; combine resource depth and pose passes using orbit_resource_depth; skip identical depth metadata writes.
- `ecology_orbit_mesh.gd`: skip unchanged camera pose; cliff visibility updates only on cardinal facing threshold changes.
- `ecology_habitat_owner.gd`: existing birth_stage state machine yields between social governance, strategic work, human settlement and final cleanup; preserves transaction ordering, budgets, and time.

## Evidence
- Rain before/after: `fps_rain_before_dec10.log`, `fps_rain_after_dec10.log`. Rain CPU 1.180/0.850 ms, storm 2.438/1.546 ms; spray 231.98/19.23 and 528.18/66.37; streaks 98.46/99.81 and 170.92/171.07. Identical canonical snapshot, clear weather cleanup passed. Images reviewed.
- Orbit: `fps_mesh_pose_after_dec10.log`, pose 10.496 -> 6.607 ms in 60-frame rotating fixture; 18,231 proxy mesh replacements remain. Actual continuous orbit 62/62, native movement 12/12, building orbit 34/34. See `fps_pose_qa_*.log`.
- Habitat: `fps_habitat_tail_before_dec10.log`, `fps_habitat_tail_after_dec10.log`. 48 biology steps, minute 360 -> 600, 201 group events, all 30 original identities retained, restored successfully. Exact canonical digest both runs: 8251d35445ddee8af67252aa42d19c485a8ebbc49f437fe37fb2da02cad54d1a. Tail work yields between stages. Timing is variable; peak tail stage 4845 -> 1516 us, largest remaining group slice 85175 us.
- Whole game repeat: `fps_research_dec10_baseline.log` vs `fps_research_after_dec10.log`, RTX 5060 Laptop, 1000x700, GL compatibility, initial 149 animals. Paused static 41.99 -> 42.64 FPS; paused rotating 22.05 -> 24.99 FPS, p95 64.073 -> 45.718 ms. Depth only 47.59 -> 49.15 FPS. Live requested 10x 29.86 -> 27.49 FPS; actual rate 4.759 -> 4.288x. Live regression, not passed. Short single samples subject to machine load.

## Unfinished
Depth mesh replacement, shader-side world projection, render batching, shadow sync/caching and 10x throughput are NOT complete. `orbit-low-angle-dec10` owns depth, shader, solar, heightfield, building orbit, region surface and formal ecology source files. Do not overwrite or remove its claims. Main renderer still 335 proxies / 334 casters and ~704 draw calls in static fixture. The final target of stable 60 FPS has not passed. No official journal or saves changed. No Git push.
