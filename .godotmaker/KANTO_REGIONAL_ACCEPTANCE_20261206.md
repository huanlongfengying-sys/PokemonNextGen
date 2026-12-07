# Kanto regional ecology acceptance, 2026-12-06
- 48 deterministic regional descriptors; anchor 3,3 retains 384x288 legacy ecology, other regions 192x144.
- Final five-biome generation/restore QA: .codex-maker/regional_generation_final2.engine.log, 303 checks, zero failures.
- Formal scene GPU traversal/catch-up/return/JSON restore: .codex-maker/regional_travel_gpu_5.engine.log, 29 checks, zero failures. Traversal sample is anchor 3,3 to lowland 4,3 and return. Test positions player near boundary then uses actual steps.
- Legacy slots read-only restoration: .codex-maker/regional_formal_restore.engine.log, 2/2, journal unchanged.
- Ctrl+M atlas, physical boundary transitions. No city/route restoration. Existing canonical journal only. No asset generation.
- Limits: unvisited regions generated upon entry; dormant regions exact catch-up upon return, not concurrent simulation. Cross-region migration absent. Nonempty trainer state blocks transition to protect custody. Five biome samples, not all 48 local maps; initial resource supply not long-term food-web equilibrium. No ocean or canonical Kanto geographic reconstruction. Long absence catch-up performance not established.
