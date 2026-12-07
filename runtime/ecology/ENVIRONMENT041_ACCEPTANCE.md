# ENVIRONMENT-041 independent repair and acceptance

2026-12-04 19:44 MST. Scope: environment candidate, not formal release.

## Reproduced failures and fixes

- Original partial state without installation marker and one tree environment accepted. Now rejects partially stripped installed saves while genuine old snapshot migration and reload pass.
- Segmented climbing check: 430 traversable branch corridors, nine false-positive approach cells (straight-line query did not match actual motor). Shared branch_corridor now uses actual motor route for candidate larvae; ascent, descent and canopy selection share it. Same test: 430 valid routes, zero false-positive/false-negative approach cells.
- Lost grass cover previously retained refuge claim. Now releases invalid grass/shrub/canopy claims and cancels obsolete navigation through existing motor.
- Isolated actual hourly plant/water simulation: original 30 days lost 27/29 trees, 46/49 flowers, 52/58 grass, 55/58 shrubs and failed reload. The old replenishment (20/day) was less than 24-48/day evaporation. Daily bounded deterministic precipitation pulse (36-60 soil units, clipped to storage), faster sand drainage, actual finite watershed absorption, evaporation and source counters. Normal wet-forest fixture 30 days zero dead plants and reload passes; dry nutrient-depleted tree still dies, remaining stock is accounted and cannot revive. This is a simple climate model, not a finished visual weather system. Death-related grass/flower/shrub stock losses have separate counters. Roots underwater are rejected.

## Actual engine evidence

All logs under .environment-041. Preserve baseline3.log, seed05_2d.log, edges_before2.log and hydrology_before.log. Those first physical runs had no severe hunger/thirst but one larval death each; exact cause not printed by the old harness, not retroactively inferred.

Final same code: qa_environment041_hydrology 6/6, edges 9/9, environment039 adversarial 6/6, environment039 24/24, defense 21/21, canopy 8/8, realtime tackle 43/43, food extremes 96/96, cave combat 13/13, rodent family 16/16, cave food visual 14/14, real GPU 18/18 = 274 assertions. 
New natural audit seed20261204 physical 4320min (3 days) 6/6; seed20261205 physical 2880min (2 days) 5/5. 1440 five-minute scheduler ticks total; water (including carried stores and losses) and tree, flower, grass, shrub stocks reconciled each tick; zero discrepancy, zero severe hunger/thirst, zero observed deaths, five daily full restores. All exit0. 285 assertions including natural checks. Death cause audit has no positive death sample in final two runs, so not evidence that every future death is explained. Predator behavior not disabled by tests or repair.

## Remaining

Long-term full mixed-species 30/60/90 days not yet demonstrated; 30-day result is isolated plant climate, not full world. No completed swimming/current locomotion, multi-nest, rock climbing, general material transport or forest art density pass. Candidate-only: no formal save, default switch, Git or web deployment changes. Other concurrent group's qa_cave033 process not touched. Existing sourced art/code provenance retained; no new art or external dependency needed for this bugfix.
