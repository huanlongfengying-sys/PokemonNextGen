Height terrain source material

- height_cliff.png: local Pokemon super-generation fan-game, Graphics/Tilesets/HS_0FarawayMountain.png, native orange rock face crop (32,80,32,16). No redrawing.
- height_waterfall.png: local Pokemon super-generation fan-game, Graphics/Autotiles/NH_Waterfall.png, untouched four-frame 128x32 original.
- Heightfield algorithm follows the deterministic sampled-height approach of the retained Godot Voxel source (generators/simple/voxel_generator_heightmap.cpp and existing Atlas noise). The Godot AStarGrid2D implementation is reused through the edge-cost hook.
- Local artwork rights for redistribution are not asserted.
- height_face_rock.png: local Pokemon Reborn Graphics/Tilesets/Aventurine.png, original opaque 32x32 crop (0,160); height_top_rock.png: Apophyll Cave.png, opaque 32x32 crop (96,192). Shallow grass risers reuse env3_ground.png. Repeated native face artwork and orthographic elevation exaggeration, no hand-drawn substitute. Godot 4.4 scene/2d/tile_map_layer.cpp subtracts texture_origin from its destination; the terrain projection uses that actual sign.
- Follow-up: native Aventurine.png top strip uses (0,192),(32,192),(32,224),(128,224); face strip uses (0,160),(32,160). All 32x32 opaque crops; source alternatives selected by cell, no new resource owners.
- 2026-12-11: height_face_rock.png extended with four original fully opaque 32x32 Apophyll Cave.png crops (128,288), (160,288), (192,0), (224,0); first tile remains the original Aventurine crop. Pixel-exact copy.
