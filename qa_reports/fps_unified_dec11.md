# Unified performance pass — 2026-12-11

## Implemented in production
- ecology_perception.gd: share channel/acuity/eye/range inputs per direct perception query; use occupied-bin traversal for sparse large queries with original row-major candidate order preserved. No persistent simulation cache.
- ecology_orbit_solar.gd: per-material light signature and changed-only caster parameters/mesh assignment. Preserve live shadow capture, solar/lunar and weather behavior.
- ecology_orbit_depth.gd: camera pose revision, shared changed-only material parameters, early hidden-root rejection before height/location lookups, stable mesh reuse with native vertex-region updates when small geometry has identical UV/color layout; full rebuild when layout changes. Retain authoritative CPU vertices for picking. This is buffer reuse, not completed GPU instancing/batching.

## Validation (Godot 4.7.2, RTX 5060 Laptop, OpenGL compatibility)
- qa_fps_sense_dec11: 30 actors, 1800 comparisons, zero mismatches, same snapshot; direct 184399 -> 122703 us, range 3702 -> 2340 us, grid 71798 -> 8447 us.
- qa_perception_dec08 16/16; qa_ecology_perception_dec10 32/32.
- qa_fps_solar_cache_dec11: 48 comparisons, 116988 -> 81970 us, no mismatches.
- qa_fps_depth_cache_dec11: 12 paired poses; 1472 -> 12 mesh replacements, cumulative 222802 -> 180141 us; zero native-buffer mismatches, sampled image delta 0, same snapshot.
- Final native regressions: building orbit 34/34; mouse orbit/cave 62/62; solar/moon 17/17. All exit 0.
- Final qa_fps_research_dec10: normal paused 90.34 FPS (p95 15.003 ms); rotate paused 47.01 FPS (p95 26.987 ms); isolated depth 89.54 FPS (p95 13.766 ms); actual live 10x requested 49.15 FPS (p95 40.604 ms), actual 6.213x over 6.002 s, actor count 149 at startup and 7 at live sample end, remote 0. Diagnostic no-shadow run is not a production change. Other workers/system load may affect comparisons.

## Remaining / acceptance
- Neither stable 60 FPS across camera movement/live play nor actual sustained 10x is established. Need dense 296+ active actors, visible neighboring regions, real travel/combat/weather/building and sustained 60-120 s samples with frame percentiles and simulated time vs wall time. No tick dropping or disabling effects to pass.
- Next unify render admission: authoritative chunk/index revisions, visible and shadow-influence lists, reuse existing terrain/neighbor data, texture-atlas/render-state/geometry batches with correct depth and alpha ordering. Retain shadow-only influences, avoid per-entity special cases.
- Simulation profiling in final 6 s: habitat_event 597757 us, motor_execution 600179 us; prioritize shared event deadlines, sparse candidate lists, batched/native movement primitives and independent simulation/render clocks. No state changes solely for benchmark.
- Tests use fresh isolated fixtures/formal scene, no official save edits, no git push. Exact file claims used to avoid concurrent core writers. Logs in qa_reports/fps_depth_*.log and earlier fps_sense/fps_solar logs.
