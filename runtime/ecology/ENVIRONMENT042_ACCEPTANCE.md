# ENVIRONMENT-042 repair and acceptance

2026-12-04 19:53 MST. Candidate-only.

Reproduced four defects in tools/qa_environment042_edges.gd (edges_before.log 4 failures):
- A tree's age threshold switched its geometry while occupied. Actual age continues to advance, but geometry_age is persisted and changes only on safe vacant growth; host and target motion jobs protect geometry as well.
- A growing flower changed the endpoint of an in-progress contact route. Daily flower size changes defer while a physical contact or journey references the flower, then resume once free.
- Depleted grass granted leisure hiding. Solo hide and hide-and-seek now check the existing real stock and cover; a running game cancels if a hider's site ceases to provide cover.
- Installed environment saves accepted overlapping resource records. Reject duplicate non-leaf/non-water occupied cells, invalid water mask coordinates and land resources rooted underwater.

New edge suite 9/9 including cancellation of active hide-and-seek. Existing environment 24/24, prior edges 9/9, hydrology 6/6, games 32/32, social 9/9, defense 21/21, canopy 8/8, food extremes 96/96, real GPU 18/18. 232 checks. Social test's obsolete schema-1 fixture tried to read removed health key and exited 0 despite script error; fixed fixture conversion using canonical Vitals.percent, no runtime health duplication. Original error log retained.

Third seed 20261206: both original and final source runs 7200 ecological minutes with continuous motion; final audit 8/8, five daily snapshot restores, zero severe deprivation, zero discrepancy for water and four plant stock types each tick. One observed death, actual predation by wild:caterpie:000013 at minute 1405; no forced protection or resurrection. 240 final assertions total. Logs .environment-042/edges_final.log, social_schema1.log, final_seed06.log and other named suite logs. Previous run seed06.log retained.

Visual review of actual forest/water GPU screenshots still finds mixed pixel precision and sparse vegetation; no new art deployed. Longer 30/60/90-day mixed-species trials and swimming, climbing rocks, multi-nest and generic material carrying remain open. No formal toggles, official saves, Git or public web changes. No unrelated running Godot process stopped.
