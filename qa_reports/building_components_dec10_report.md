# Building components — 2026-12-10

Production root: D:\PKSA-final\PokemonNextGen. QA instantiates the formal scene with autosave disabled; no production save replacement.

## Implemented and tested
- 13 additional registered/craftable/placeable building types: window, column, fence gate, foundation, road, shelf, stove, sink, tank, pipe, drain, well, sign. Reuses the existing building/inventory/interaction architecture and local donor art.
- Hydraulic connectivity: cached cardinal connected components keyed by native geometry epoch; live conserved reservoir stock, no independent water clock. Removal invalidates connectivity. Wells debit existing spring stock, including the real spring at [40,16].
- Room light: opaque boundaries and covered room topology, bounded window daylight propagation, finite fuel light sources, native vision factor, visible revealed-roof shading. Window removal invalidates geometry.
- Actual right-click gate, storage, stove, sink and well interactions, paid craft, finite transfer, disconnect rejection and canonical regional restore.

## Evidence
- building_components_daylight_dec10.log: headless 87/87, exit 0.
- building_components_gpu_noon_dec10.log: real NVIDIA RTX 5060 Laptop GPU 88/88, exit 0; GPU roof shade response asserted. Noon is a temporary visual fixture, not ecology time advancement. Building and well screenshots inspected; original room screenshot framing was not adequate.
- building_components_gpu_final_dec10.log: repeated 88/88, exit 0, after QA-only camera bounds and zoom adjustment. Window/open and sealed noon images now inspected at center of view; sealed cell visibly darker. Camera settings and temporary time restored before final canonical restore.

## Outstanding scope
True raised floors, stairs, ladders, ramps, platforms, continuous physical pressure/flow are NOT implemented. Existing ground navigation/occupancy is 2D; existing vertical traversal is host-specific. Do not register cosmetic structures as completed movement features. No full-project performance or long-duration regression claim.
