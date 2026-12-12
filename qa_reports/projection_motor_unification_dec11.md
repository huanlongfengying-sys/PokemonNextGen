# 2026-12-11 common projection, actor selection and native motor admission

Production changes: merge resource pose/visibility traversal into update_resource_scope; fresh actor candidates from the single visibility walk feed the same sync_actors method (including the readable scene subclass); reuse the single support height in project/body_elevation/set_physical_sample; reuse the native 3D point from actor synchronization; one camera rect per realtime actor pass; only calculate camera cells when the existing visibility cadence requires it. No visual radius, simulation cadence or clock rate changed. Explicit orbit_set_pose behavior retained (early no-op optimization discarded).

World changes: active_motor_ids is the same sorted selection for persistent queue admission, native span, combat merge and ordinary fallback. motion_barrier shares the five pre-existing nonlocal barriers; mixed_reconcile tests the unchanged barrier once instead of per parked actor. Avoid motor enumeration when the existing idle gate already proves no active motor. No new persistent index or manager.

Acceptance (real local Godot headless):
- projection_unified_dec11.log: 2400 ground/air samples across 4 poses, including pitch 0.12; zero differences, original height/air interpolations match, old sampling 73820us vs new 46597us (local microbenchmark, includes different metadata writes; no FPS claim). 16 actual scene visibility transitions match expected UID sets, snapshot equal. Exit 0.
- projection_resources_dec11.log: actual generated 7,5 map and embedded presentation, 12 angles, 14478 resources, 0 projection/scope errors, unchanged snapshot. Exit 0.
- projection_pool_dec11.log: original test failed 1/11 at out-of-range pooling. projection_pool_compare_dec11.log reproduced stale camera scroll in legacy and current paths; explicit camera scroll restores intended visible set. Existing pool fixture updated to force camera scroll after both manual teleports; assertions unchanged. projection_pool_scroll_dec11.log: 11/11, exit 0.
- motor_unified_deadline_dec11.log: 17/17, exact committed snapshots, restore, focus and cancellation; 12 actual motor jobs. Exit 0.
- motor_unified_mixed_dec11.log: 14/14, exact native/distant movement, paid swept motion and restore; 12 real jobs. Exit 0.
- Formal script and world script check-only passed.

Limitations: 100% GPU load and approximately 1-2.3 GB free RAM during work; no competing video service stopped. No current GPU pixel acceptance or sustained/dense/100-day run. Prior exclusive GPU batch owner changes still await full native GPU regression. Cave/bird fixtures not addressed. Native 2D visual adapter remains. No official save writes, no Git push.
