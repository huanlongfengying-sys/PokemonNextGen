# 2026-12-06 formal ecology performance pass

Scope: existing 384x288 formal scene, 296 founders; no saved-world changes, clock skipping, reduced collision accuracy, or new feature scope. Status: improved, tenfold-speed acceptance **FAILED**.

## Source reuse
- Local RimWorld architecture study: Verse ThingGrid register/deregister, TickList, existing path follower architecture. Independent adaptation, not verbatim proprietary code redistribution.
- Downloaded `https://github.com/queelius/sparse_spatial_hash` commit `66b6ec70b4a4652dfef632f5631a32b36dd258be` (Boost Software License 1.0), retained at `D:/PKSA-final/ecology_donors_20261203/perf-dec06-sparse-spatial`. Adapted the update-one/incremental bucket approach to the existing Godot spatial index; no claim that the donor C++ library was linked.
- Existing MeshLabDev/Grid-Tactics-Foundation MIT BFS adaptation: cursor-based queue, original adjacency order, no repeated front-removal or temporary mapped neighbors.

## Changes
- Scoped combat and movement grid reuse across fixed steps; update moved actors immediately. Invalidate on hit, settlement, geometry rebuild, group combat and detached/coherent/world fields as applicable. Rebuild at external/biology boundaries.
- Vector2i transient resource index and cached canopy topology; live geometry and resource stock remain authoritative.
- Cave entrance clearance uses the existing regional resource index; early distance rejection in mate/refuge selection and enemy perception; skip empty threat checks where no auditory or attack state exists.
- Opt-in phase and decision instrumentation; new in-memory exact comparison and real formal GPU workload test.

## Evidence
All logs: `.motion-unification/perf-dec06/`.
- `base-gpu.log`: 20.02s actual 1.6108x, debt 168.976s, p95 38.777ms.
- `optimized-gpu.log`: intermediate 3.1902x, debt 137.253s, p95 54.409ms.
- `final-gpu.log`: 20.02s actual 3.6078x, debt 129.1385s, min 2s rate 1.3909x, p95 49.859ms, 46.51 FPS. Failed required >=9.8x, min >=9.5x, p95 <=33.3ms.
- `exact.log`: 3 active duels, 120 fixed steps, disabled/enabled scoped grid and crown index snapshots identical; 2946.5ms vs 478.745ms. Not a whole-game speed ratio.
- `exact-regional.log`: 256 cave clearance queries identical, 3-duel 120-step snapshots identical, 1973.012ms vs 473.738ms (118 grid reuses), exit 0. Sampled equivalence, not exhaustive combat or long-run proof.
- `hot-grid6.log` vs `hot-grid7.log`: first ecology decision rodent/digger 1410.034ms vs 649.610ms; natural workload comparisons are wall-time samples, not controlled speedup proofs.
- `high-activity.log`: controlled legitimate movement admission, 296 actors, six waves, 1332 admitted moves, peak 242 active motors, actual 2.0231x, min 2s rate 0.2956x, p95 47.223ms, debt 159.689s. Failed speed gate. This stress run preceded final conservative group/field invalidation; final GPU and exact tests used final source. Not a natural behavioral coverage test.
- Profiling iteration `hot-grid5.log` had an inferred-type compile error, corrected before subsequent tests.

## Remaining blockers
High-activity per-body motor and collision dispatch, repeated projected occupancy masks and digging/search decisions; full native batch execution not implemented. Preserve physical contact, action ordering, real-time debt, native resource and damage receipts. Do not report completion until sustained actual tenfold speed passes under high activity, with snapshot/receipt comparisons. No Git publication; formal journal untouched.
