# Follow-up performance and acceptance, 2026-12-06

Status: functional optimizations retained; tenfold-speed requirement remains FAILED.

## Changes
- General static resource cell membership index, maintained on add/rebuild. Exact Manhattan-radius queries replace repeated per-kind region scans for surface clearance. No species-specific logic or additional resource ownership.
- Native stationary landing context reused within one read-only candidate search, invalidated after a movement attempt. Real solid terrain, body extent and projected occlusion remain authoritative.
- Active skill-clock queue includes all duel members, preserves newly paid cooldowns after settlement, falls back around external fields and rampage. No time skipped.
- Box2D v2.4.1 b2DynamicTree::MoveProxy (MIT) conservative fat-proxy technique adapted to existing physical/projected grid. Exact geometry remains in narrow phase; proxies updated if actual bounds escape or old proxy grows excessive. Native packed index reused while membership is unchanged.
- V4 native direct-array candidate compiled and tested. Random math comparisons and short snapshot comparisons passed, but GPU full-scene samples were substantially worse. Cause not isolated from runtime load; conservative decision: restore original V3 native source and extension config, exact hashes verified. Candidate source preserved in .motion-unification/perf-follow-dec06/motion_v4_candidate.cpp; candidate DLL not loaded by production. Prior V3 multi-proposal path remains opt-in.

## Evidence
All logs: .motion-unification/perf-follow-dec06/
- exact-final.log: 1024 terrain queries identical (184.488 vs 55.979 ms); 2072 landing queries identical (9578.266 vs 769.187 ms); 1440 actual fixed steps, 12 snapshot comparisons, peak 3 natural duels, identical state (3541.790 vs 3271.416 ms).
- high.log: real GPU formal scene, 296 individuals, peak 242 motors, 1558 admissions, 7 waves, actual 2.445468x, min window 0.420955x, p95 41.56 ms, debt 151.235s. Failed speed gate.
- natural.log: actual 4.074241x, 48.39 FPS, p95 47.079ms, debt 119.735s. Failed speed gate.
- v4-exact.log: 3870 ordered native math comparisons identical; terrain/landing/world snapshot tests passed. v4-high.log actual 0.803463x, v4-natural.log actual 1.588748x, source fingerprints unchanged. V4 was rejected for default deployment.
- First retained V3 rerun blocked by concurrent changes causing compile errors in ecology_skill_work.gd and ecology_entities.gd; subsequent check-only passed, no modification to those files by this attempt.
- retained-retry-exact.log: native math 3870, terrain 1024 (142.844 vs 37.703ms), landing 2072 (9204.694 vs 725.729ms); 1440 steps, 12 snapshots identical, peak 3 duels. 3415.646 vs 3315.208ms, 1441 fat proxy hits. Small whole-workload difference, no claim of large speedup.
- retained-retry-high.log: V3 after rollback, actual 0.807577x, 296 population, peak 240 motors, 640 admissions, 3 waves, p95 134.713ms, debt 180.724s; exit 1. V4 rollback did not restore earlier throughput. Current regression cause unresolved; cannot attribute it solely to V4 or certify the earlier 2.445x as current performance.

No formal save write; no Git publication. Full native motor integration remains incomplete. Do not lower the tenfold-speed or frame-time acceptance threshold.
