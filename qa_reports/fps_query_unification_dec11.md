# Query unification / live acceptance — 2026-12-11 16:54

Production changes: query-local cell blocker/crown geometry reuse, shared height grid sampler, per-frame height reference and lazy published actor anchor fallback in orbit depth, cave actor membership set. No persistent query cache, precision reduction or official save changes.

- Ray equivalence 8,800/8,800, same snapshots; first 4598367 -> 3294705 us; final 4491944 -> 1703374 us. Logs fps_ray_dec11.log and fps_ray_height_dec11.log.
- Perception 16/16, combat perception 32/32, heightfield/platform 10/10; 12,000 height and 3,000 swept samples exact. See fps_ray_regression logs.
- Real GPU paired depth submission 12 views: 306162 -> 201186 us, zero geometry mismatches, pixel sample mismatch fraction 0.0000173611, same snapshot. fps_depth_query_final_dec11.log. Initial harness inference and orbit activation failures corrected before successful run.
- Corrected diagnostic speed unit: fixed simulation tick delta * Motor.DT / wall elapsed. Old 6.23435966 ecological minutes/wall second corresponds to 9.97497546x. Production UI was already correct. This short run is not sustained acceptance.
- Sustained real GPU 60s, sequential 30s static + 30s rotating at requested 10x: static 48.83 FPS, p95 41.32ms, actual 9.593x, min 2s 4.246x, debt 12.024s; rotating 17.12 FPS, p95 98.468ms, actual 4.063x, min 2s 0x, debt 189.907s. Population 149 -> 192 -> 198. Gate FAIL (harness exit 1). Workload evolves between phases; do not interpret as isolated camera-only A/B.
- Major sampled stage costs: static habitat_event 3.386s, motor_execution 2.891s; rotating motor_execution 2.392s, bio_14 1.927s (includes actor decision), decision_defense 0.840s (nested). Do not sum nested timings.
- Dense 296+ and 100-day acceptance not run; no cold-streaming gate rerun. Production source hashes unchanged during final run; scoped git diff --check clean. No git push or official save edits.
