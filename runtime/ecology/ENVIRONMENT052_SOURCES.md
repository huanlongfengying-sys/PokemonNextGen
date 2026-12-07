# ENVIRONMENT052 source intake

Direct or adapted runtime ports:
- MeshLabDev/Grid-Tactics-Foundation, MIT: tactics_grid.gd get_reachable_cells -> ecology_local_reach.gd. Calls: habitat forage/shelter targets, material search, motor terrain_shortcut.
- elliotfontaine/untitled-farming-sim, MIT: world/world.gd _compute_growth nutrient factor -> ecology_plant_growth.gd; ecology_entities growth_rate and grow. Uses existing fertility and provisional consumption=20. Does not import temperature model.
- openclawaimac/godot-survival-core-lite, MIT: Inventory.add capacity/accepted quantity semantics -> ecology_material_transport.gd pickup_for_home and surface_tick. Existing packet and storage ledger; no automatic ore respawn.
- cluttered-code/godot-health-hitbox-hurtbox, MIT: health.gd _damage -> ecology_resource_wear.gd, ecology_entities gnaw work. Float health retained, physical contact/occupancy gates retained or strengthened.
- Previous ENV051: Zylann/fluid2d_demo MIT deferred neighbor transfer -> ecology_spring_soil.gd (existing finite water and soil). Not a visible flowing stream.

Candidate-only: Dennish90/EcosystemSim and nova-denton-parry/farmsim-godot GPLv3; plasticlife-art/animals, FridolinErnst/simulation-ecosystem, mujtaba-io/godot-2d-platformer-climbing code license not established. No copying. Rope 3D solver, Comedot platformer controller, destruction-core separate cell grid not integrated because incompatible state/movement ownership. Other candidates not integrated. Existing local Beehave and MonsterLab also inspected, no independent brain/clock added.

Candidate checkout commit records:
cluttered-code/godot-health-hitbox-hurtbox | c9d21850e6fa60a67f6a3ff0dac889bf803d06ad
Dennish90/EcosystemSim | 07030b2a21008d6564f35fb10eb86b18bb9d8744
elliotfontaine/untitled-farming-sim | c509cab1614eab245e5bc7a4c27034cfa318f7e8
FridolinErnst/simulation-ecosystem | da825161e5e3c6de15ffd9fa78de3e7bf63f780d
grgy078033/godot-simulation-plugins | db6544be1dc388d2e29bdb725993e1b2dbf05b16
InvadingOctopus/comedot | 5a6cfce61eca87436b4ebcd635da6a86d228175e
jkeywo/the-usual-godot | 64752c7efda1df1f0a2c4dcbcdc849a479f65ac0
MeshLabDev/Grid-Tactics-Foundation | 2c5c8f667eae3ff00db6dbfb0575cf0b597256c7
mujtaba-io/godot-2d-platformer-climbing | a851017cf5172bf4bd2cbf96b2aaa5da4b07802a
nova-denton-parry/farmsim-godot | 854612c2fe4fac732dd578e50278248cece21cdd
openclawaimac/godot-destruction-core-lite | cdb58c26d4d7ae91d0bff441ce9a51145794c5b3
openclawaimac/godot-survival-core-lite | c4dc0238ef80bfe2efc68b9e992bb00da57ddc0b
plasticlife-art/animals | d58cf4d42f3a8fddf6f309162a7a086dcbc6af2e
sanyabeast/verlet_rope_4_gd | a2afebec37566626a995a27003b5b0387b25355c
