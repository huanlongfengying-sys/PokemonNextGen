# Native batch follow-up, 2026-12-06

Status: implemented, exact isolated workload tests passed; default disabled because the full-scene tenfold-speed gate failed and paired end-to-end throughput was unchanged.

## Donors
- Directly vendored original `queelius/sparse_spatial_hash` header, commit `66b6ec70b4a4652dfef632f5631a32b36dd258be`, Boost Software License 1.0. Upstream and vendored SHA256 identical: F73F72E9F473224FF0247910322F3CD8CF18F7E64C6A2B14C17CC1B76A1A6F62. Actual native batch uses the donor's grid rebuild, candidate visitation and incremental update_one.
- Downloaded Box2D v2.4.1 (9ebbbcd960ad424e03e5de6e66a40764c16f51bc), Jolt v5.3.0 (0373ec0dd762e4bc2f6acdb08371ee84fa23c6db), Flecs v4.1.0 (9e06477db0fdf9317bf583ff4b1318622283165f), MIT. Reviewed dynamic tree proxy updates, Jolt batch registration, Flecs deferred mutations. These three are references, not linked dependencies.
- Donors retained in D:/PKSA-final/ecology_donors_20261203. No duplicate authoritative physics engine or entity registry.

## Implementation
Native DLL V3 compiled using local w64devkit GCC 16.2, C++20, -O3, -ffp-contract=off, with V2 retained. One native call processes up to 60 ordered proposals using physical and projected spatial indices and the existing narrow-phase collision/occlusion kernel. GDScript supplies proposals, and commits actual accepted position and energy. Cell transitions, arrivals, coarse swept reservations, special states, active battles/fields, and external task callbacks retain the original ordered path. No skipped ticks or frozen distant actors.

## Evidence
Logs .motion-unification/perf-batch-dec06/:
- batch-clean.log: 6965 randomized ordered collision comparisons, no mismatches. 191 admitted actual walking jobs, 60 fixed steps; 10008 proposals, 9898 accepted, 365 native calls. Snapshots identical at four checkpoints. 1074.641ms disabled vs 894.059ms enabled (16.8% less time). Earlier batch.log had a transient dependency compile diagnostic (combat cognition); clean rerun had no SCRIPT ERROR.
- pair-0.log: 296 population, peak 242 motors, 1333 admitted moves, 20.022632s, actual 2.397287x, min two-second 0.321473x, p95 46.546ms, debt 152.344s.
- pair-1.log: 296 population, peak 242 motors, 1332 admitted moves, 20.027603s, actual 2.396692x, min two-second 0.256443x, p95 45.121ms, debt 152.287s; 24478 proposals in 944 native calls, 22182 accepted.
- Paired relevant source hashes unchanged. Both full-scene gates failed; no measured overall acceleration. Keep default single-query path, opt in with native_batch_enabled=true. QA environment ECOLOGY_QA_BATCH=0/1 explicitly chooses path.

Remaining: full native multi-step motor integration and ordered event boundaries; avoid repeated script-side proposal preparation and per-actor publication; adopt incremental job/geometry data ownership without a second saved world. Must prove actual sustained 10x, not just isolated kernel throughput. Formal save untouched; no Git publication.
