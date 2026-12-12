# 2026-12-11 common motor admission, visibility transform, live ledger topology

Production changes:
- ecology_motor.gd job_cadence owns admission and deadline calculation; returns 0 for native cadence. Existing arrival and coarse cadence rules retained. Avoid duplicate arrival eligibility check. caterpie_world.gd mixed_park consumes same result, merges and sorts only if due IDs are actually present; otherwise consumes the already unique sorted native motor list. Skip empty cave/clock checks.
- caterpie_lab.gd resource scope uses one inverse transform for the complete existing pass, avoids foot lookup for ordinary resources, reuses current region and facing for cave entrances. ecology_visual_scope.gd same sprite_rect supports the passed transform; no persistent cache or visibility radius change.
- ecology_snapshot_cohorts.gd live ledger borrows existing native solid candidate and crown topology queries when geometry_owner exists, filters current solid status so stock/health changes remain effective. Detached snapshots retain original independent geometry path. No second cache.

Actual Godot 4.7.2 headless validation:
- motor_pass_deadline_dec11.log: 17/17, 12 real jobs, old nonpersistent path 3.69ms, persistent 1.21ms, snapshot equality, focus, cancellation, save and restore. Not an isolated pre/post benchmark.
- motor_pass_arrival_dec11.log: 9/9, exact 55-step deadline, energy 90 to 89.918093, one paid arrival and no premature movement.
- motor_pass_mixed_dec11.log: 14/14, 12 jobs, native/far state identical, actual old path 37.371ms vs mixed 31.032ms, 370 skipped waiting visits; not an isolated pre/post benchmark.
- scope_pass_dec11.log: 14478 resource samples across 12 poses, zero projection/scope mismatches, zero visibility changes on repeated pass, snapshot unchanged. Local previous-rule query 41680us vs shared transform 25114us.
- ledger_solid_dec11.log: 4000 paired real map queries, zero differences, live health change and add/remove invalidation passed, original snapshot unchanged during queries. Previous scan 58231us vs shared query 18321us (warm repeated rects, not FPS).
- ledger_solid_habitat_tail_dec11.log: four native biological hours, 201 events, 30 founders retained, canonical restore true, digest identical to preceding regression 8251d35445ddee8af67252aa42d19c485a8ebbc49f437fe37fb2da02cad54d1a. Habitat CPU 1565890us vs previous 1680ms, total 2786339us, prior 3056ms; slice peak 72233us. No causal attribution beyond identical snapshot workload.
- Formal and world scripts compile, scoped diff check clean.

Limits: GPU 100% occupied by other workload, free RAM 2251128 KiB below agreed 2.5 GiB safety gate. No fresh GPU sustained/dense test, no 100-day run, cave/bird remaining fixtures not repaired. Latest known sustained results are prior turn and precede final clock correction. No population limit changes, cadence reduction, save writes or Git push. No background task left running.
