# Native motion follow-up, 2026-12-06

Status: implemented and tested, sustained tenfold speed still FAILED.

- Reused the existing native collision/projection kernel and ThingGrid rows. Added a read-only packed stationary-body index and a single native query for each ordered motion decision. The original swept reservation path remains authoritative whenever coarse segments exist. No persistent second world or species-specific branches.
- Built nextgen_ecology_motion_v2.dll with the existing local w64devkit g++ (`-O3 -std=c++17 -shared -static-libgcc -static-libstdc++ -ffp-contract=off`). The old DLL remains for recovery; extension config points to v2. No external compiler installed.
- Cached derived body volume, silhouette, core and inertia by their actual dependencies. Cached terrain cell membership only; actual solid health/stock/dimensions are read live. Removed redundant post-step grid update for continuing ground jobs.
- Added bounded occupancy-mask query for existing digger BFS. Range outside the query still participates in mutual projection coverage. Full-map route queries retain full masks.

## Evidence
`.motion-unification/perf-native-dec06/`:
- `native-kernel.log`: 8368 comparisons, zero mismatches, exit 0.
- `dry.log`: 32 ground + 16 air jobs, exact snapshot, exit 0.
- `index-final.log`: 32 bounded-mask comparisons identical; 394.813ms full, 293.751ms local. 191 admitted moves, 30 fixed steps, 5730 native queries, exact snapshot; 830.544ms disabled vs 622.992ms enabled.
- `high-final.log`: actual formal scene, autosave disabled, 296 population, 242 peak motors, 1333 admitted movements, six waves, 20.006966s wall, actual 2.399164x, minimum two-second rate 0.323383x, backlog 152.235567s, P95 46.726ms. Failed speed gate. Previous high workload was 2.023078x; approximately 18.6% higher, wall-time samples not a controlled benchmark.
- Intermediate `index-cache.log` had a concurrent region-atlas compile diagnostic; final index test ran without that error. Image-loading warnings in the formal scene remain. No claim that every possible movement or multi-day behavior has been proven.

Remaining: true multi-actor native integration and ordered commit across physical steps, including boundary/collision/arrival/event handling. Current implementation still makes one native call per eligible actor; fallback for coarse segments and other media remains. Do not claim 10x or change required physics steps, saved-world state, or activity semantics. No journal writes, no publication to Git.
