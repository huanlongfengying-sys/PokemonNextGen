# RimWorld 1.7 architecture-based performance migration (2026-12-06)
Status: researched from local installed-game decompilation; plan only, no production-code changes in this study. Do not redistribute decompiled code or assets. Implement original compatible equivalents and reuse suitably licensed existing donors where appropriate.

## Evidence
Local reference: D:/PKSA-final/RimWorld_architecture_study_20261203/reference/Assembly-CSharp.
- Verse/TickList.cs: identity buckets, normal/rare/long = 1/250/2000, deferred register/deregister, only due bucket ticked.
- Verse/Thing.cs: variable TickInterval(delta), update rate bounded by min/max.
- RimWorld/Pawn_NeedsTracker.cs: IsHashIntervalTick(150, delta).
- Verse/AI/Pawn_JobTracker.cs: current driver ticks, interval checks and new job when no current job/expiry.
- Verse/AI/Pawn_PathFollower.cs: curPath, ConsumeNextNode, NeedNewPath with 30-tick hash checks, next cells inspection, request on invalidation.
- Verse/ThingGrid.cs: cell-indexed lists, explicit register/deregister.
- Verse/GenClosest.cs: local reachable region BFS first, optional global fallback via ListerThings.
- Verse/PathFinder.cs: queued PathRequests, NativeArray persistent scratch, per-grid request cache, scheduled batched jobs and reuse of outputs.
- Current NextGen already streams visual sections; no need to rebuild renderer from scratch. Current bottleneck is simulation.

## Actual cost and acceptance target
Prior formal test: 47 simultaneous ground/air movers, 60 steps = 330.72ms, or 5.512ms/step. Target x10 at 60Hz requires 600 steps/wall-second, <=1.667ms/step even ignoring other work; 60FPS with current 12ms/frame simulation budget gives <=1.2ms/step including biology. Aim <=0.8ms/step in heavy mixed motion to leave room for biology. Not a measured achievable result. Long-run 78 natural simultaneous movers previously slowed to x2.67.

## Migration sequence
1. Job/pather persistence: extend existing rt_walk/rt_space journey, keep full legal path plus cursor and target revision, don't create a second task owner. Consume next cell; invalidate on target move, terrain change, actual blocked edge, critical need, combat/defense. Keep physical sweep validation and resource debit. Cache is derived; restore rebuilds from authoritative state. Measure full A* calls per 100 completed cells.
2. ThingGrid/ListerThings equivalent: incremental per-cell and per-kind/chunk indexes, including physical/projected body bounds, resources, shores, moving leaves, birth/death, cave enter/exit, transform and terrain mutations. Local candidate query; exact existing collision and occlusion tests. Do not rebuild whole mask for every actor when local query suffices. Ground path must preserve safe detours; don't clip obstacles and permit unsafe paths. Differential tests against exhaustive query, including movement/crowd/attachment/restore and tie ordering.
3. TickList equivalent: active motor and skill/cooldown queues with registration at job start/end, no global scan each 60Hz step. Split biological decision scheduling by UID/next-due, retain elapsed physiological accounting and priority interrupts. Stagger hour-level independent resource maintenance without changing stock conservation or clock semantics. Existing five-minute atomic order is a constraint: verify effects of deliberate scheduling change, not claim snapshot equality when semantics differ. Continue exact physical 60Hz for live combat and actual movement. No camera-based deletion, teleport, skipped admitted time or phantom completion.
4. If profiling still fails: native batched pure geometry/path kernels (packed numeric arrays, reusable buffers, Godot WorkerThreadPool or GDExtension C++); authoritative world and mutation/ledger remain single owner, worker input immutable, validate revisions and commit in deterministic order. Local stock Godot executable appears non-Mono; dotnet --list-sdks empty; no cl/g++/cmake/scons on PATH. Verify actual toolchain or use existing engine-native AStarGrid2D; don't promise an unbuilt DLL. Existing local beehave/limboai can inform task scheduling but do not replace the physics owner.
5. Acceptance: compare repeated deterministic mixed motion and obstacle scenarios, natural 296 founders >=3 days, all natural leisure completions, actual 60Hz live GPU x10 (including peak 78+ movers, debt, p95/p99 and save overhead), resource balances, valid restore, no altered official save during QA. Extend current .godotmaker/JOINT_ACCEPTANCE_20261206.md gates. Measure before and after at each stage; report blocked if any criterion fails.