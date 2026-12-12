# 2026-12-11 exclusive native atlas submission / common cohort policy

Purpose: remove redundant production GPU owners and duplicate timing/policy paths, not add another optimization layer.

Production changes:
- ecology_orbit_depth.gd: classify opaque physical billboards before acquiring a GPU owner. Direct atlas rows store only pick geometry and shared instance parameters; no individual MeshInstance3D, mesh, or ShaderMaterial. Transparent, additive, animated/deformed sources retain original individual owner. Switching mode frees previous owner. CPU picking reads identical geometry/atlas data.
- ecology_orbit_batch.gd: one MultiMesh per identical atlas/UV/tint/bias group including singleton. Main and shadow share the instance buffer. Removed the old eligibility recheck, duplicate hidden proxy layer toggling, second per-row visibility loop. Solar skips direct records, hides/removes retired casters immediately.
- caterpie_world.gd: shared configure_cohort_policy used by active and detached regions; preserve actual camera/cave/travel options, set archive mode before focus; skip empty legacy cohort clock and clear stale focus token. Six existing fixed-step span branches use one cooldown debit/prune operation, retaining actual physics timing.
- No simulation rates, material quality, actor cap, or official save changed. Reference paths retained for isolated QA and non-batchable rendering; no parallel hidden individual meshes for direct rows.

Acceptance:
- qa_direct_batch_owner_dec11.gd headless isolated production-method fixture 33/33, exit 0: 24 atlas entities in one group, no duplicate node/material/caster, shared camera/shadow buffer, 96 corner comparisons zero errors, reference CPU record equality, transparency/additive transitions, singleton and empty-group cleanup. Headless is NOT GPU pixel acceptance.
- qa_unified_cohort_policy_dec11.gd 28/28, exit 0: shared policy keys, camera/cave/travel and reference switches; 96 actor clock records across 7 elapsed spans match original debit and active queue exactly.
- qa_fps_habitat_tail_dec10.gd actual generated region, four ecological hours, exit 0: 201 events, digest 8251d35445ddee8af67252aa42d19c485a8ebbc49f437fe37fb2da02cad54d1a unchanged, restore and identity retention true. Habitat event 1603931 us (previous 1680291 us; uncontrolled machine load, no causal speed claim).
- qa_habitat_local_barrier_dec11.gd 12/12, exit 0: actual paid stationary field and ownership transitions.
- Formal script compile check 0. Existing paired GPU regression extended to require zero duplicate per-entity GPU owners; not executed this round.

Limitations: machine had approximately 1-2 GB free physical memory, video generation server wgp.py in use; NVIDIA GPU utilization 100%. No full GPU, sustained 60 FPS/10x, dense 296+, 100-day, cave/bird or full regression executed. Prior GPU result must not be represented as current direct-owner acceptance. No foreign process stopped. No Git push. Existing source 2D animation adapter, terrain/complex individual shadow passes and legacy reference scheduling remain; not a completed native-world renderer rewrite.

Logs: direct_batch_owner_dec11.log, unified_cohort_policy_dec11.log, simplify_habitat_tail_dec11.log, simplify_local_barrier_dec11.log.
