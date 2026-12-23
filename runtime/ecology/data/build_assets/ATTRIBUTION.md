Local source crops, not generated art:
- floor.png: 宝可梦超世代/Graphics/Tilesets/HS_Interior general.png, (0,1920,32,32)
- wall.png: 宝可梦超世代/Graphics/Tilesets/FA_Interior general.png, (192,128,32,64)
- door_closed.png / door_open.png: 宝可梦超世代/Graphics/Characters/FA_doors1.png, (64,0,32,32) / (64,96,32,32)
- tent.png: 宝可梦超世代/Graphics/Characters/HS_0000Tent.png, (0,0,96,96)
- roof.png: 宝可梦超世代/Graphics/Tilesets/FA_Outside.png, (64,6176,32,32)
- bed.png: 宝可梦超世代/Graphics/Tilesets/FA_Interior general.png, (24,4828,48,68)
- chair.png: same, (128,5152,32,32)
- table.png: same, (192,6784,64,64)
- cabinet.png: same, (0,4500,64,64)
- barrel.png: existing objects.png (0,48,16,16), same CC BY 3.0 attribution below.
- lamp.png: existing Lamp_Stand_A_1.png from Reactorcore Art, "Lamps Lights n Torches", CC0 1.0, https://opengameart.org/content/lamps-lights-n-torches . Light on/off uses Godot lighting and sprite modulation.
- smelter.png, smelter_on*.png, anvil.png, charcoal.png: "[LPC] Blacksmith Workshop" by bluecarrot16, CC BY 3.0+ (also OGA-BY 3.0 / GPL 2.0+), https://opengameart.org/content/lpc-blacksmith . Crops from blacksmith-smelter.png; rendered at native game scale. https://creativecommons.org/licenses/by/3.0/
- compost_bin.png: local 宝可梦超世代/Graphics/Tilesets/PA_Interior Granja.png (192,96,64,32).
- refined_metal.png: "[LPC] Ore and Forge" by bluecarrot16, commissioned by Pierre Vigier (pvigier), CC BY 3.0+, https://opengameart.org/content/lpc-ore-and-forge ; ore.png (32,352,32,32).
- bench.png, chest.png, fire_off.png, fire_on*.png: crops of already installed objects.png, "Objects for 16x16 tilesets" by MrBeast (Beast), commissioned by OpenGameArt.org, CC BY 3.0. https://opengameart.org/content/objects-for-16x16-tilesets . https://creativecommons.org/licenses/by/3.0/

The fan-game donor tiles are reused locally; this file does not assert redistribution rights for them. All changes consist of extracting existing frames and scaling them in Godot.

- fence.png: local 宝可梦超世代/Graphics/Characters/IN_object_fence.png, alpha-bounds crop (44,90,42,36); original metal barrier art, no redraw.

- bridge.png: local PKSA original Graphics/Characters/RB_bridgetiles.png, crop (32,96,64,64); scaled by Godot, no redraw.

## 2026-12-10 generic building components
- window.png: local donor FA_Interior general.png (32,384,32,64); crop only.
- column.png: local donor FA_Interior general.png (96,0,32,64); crop only.
- foundation.png: local donor FA_Outside.png (32,1312,32,32); crop only.
- road.png: local donor FA_Outside.png (32,1088,32,32); crop only.
- shelf.png: local donor FA_Interior general.png (96,4480,64,80); crop only.
- stove.png: local donor FA_Interior general.png (160,4736,32,48); crop only.
- sink.png: local donor FA_Interior general.png (32,4736,64,64); crop only.
- tank.png: local donor FA_Outside.png (0,4608,32,48); crop only.
- pipe.png: local donor FA_Factory interior.png (160,192,32,32); crop only.
- drain.png: local donor FA_Outside.png (192,1376,32,32); crop only.
- well.png: local donor FA_Outside.png (160,4480,96,96); crop only.
- sign.png: local donor FA_Outside.png (0,4192,64,64); crop only.
- Fence gate uses existing original door frames at reduced scale. Architectural reference: Cataclysm-DDA capability flags, Godot tile placement; no third-party code copied without license verification.

## 2026-12-10 elevated traversal
- stairs.png: local donor FA_Outside.png (32,3072,64,64).
- ladder.png: local donor FA_Outside.png (192,2464,32,64).
- ramp.png: local donor FA_Outside.png (0,4800,160,64), bridge entrance reused as ramp art.
- platform.png: local donor FA_Outside.png (0,4928,96,128), raised wooden platform.
- All four are original source crops only. Vertical travel reuses the native terrain motor and its swept collision/save validation.

## 2026-12-10 facilities and electricity
- Local donor FA_Outside.png: planter.png (160,4384,96,32), reserved source crop.
- Local donor FA_Interior general.png: notice_board.png (192,512,64,32); mirror.png (192,6720,64,64).
- Local donor FA_Factory interior.png: press.png (0,608,64,96); mill.png (96,608,64,96); kiln.png (160,576,96,128); mixer.png (32,800,32,64); conveyor.png (128,832,64,64).
- Same factory sheet: generator.png (0,624,64,80); battery.png (192,704,32,64); switch.png (0,736,32,48); cooler.png (224,736,32,64); sensor.png (64,736,32,48); heater.png (96,736,32,96).
- Existing source crops reused for wire (pipe), actuator (switch), motor (mill), fan (mixer), drying rack (shelf), drinking trough (sink), feeding trough (barrel), irrigation (pipe), sprinkler (drain), cutting table (table), loom (bench), pump (generator). No redraw; these are deliberately shared generic art until dedicated donor assets are selected.
- All new PNGs are local donor crops, not new generated artwork; no claim of third-party redistribution rights.

## 2026-12-10 transmission art
- pulley.png: "[LPC] Mine", crane-top.png crop (222,158,208,150); shaft.png: crane-body.png crop (32,230,32,27). Original pixels cropped, runtime scaled; CC BY 4.0. Authors bluecarrot16, Lanea Zimmerman (Sharm), Ivan Voirol; source https://opengameart.org/content/lpc-mine ; license https://creativecommons.org/licenses/by/4.0/ .
- Based on LPC Base Assets by Lanea Zimmerman (CC BY 3.0+), LPC Weapons by Reemax (CC BY 4.0 among alternatives), Slates by Ivan Voirol (CC BY 4.0). Original credits and source ZIP retained in qa_reports/lpc-mine-donor-dec10/.

## 2026-12-10 remaining facilities
- Planter uses the reserved local planter crop. Remaining entries share already attributed local crops: railing/fence, hatch/door frames, cellar/stairs, drawbridge/bridge and fence, retaining wall/wall, sluice/door frames, awning/roof, vent/window, chimney/column, bath and toilet/sink, clothes rack/shelf, trash bin/barrel, fridge/cooler, shed/tent, nest box/cabinet, perch/platform, climb frame/ladder, hive box/chest, fermenter/barrel, filter/pipe. These are functional shared sprites, not unique final artwork for each facility.

## 2026-12-10 dedicated local component crops
- training_target.png: local donor Graphics/Characters/RB_hit_targetA.png (0,0,32,32), original hit target frame.
- mobile_carrier.png: local donor Graphics/Characters/RB_minecart1.png (0,62,50,62), original side-facing empty cart frame.
- mat.png: local donor Graphics/Tilesets/FA_Gyms interior.png (166,2039,84,53), original purple floor mat. All three crops were visually inspected, no redraw or redistribution-right claim.
- guide_rail_h.png / guide_rail_v.png: local donor Graphics/Characters/RB_glassrails.png (32,20,32,52) / (32,96,32,96), original horizontal and vertical rail frames.
- valve_off.png / valve_on.png: local donor Graphics/Characters/NH_object_lever.png (0,16,32,32) / (0,86,32,32), original red/green lever frames as valve control indicators. Original crops visually inspected; no redistribution-right claim.

## 2026-12-10 additional primitives (local-only)
- wind_rotor.png: original IN_Windmill.png frame (0,32,96,96).
- pressure_plate.png: original HS_0000wallbutton.png frame (0,0,16,16), shared pressure control indicator.
- solar_panel.png: temporary shared foundation crop; dedicated solar art still pending.
- Remaining declarations reuse existing attributed sprites and item icons; no redraw.
Solar panel replacement: Pixor / Frakassets, CC0, https://pixor.art/library/scifi/sci-solar-panel/ ; source sheet SHA256 41E7167DD47A543FA507786FF1B6E31B07EE266F2ABFF4757475DCD7637A5C0A ; second 64px original frame, crop only.

- se_building_alarm.ogg: local original Audio/SE/HS_buzzer.ogg, copied without modification. Local-only donor, no redistribution-right claim.
 
## 2026-12-13 material and technology sources
- stone_floor, steel_floor, glass_floor, stone_wall, brick_wall, steel_wall, glass_wall: direct (64,64,64,64) crops from the corresponding Stone 1, Metal 1, Glass 1 and Brick 1 tile sheets in "Top Down Dungeon Pack" (Screaming Brain Studios), CC0, https://opengameart.org/content/top-down-dungeon-pack . Download: https://opengameart.org/sites/default/files/sbs_-_top_down_dungeon_pack_0.zip
- brick_floor: same CC0 brick texture reused for the paved floor.
- pokemon_healer, pokemon_pc: local donor Graphics/Tilesets/FA_Poke Centre interior.png (160,768,64,64), (224,176,32,64).
- pokemon_incubator: local donor Graphics/Characters/HS_0000Healing.png (0,0,38,64); existing machine sprite repurposed, no redraw.

## Material expansion 2026-12-13
- brick_floor.png replaced by independent crop (64,64,64,64) from Wall - Brick 2 64x64.png in the same CC0 Top Down Dungeon Pack (Screaming Brain Studios, source above). Brick wall keeps the Brick 1 crop.
- Files ending __wood, __stone, __brick, __steel, __glass are palette transformations of the corresponding existing attributed base sprite; alpha and existing silhouette are retained. No manually drawn sprites. Bed fabrics and window panes retain the original colors where possible.
- tm_writer.png: original Graphics/Characters/HS_0000computer.png frame (32,0,32,48), local donor; no redraw.
- radio_terminal.png: local donor HS_0000computer.png (0,0,32,48); teleport_pad.png: IN_teleporter.png (0,0,32,32). Ball press and laboratory reuse attributed press and training_target sprites.
- tech_portal0..2, tech_pc0..2, tech_heal0..2: original donor character sheet frames XZ_teleport.png, HS_0000computer.png, HS_0000Healing.png. Operation receipts trigger short visible-only frame animations; press reuses its existing sprite and actual output icon.


Kanto urban finishes: original local donor Graphics/Tilesets/FA_Outside.png, 32x32 direct crops. city_roof_green (32,5632), slate (32,5776), violet (128,5888), aqua (64,6016), gold (64,6176), red (64,6336), blue (192,6336), jade (192,6592); city_window_blue (32,6400), gold (96,5696), white (32,6240); city_medical_sign (32,5664). No generated replacement artwork.

Kanto landscaping: city_streetlamp = DMResidence_DistrictLamp.png frame (0,0,32,96); city_garden_bench = DMResidence_DistrictBench.png (0,0,64,32); city_flowerbed = DMResidence_DistrictPlanter.png (0,0,64,32); city_memorial = NH_Object_Statue.png (0,0,32,48). All from local older game Graphics/Characters, no generated art.

city_fountain and city_fountain_still: PA_Fuente Agua 2.png, frames at x=144 and x=0, y=0, 144x144. city_fountain_dry: same source first frame, blue water hues desaturated for empty basin state. Local donor, no hand-drawn assets.

city_fountain_frames: same original PA_Fuente Agua 2.png, complete first 576x144 four-frame strip, used only when powered and visible.

Facade fixtures: city_entry_lamp from DMResidence_lamp.png (0,0,32,32), city_port_beacon from XZ_ledlight.png (0,0,32,32). city_window_*_lit are color transforms of the existing donor window crops; original geometry and non-glass pixels preserved.
