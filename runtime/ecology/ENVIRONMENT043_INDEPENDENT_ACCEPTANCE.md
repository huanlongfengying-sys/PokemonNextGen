# ENVIRONMENT-043 independent acceptance

2026-12-04 20:17 MST. Verdict: FAIL visual/physical consistency, not release-ready. No runtime changes in this audit.

Actual current Godot 4.7.2 independent runs, isolated temporary user://nextgen_formal_qa_* saves: art 6/6, ENV042 edge 9/9, environment 24/24, real GPU main/cave 18/18, all exit0. Four freshly captured PNGs under .environment-043/audit/ forest, water, mountain, burrow reviewed visually. Fruit canopy readability and forest palette improved. Still mixed source pixel densities, sparse/repetitive ground, saturated water and abrupt banks, isolated door-like mountain portal without mountain context, rectangular corridor layout and repeating rock tiles; burrow panel overlaps existing HUD. These are visual acceptance observations, not engine crashes. Water-adjacent tree canopy projection is not evidence that its root is underwater.

New actual GPU adversarial harness tools/qa_environment043_visual_edges.gd, .environment-043/audit/visual_edges.log: 5/7, exit1.
- FAIL: 49 tested combinations of plant size/trampling/actor size and species permit hiding despite actor's measured body exceeding the entire actual rendered sprite bounding rectangle. Example CATERPIE body (33.6,30.4) versus grass sprite (32,48) at plant size1.5, trample0. Counts are test combinations, not 49 live animals. Root cause: fits_cover multiplies independent nominal dimensions by cover without matching configure_entity width/height clamps. Fix shared render/physical geometry and verify opacity rather than only bounding box; preserve collision and resource accounting.
- FAIL: in isolated fixture, changing actual mountain portal open=false and invoking existing entrance sync does not update existing sprite modulation. make_cave_entrances skips already-present IDs. Test demonstrates stale visual state when model flag changes, not a naturally observed closure. Fix existing sprite state, removal/relocation and portal refresh.
- PASS: four distinct actual rendered fruit stock textures, real forest and cave mouth loads, portal sprite exists.

Total independent checks 62/64. No latest multi-day rerun in this audit; earlier 2-day ENV043 evidence is historical. No official saves, runtime fixes, Git or public build changes. New QA/report only. No unrelated processes stopped.
