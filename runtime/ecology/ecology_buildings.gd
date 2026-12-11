extends RefCounted
## Constructed objects use the existing regional resource ledger. No extra clock.
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const Dynamics=preload("res://runtime/ecology/ecology_body_dynamics.gd")
const Equipment=preload("res://runtime/ecology/ecology_player_equipment.gd")
const ART="res://runtime/ecology/data/build_assets/"
const TYPES={
	"ECO_BUILD_PONTOON":{"name":"浮筒","art":"bridge","salvage":"ECO_PLANK","layer":1,"solid":false,"water_cross":true,"floating_support":true,"hp":120,"size":Vector2(32,32)},
	"ECO_BUILD_BUFFER":{"name":"缓冲器","art":"shaft","salvage":"ECO_RAW_METAL","solid":false,"hp":100,"transmission":1,"efficiency":0.7,"work_capacity":8,"contact_speed":0.5,"size":Vector2(32,32)},
	"ECO_BUILD_RADIATOR":{"name":"散热器","art":"pipe","salvage":"ECO_RAW_METAL","solid":true,"hp":90,"process":"radiate","size":Vector2(32,32)},
	"ECO_BUILD_HEAT_EXCHANGER":{"name":"换热器","art":"pipe","salvage":"ECO_RAW_METAL","solid":true,"hp":110,"process":"exchange_heat","setting_group":"belt","size":Vector2(32,32)},
	"ECO_BUILD_COMPRESSOR":{"name":"压缩机","art":"press","salvage":"ECO_RAW_METAL","solid":true,"hp":120,"transmission":1,"efficiency":0.75,"work_capacity":24,"work_force_max":6.0,"size":Vector2(32,32)},
	"ECO_BUILD_SIEVE":{"name":"筛分器","art":"table","salvage":"ECO_RAW_METAL","solid":true,"hp":100,"power":"load","demand":2,"storage_capacity":6,"process":"sieve","setting_group":"sieve","size":Vector2(32,32)},
	"ECO_BUILD_MOLD":{"name":"模具","art":"press","salvage":"ECO_RAW_METAL","solid":true,"hp":100,"station":"ECO_BUILD_MOLD","production_recipe":"mold_foundation","size":Vector2(32,32)},
	"ECO_BUILD_SETTLING_TANK":{"name":"沉淀池","art":"tank","salvage":"ECO_PLANK","solid":true,"hp":110,"water_capacity":20,"process":"settle","sediment_capacity":20,"size":Vector2(32,32)},
	"ECO_BUILD_EVAPORATOR":{"name":"蒸发器","art":"tank","salvage":"ECO_RAW_METAL","solid":true,"hp":110,"water_capacity":20,"process":"evaporate","vapor_capacity":20,"duration":180,"fuel_item":"ECO_CHARCOAL","fuel":1,"size":Vector2(32,32)},
	"ECO_BUILD_CONDENSER":{"name":"冷凝器","art":"tank","salvage":"ECO_RAW_METAL","solid":true,"hp":110,"water_capacity":20,"process":"condense","power":"load","demand":2,"size":Vector2(32,32)},
	"ECO_BUILD_COUNTER":{"name":"计数器","art":"sensor","salvage":"ECO_RAW_METAL","solid":true,"hp":80,"power":"load","demand":1,"sensor":true,"process":"count","setting_group":"counter","size":Vector2(32,32)},
	"ECO_BUILD_ALARM":{"name":"警报器","art":"lamp","salvage":"ECO_RAW_METAL","solid":true,"hp":80,"power":"load","demand":1,"signal_output":true,"signal_alarm":true,"signal_lamp":true,"size":Vector2(32,32)},
	"ECO_BUILD_REGULATOR":{"name":"调节器","art":"switch","salvage":"ECO_RAW_METAL","solid":true,"hp":100,"power":"load","demand":1,"actuator":true,"feedback":true,"setting_group":"regulator","size":Vector2(32,32)},
	"ECO_BUILD_COUPLING_PLATE":{"name":"连接板","art":"shaft","salvage":"ECO_RAW_METAL","hp":100,"solid":false,"layer":0,"span_support":true,"size":Vector2(32,20)},
	"ECO_BUILD_SUPPORT_FRAME":{"name":"支撑架","art":"column","salvage":"ECO_PLANK","hp":160,"solid":true,"support":true,"collision_half_width":8,"size":Vector2(24,48)},
	"ECO_BUILD_CANTILEVER":{"name":"悬臂","art":"shaft","salvage":"ECO_PLANK","hp":120,"solid":false,"layer":0,"span_support":true,"size":Vector2(32,20)},
	"ECO_BUILD_UNIVERSAL_JOINT":{"name":"万向节","art":"item:GOLDENGEAR","salvage":"ECO_RAW_METAL","hp":90,"solid":false,"transmission":1,"efficiency":0.85,"size":Vector2(24,24)},
	"ECO_BUILD_RAIL_TURNOUT":{"name":"轨道岔口","art":"guide_rail_h","salvage":"ECO_RAW_METAL","hp":110,"solid":false,"transmission":1,"efficiency":0.95,"axis":true,"setting_group":"turnout","size":Vector2(32,24)},
	"ECO_BUILD_HAND_CRANK":{"name":"手摇曲柄","art":"shaft","salvage":"ECO_RAW_METAL","hp":85,"solid":false,"transmission":1,"efficiency":0.95,"size":Vector2(24,24)},
	"ECO_BUILD_FLYWHEEL":{"name":"飞轮","art":"item:GOLDENGEAR","salvage":"ECO_RAW_METAL","hp":120,"solid":false,"transmission":1,"efficiency":0.92,"work_capacity":20,"size":Vector2(32,32)},
	"ECO_BUILD_CLUTCH":{"name":"离合器","art":"valve_off","salvage":"ECO_RAW_METAL","hp":95,"solid":false,"transmission":1,"efficiency":0.98,"mechanical_disconnect":true,"open_art":"valve_on","size":Vector2(24,24)},
	"ECO_BUILD_BRAKE":{"name":"制动器","art":"press","salvage":"ECO_RAW_METAL","hp":110,"solid":false,"transmission":1,"efficiency":0.95,"mechanical_brake":true,"open_art":"valve_on","size":Vector2(24,28)},
	"ECO_BUILD_GEARBOX":{"name":"变速箱","art":"item:GOLDENGEAR","salvage":"ECO_RAW_METAL","hp":120,"solid":false,"transmission":1,"efficiency":0.85,"setting_group":"ratio","size":Vector2(28,28)},
	"ECO_BUILD_WIND_ROTOR":{"name":"风轮","art":"wind_rotor","salvage":"ECO_PLANK","hp":100,"solid":true,"transmission":1,"efficiency":0.9,"ambient_drive":"wind","drive_force":2.5,"size":Vector2(40,56)},
	"ECO_BUILD_WATER_WHEEL":{"name":"水轮","art":"item:GOLDENGEAR","salvage":"ECO_PLANK","hp":120,"solid":true,"transmission":1,"efficiency":0.9,"ambient_drive":"water","drive_force":3,"size":Vector2(40,40)},
	"ECO_BUILD_SOLAR_PANEL":{"name":"太阳能板","art":"solar_panel","salvage":"ECO_RAW_METAL","hp":90,"solid":true,"power":"source","generate":18,"ambient_power":"light","size":Vector2(32,32)},
	"ECO_BUILD_SOLAR_COLLECTOR":{"name":"集热板","art":"solar_panel","salvage":"ECO_RAW_METAL","hp":100,"solid":true,"solar_thermal":6,"size":Vector2(32,32)},
	"ECO_BUILD_RAIN_COLLECTOR":{"name":"集水器","art":"tank","salvage":"ECO_PLANK","hp":90,"solid":true,"water_capacity":40,"rain_collect":true,"size":Vector2(32,40)},
	"ECO_BUILD_PRESSURE_PLATE":{"name":"压力板","art":"pressure_plate","salvage":"ECO_RAW_METAL","hp":80,"solid":false,"power":"load","demand":1,"sensor":true,"setting_group":"pressure","size":Vector2(32,20)},
	"ECO_BUILD_FLOAT_SWITCH":{"name":"浮球","art":"sensor","salvage":"ECO_RAW_METAL","hp":80,"solid":true,"power":"load","demand":1,"sensor":true,"setting_group":"float","size":Vector2(24,30)},
	"ECO_BUILD_LEVER":{"name":"拉杆","art":"valve_off","salvage":"ECO_RAW_METAL","hp":75,"solid":false,"power":"switch","manual_signal":true,"enabled_art":"valve_on","size":Vector2(24,24)},
	"ECO_BUILD_RELAY":{"name":"继电器","art":"switch","salvage":"ECO_RAW_METAL","hp":90,"solid":true,"power":"load","demand":1,"actuator":true,"size":Vector2(24,30)},
	"ECO_BUILD_LOGIC_GATE":{"name":"逻辑门","art":"sensor","salvage":"ECO_RAW_METAL","hp":90,"solid":true,"power":"load","demand":1,"sensor":true,"signal_logic":true,"setting_group":"logic","size":Vector2(24,30)},
	"ECO_BUILD_LIMIT_SWITCH":{"name":"限位器","art":"sensor","salvage":"ECO_RAW_METAL","hp":80,"solid":true,"power":"load","demand":1,"sensor":true,"setting_group":"limit","size":Vector2(24,30)},
	"ECO_BUILD_SIGNAL_LAMP":{"name":"信号灯","art":"lamp","salvage":"ECO_RAW_METAL","hp":70,"solid":true,"power":"load","demand":1,"signal_lamp":true,"signal_output":true,"size":Vector2(22,40)},
	"ECO_BUILD_NOZZLE":{"name":"喷嘴","art":"drain","salvage":"ECO_RAW_METAL","hp":85,"solid":false,"pipe":true,"irrigate":true,"size":Vector2(24,24)},
	"ECO_BUILD_GRINDING_ROLLER":{"name":"研磨辊","art":"mill","salvage":"ECO_STONE","hp":120,"solid":true,"station":"ECO_BUILD_MILL","production_recipe":"mill_stone","size":Vector2(32,40)},
	"ECO_BUILD_CUTTER_MOUNT":{"name":"刀具架","art":"table","salvage":"ECO_PLANK","hp":100,"solid":true,"station":"ECO_BUILD_CUTTING_TABLE","production_recipe":"cut_plank","size":Vector2(32,32)},
	"ECO_BUILD_REACTION_VAT":{"name":"反应槽","art":"barrel","salvage":"ECO_PLANK","hp":110,"solid":true,"station":"ECO_BUILD_FERMENTER","production_recipe":"ferment_fruit","size":Vector2(32,36)},
	"ECO_BUILD_BEAM":{"name":"横梁","art":"shaft","hp":120,"solid":false,"salvage":"ECO_PLANK","layer":0,"span_support":true,"size":Vector2(32,20)},
	"ECO_BUILD_BRACE":{"name":"斜撑","art":"column","hp":125,"solid":true,"salvage":"ECO_PLANK","support":true,"collision_half_width":7,"size":Vector2(24,40)},
	"ECO_BUILD_HINGE":{"name":"铰链","art":"item:GOLDENGEAR","hp":75,"solid":false,"salvage":"ECO_RAW_METAL","transmission":1,"efficiency":0.95,"mechanical_output":true,"setting_group":"gate_output","size":Vector2(24,24)},
	"ECO_BUILD_GUIDE_RAIL":{"name":"滑轨","art":"guide_rail_h","axis_art":"guide_rail_v","hp":100,"solid":false,"salvage":"ECO_RAW_METAL","transmission":1,"efficiency":0.98,"setting_group":"belt","axis":true,"size":Vector2(32,20)},
	"ECO_BUILD_MOBILE_PLATFORM":{"name":"移动平台","art":"mobile_carrier","hp":140,"solid":false,"salvage":"ECO_PLANK","deck":true,"layer":0,"size":Vector2(40,48),"furniture_support":true,"storage_capacity":4,"mobile_platform":true},
	"ECO_BUILD_ANCHOR":{"name":"锚点","art":"column","hp":140,"solid":true,"salvage":"ECO_STONE","transmission":1,"efficiency":1,"support":true,"collision_half_width":6,"size":Vector2(20,28)},
	"ECO_BUILD_LINK_ROPE":{"name":"连接绳","art":"env17_rope","hp":50,"solid":false,"salvage":"ECO_CORD","transmission":1,"efficiency":0.9,"size":Vector2(24,20)},
	"ECO_BUILD_COUNTERWEIGHT":{"name":"配重块","art":"anvil","hp":100,"solid":true,"salvage":"ECO_STONE","transmission":1,"efficiency":0.95,"work_capacity":12,"size":Vector2(24,24)},
	"ECO_BUILD_CURTAIN":{"name":"帘子","art":"tent","hp":45,"solid":true,"salvage":"ECO_CLOTH","open_art":"door_open","boundary":true,"collision_height":24,"closed_shade":0.3,"size":Vector2(24,40)},
	"ECO_BUILD_MAT":{"name":"垫子","art":"mat","hp":45,"solid":false,"salvage":"ECO_CLOTH","sleep_bonus":1.25,"rest_bonus":1.2,"upper":true,"size":Vector2(32,24)},
	"ECO_BUILD_WASHSTAND":{"name":"洗涤台","art":"sink","hp":90,"solid":true,"salvage":"ECO_RAW_METAL","water_capacity":10,"bath":true,"size":Vector2(32,38)},
	"ECO_BUILD_CONTAINER":{"name":"容器","art":"barrel","hp":80,"solid":true,"salvage":"ECO_PLANK","water_capacity":15,"storage_capacity":6,"upper":true,"movable":true,"size":Vector2(30,30)},
	"ECO_BUILD_DISPLAY_STAND":{"name":"展示台","art":"table","hp":85,"solid":true,"salvage":"ECO_PLANK","storage_capacity":4,"any_item":true,"upper":true,"size":Vector2(32,32)},
	"ECO_BUILD_HOOK":{"name":"挂钩","art":"pulley","hp":65,"solid":false,"salvage":"ECO_RAW_METAL","storage_capacity":1,"any_item":true,"upper":true,"size":Vector2(20,24)},
	"ECO_BUILD_MEDICAL_TABLE":{"name":"医疗台","art":"bed","hp":100,"solid":false,"salvage":"ECO_PLANK","rest_bonus":1.25,"treatment":true,"size":Vector2(32,40)},
	"ECO_BUILD_TRAINING_TARGET":{"name":"训练靶","art":"training_target","hp":120,"solid":true,"salvage":"ECO_PLANK","training":true,"collision_half_width":10,"size":Vector2(24,24)},
	"ECO_BUILD_HOPPER":{"name":"漏斗","art":"drain","hp":80,"solid":false,"salvage":"ECO_RAW_METAL","storage_capacity":1,"belt":true,"gravity_input":true,"size":Vector2(32,24)},
	"ECO_BUILD_CHUTE":{"name":"滑槽","art":"ramp","hp":90,"solid":false,"salvage":"ECO_PLANK","storage_capacity":1,"belt":true,"downhill":true,"size":Vector2(32,32)},
	"ECO_BUILD_SPLITTER":{"name":"分流器","art":"conveyor","hp":95,"solid":false,"salvage":"ECO_RAW_METAL","storage_capacity":1,"belt":true,"split":true,"size":Vector2(32,32)},
	"ECO_BUILD_VALVE":{"name":"阀门","art":"valve_off","hp":90,"solid":false,"salvage":"ECO_RAW_METAL","pipe":true,"sluice":true,"open_art":"valve_on","size":Vector2(24,24)},
	"ECO_BUILD_PISTON":{"name":"活塞","art":"press","hp":100,"solid":true,"salvage":"ECO_RAW_METAL","transmission":1,"efficiency":0.9,"mechanical_output":true,"setting_group":"gate_output","size":Vector2(32,32)},
	"ECO_BUILD_SPRING":{"name":"弹簧","art":"shaft","hp":70,"solid":false,"salvage":"ECO_RAW_METAL","transmission":1,"efficiency":0.9,"work_capacity":8,"size":Vector2(24,20)},
	"ECO_BUILD_TURNTABLE":{"name":"转盘","art":"platform","hp":90,"solid":false,"salvage":"ECO_RAW_METAL","storage_capacity":1,"belt":true,"turn":true,"size":Vector2(32,24)},
	"ECO_BUILD_TIMER":{"name":"计时器","art":"sensor","hp":80,"solid":true,"salvage":"ECO_RAW_METAL","power":"load","demand":1,"sensor":true,"setting_group":"timer","size":Vector2(24,30)},
	"ECO_BUILD_RAILING":{"name":"扶手","art":"fence","hp":65,"solid":true,"salvage":"ECO_RAW_METAL","collision_height":12,"upper":true,"size":Vector2(32,22)},
	"ECO_BUILD_HATCH":{"name":"活板门","art":"door_closed","hp":90,"solid":true,"salvage":"ECO_PLANK","open_art":"door_open","portal_gate":true,"size":Vector2(32,24)},
	"ECO_BUILD_CELLAR":{"name":"地窖入口","art":"stairs","hp":120,"solid":false,"salvage":"ECO_STONE","cellar":true,"size":Vector2(32,32)},
	"ECO_BUILD_DRAWBRIDGE":{"name":"吊桥","art":"bridge","hp":120,"solid":false,"salvage":"ECO_PLANK","water_cross":true,"layer":1,"open_art":"bridge","closed_art":"fence","size":Vector2(32,32)},
	"ECO_BUILD_RETAINING_WALL":{"name":"挡土墙","art":"wall","hp":200,"solid":true,"salvage":"ECO_STONE","support":true,"boundary":true,"retaining":true,"size":Vector2(32,48)},
	"ECO_BUILD_SLUICE":{"name":"闸门","art":"door_closed","hp":125,"solid":true,"salvage":"ECO_RAW_METAL","open_art":"door_open","pipe":true,"sluice":true,"size":Vector2(32,32)},
	"ECO_BUILD_AWNING":{"name":"遮阳棚","art":"roof","hp":70,"solid":false,"salvage":"ECO_CLOTH","layer":0,"shade":0.35,"size":Vector2(32,32)},
	"ECO_BUILD_VENT":{"name":"通风口","art":"window","hp":85,"solid":true,"salvage":"ECO_RAW_METAL","boundary":true,"support":true,"ventilation":0.3,"size":Vector2(32,32)},
	"ECO_BUILD_CHIMNEY":{"name":"烟囱","art":"column","hp":100,"solid":false,"salvage":"ECO_STONE","layer":0,"roof_cover":true,"ventilation":0.15,"size":Vector2(24,40)},
	"ECO_BUILD_BATH":{"name":"浴缸","art":"sink","hp":100,"solid":true,"salvage":"ECO_RAW_METAL","water_capacity":20,"bath":true,"size":Vector2(48,32)},
	"ECO_BUILD_TOILET":{"name":"厕所","art":"sink","hp":90,"solid":true,"salvage":"ECO_STONE","water_capacity":5,"toilet":true,"size":Vector2(24,32)},
	"ECO_BUILD_CLOTH_RACK":{"name":"衣架","art":"shelf","hp":65,"solid":true,"salvage":"ECO_PLANK","storage_capacity":6,"textiles":true,"size":Vector2(24,36),"storage_items":["ECO_CLOTH","ECO_CORD","ECO_FIBER","ECO_DRESSING"]},
	"ECO_BUILD_TRASH_BIN":{"name":"垃圾桶","art":"barrel","hp":70,"solid":true,"salvage":"ECO_PLANK","storage_capacity":8,"organic":true,"size":Vector2(24,28),"storage_groups":["fruit"],"storage_items":["ECO_FIBER","ECO_SOIL","ECO_COMPOST"]},
	"ECO_BUILD_FRIDGE":{"name":"冰箱","art":"cooler","hp":120,"solid":true,"salvage":"ECO_RAW_METAL","storage_capacity":24,"power":"load","demand":6,"cold":true,"size":Vector2(32,48),"storage_groups":["perishable"],"storage_items":["ECO_FERMENTED_FRUIT","ECO_DRIED_FRUIT","ECO_RATION","ECO_HONEY","ECO_CANTEEN_FULL"]},
	"ECO_BUILD_PLANTER":{"name":"种植槽","art":"planter","hp":80,"solid":false,"salvage":"ECO_PLANK","layer":1,"planter":true,"size":Vector2(32,32)},
	"ECO_BUILD_ANIMAL_SHED":{"name":"窝棚","art":"tent","hp":100,"solid":false,"salvage":"ECO_CLOTH","sleep_bonus":1.5,"animal_shelter":true,"size":Vector2(48,40)},
	"ECO_BUILD_NEST_BOX":{"name":"巢箱","art":"cabinet","hp":85,"solid":true,"salvage":"ECO_PLANK","nestbox":true,"storage_capacity":2,"size":Vector2(24,32),"storage_items":["ECO_FIBER"]},
	"ECO_BUILD_PERCH":{"name":"栖木","art":"platform","hp":90,"solid":true,"salvage":"ECO_PLANK","deck":true,"access":"perch","collision_height":16,"collision_half_width":6,"animal_shelter":true,"rest_bonus":1.3,"size":Vector2(24,36)},
	"ECO_BUILD_CLIMB_FRAME":{"name":"攀爬架","art":"ladder","hp":100,"solid":true,"salvage":"ECO_PLANK","deck":true,"access":"ladder","collision_height":16,"collision_half_width":8,"size":Vector2(32,48)},
	"ECO_BUILD_HIVE_BOX":{"name":"蜂箱","art":"chest","hp":90,"solid":true,"salvage":"ECO_PLANK","storage_capacity":1,"hivebox":true,"size":Vector2(32,32),"storage_items":["ECO_HONEY"]},
	"ECO_BUILD_FERMENTER":{"name":"发酵桶","art":"barrel","hp":100,"solid":true,"salvage":"ECO_PLANK","production_recipe":"ferment_fruit","size":Vector2(32,36)},
	"ECO_BUILD_FILTER":{"name":"过滤器","art":"pipe","hp":100,"solid":true,"salvage":"ECO_RAW_METAL","filter":true,"size":Vector2(32,32)},
	"ECO_BUILD_CUTTING_TABLE":{"name":"切割台","art":"table","size":Vector2(32,32),"hp":90,"solid":true,"salvage":"ECO_PLANK","production_recipe":"cut_plank"},
	"ECO_BUILD_LOOM":{"name":"织布机","art":"bench","size":Vector2(32,32),"hp":95,"solid":true,"salvage":"ECO_PLANK","production_recipe":"loom_cloth"},
	"ECO_BUILD_PUMP":{"name":"电动水泵","art":"generator","size":Vector2(32,40),"hp":120,"solid":true,"salvage":"ECO_RAW_METAL","water_capacity":20,"well":true,"power":"load","demand":5,"pump":true},
	"ECO_BUILD_FLOOR":{"name":"地板","art":"floor","size":Vector2(32,32),"hp":60,"solid":false,"salvage":"ECO_PLANK","layer":1,"move_cost":0.9},
	"ECO_BUILD_BRIDGE":{"name":"浅水栈桥","art":"bridge","size":Vector2(32,32),"hp":100,"solid":false,"salvage":"ECO_STONE","layer":1,"water_cross":true},
	"ECO_BUILD_WALL":{"name":"墙壁","art":"wall","size":Vector2(32,48),"hp":120,"solid":true,"salvage":"ECO_PLANK","support":true,"boundary":true,"collision_height":24,"gnawable":true},
	"ECO_BUILD_FENCE":{"name":"围栏","art":"fence","size":Vector2(32,27.43),"hp":70,"solid":true,"collision_height":12.0,"salvage":"ECO_RAW_METAL"},
	"ECO_BUILD_ROPE":{"name":"绳索障碍","art":"env17_rope","size":Vector2(24,20),"hp":30,"solid":false,"salvage":"ECO_CORD","contact_speed":0.65},
	"ECO_BUILD_TRAP":{"name":"捕兽陷阱","art":"env17_trap","size":Vector2(26,26),"hp":20,"solid":false,"salvage":"ECO_CORD","trigger_damage":10.0},
	"ECO_BUILD_DOOR":{"name":"门","art":"door_closed","size":Vector2(32,32),"hp":90,"solid":true,"salvage":"ECO_PLANK","support":true,"boundary":true,"open_art":"door_open","gnawable":true},
	"ECO_BUILD_BENCH":{"name":"工作台","art":"bench","size":Vector2(32,32),"hp":100,"solid":true,"salvage":"ECO_PLANK","craft_factor":0.7,"station_action":"craft","station_label":"使用工作台"},
	"ECO_BUILD_FIRE":{"name":"篝火","art":"fire_off","size":Vector2(32,32),"hp":80,"solid":true,"salvage":"ECO_STONE","heat":true,"duration":120,"fuel":2,"lit_art":"fire_on","station_action":"cook","station_label":"烹饪","station_hot":true},
	"ECO_BUILD_CHEST":{"name":"储物箱","art":"chest","size":Vector2(32,32),"hp":100,"solid":true,"salvage":"ECO_PLANK","storage_capacity":24,"upper":true,"movable":true},
	"ECO_BUILD_TENT":{"name":"帐篷","art":"tent","size":Vector2(48,48),"hp":80,"solid":false,"salvage":"ECO_CLOTH","sleep_bonus":1.25},
	"ECO_BUILD_ROOF":{"name":"屋顶","art":"roof","size":Vector2(32,32),"hp":90,"solid":false,"salvage":"ECO_PLANK","layer":0,"roof_cover":true},
	"ECO_BUILD_BED":{"name":"床","art":"bed","size":Vector2(32,45),"hp":100,"solid":false,"salvage":"ECO_PLANK","sleep_bonus":1.75,"upper":true},
	"ECO_BUILD_CHAIR":{"name":"椅子","art":"chair","size":Vector2(30,30),"hp":70,"solid":false,"salvage":"ECO_PLANK","rest_bonus":1.35,"upper":true,"movable":true},
	"ECO_BUILD_TABLE":{"name":"桌子","art":"table","size":Vector2(32,32),"hp":90,"solid":true,"salvage":"ECO_PLANK","station_action":"prepare","station_label":"加工冷食","movable":true},
	"ECO_BUILD_LAMP":{"name":"灯","art":"lamp","size":Vector2(22,46),"hp":70,"solid":true,"salvage":"ECO_RAW_METAL","fuel":1,"duration":180},
	"ECO_BUILD_BARREL":{"name":"储水桶","art":"barrel","size":Vector2(30,30),"hp":100,"solid":true,"salvage":"ECO_PLANK","water_capacity":40,"upper":true,"movable":true},
	"ECO_BUILD_CABINET":{"name":"柜子","art":"cabinet","size":Vector2(32,40),"hp":120,"solid":true,"salvage":"ECO_PLANK","storage_capacity":32,"upper":true,"movable":true},
	"ECO_BUILD_SMELTER":{"name":"熔炉","art":"smelter","size":Vector2(32,64),"hp":180,"solid":true,"salvage":"ECO_STONE","fuel":2,"fuel_item":"ECO_CHARCOAL","duration":120,"production":"smelt","heat":true,"lit_art":"smelter_on","station_action":"smelt","station_label":"冶炼金属","station_hot":true},
	"ECO_BUILD_ANVIL":{"name":"铁砧","art":"anvil","size":Vector2(32,24),"hp":160,"solid":true,"salvage":"ECO_REFINED_METAL","production":"forge","station_action":"forge","station_label":"锻造装备"},
	"ECO_BUILD_COMPOST":{"name":"堆肥槽","art":"compost_bin","size":Vector2(32,24),"hp":80,"solid":true,"salvage":"ECO_PLANK","production":"compost","station_action":"compost","station_label":"制作有机肥"},
	"ECO_BUILD_WINDOW":{"name":"窗户","art":"window","hp":95,"solid":true,"salvage":"ECO_PLANK","support":true,"boundary":true,"daylight":0.85,"collision_height":24.0,"size":Vector2(32,48)},
	"ECO_BUILD_COLUMN":{"name":"柱子","art":"column","hp":140,"solid":true,"salvage":"ECO_STONE","support":true,"collision_height":32.0,"size":Vector2(24,48)},
	"ECO_BUILD_FENCE_GATE":{"name":"栅栏门","art":"door_closed","hp":90,"solid":true,"salvage":"ECO_RAW_METAL","open_art":"door_open","collision_height":12.0,"size":Vector2(32,24)},
	"ECO_BUILD_FOUNDATION":{"name":"地基","art":"foundation","hp":160,"solid":false,"salvage":"ECO_STONE","layer":1,"move_cost":0.9,"size":Vector2(32,32)},
	"ECO_BUILD_ROAD":{"name":"路面","art":"road","hp":100,"solid":false,"salvage":"ECO_STONE","layer":1,"move_cost":0.75,"size":Vector2(32,32)},
	"ECO_BUILD_SHELF":{"name":"货架","art":"shelf","hp":90,"solid":true,"salvage":"ECO_PLANK","storage_capacity":40,"size":Vector2(32,40),"upper":true},
	"ECO_BUILD_STOVE":{"name":"炉灶","art":"stove","hp":120,"solid":true,"salvage":"ECO_STONE","fuel":2,"duration":150,"heat":true,"station":"ECO_BUILD_FIRE","station_action":"cook","station_label":"烹饪","station_hot":true,"size":Vector2(32,40)},
	"ECO_BUILD_SINK":{"name":"水槽","art":"sink","hp":95,"solid":true,"salvage":"ECO_RAW_METAL","water_capacity":10,"size":Vector2(32,38)},
	"ECO_BUILD_TANK":{"name":"水箱","art":"tank","hp":150,"solid":true,"salvage":"ECO_RAW_METAL","water_capacity":160,"size":Vector2(32,48)},
	"ECO_BUILD_PIPE":{"name":"管道","art":"pipe","hp":80,"solid":false,"salvage":"ECO_RAW_METAL","pipe":true,"size":Vector2(32,32)},
	"ECO_BUILD_DRAIN":{"name":"排水口","art":"drain","hp":90,"solid":false,"salvage":"ECO_RAW_METAL","drain":true,"size":Vector2(32,32)},
	"ECO_BUILD_WELL":{"name":"水井","art":"well","hp":140,"solid":true,"salvage":"ECO_STONE","water_capacity":20,"well":true,"size":Vector2(48,48)},
	"ECO_BUILD_SIGN":{"name":"路标","art":"sign","hp":60,"solid":false,"salvage":"ECO_PLANK","sign":true,"size":Vector2(24,40)},
	"ECO_BUILD_STAIRS":{"name":"楼梯","art":"stairs","hp":120,"solid":true,"salvage":"ECO_PLANK","deck":true,"access":"stairs","collision_height":16.0,"collision_half_width":8.0,"size":Vector2(32,48)},
	"ECO_BUILD_LADDER":{"name":"梯子","art":"ladder","hp":90,"solid":true,"salvage":"ECO_PLANK","deck":true,"access":"ladder","collision_height":16.0,"collision_half_width":8.0,"size":Vector2(22,48)},
	"ECO_BUILD_RAMP":{"name":"坡道","art":"ramp","hp":120,"solid":true,"salvage":"ECO_STONE","deck":true,"access":"ramp","collision_height":16.0,"collision_half_width":8.0,"size":Vector2(32,48)},
	"ECO_BUILD_PLATFORM":{"name":"高架平台","art":"platform","hp":140,"solid":false,"salvage":"ECO_PLANK","deck":true,"layer":0,"size":Vector2(32,48),"furniture_support":true},
	"ECO_BUILD_MILL":{"name":"磨坊","art":"mill","hp":120,"solid":true,"salvage":"ECO_STONE","production_recipe":"mill_stone","size":Vector2(32,40)},
	"ECO_BUILD_PRESS":{"name":"压榨机","art":"press","hp":130,"solid":true,"salvage":"ECO_RAW_METAL","production_recipe":"press_juice","size":Vector2(32,48)},
	"ECO_BUILD_MIXER":{"name":"搅拌机","art":"mixer","hp":110,"solid":true,"salvage":"ECO_RAW_METAL","production_recipe":"mix_salad","size":Vector2(32,40)},
	"ECO_BUILD_KILN":{"name":"窑炉","art":"kiln","hp":180,"solid":true,"salvage":"ECO_STONE","production_recipe":"kiln_charcoal","fuel":2,"duration":180,"heat":true,"size":Vector2(48,56)},
	"ECO_BUILD_DRY_RACK":{"name":"晾晒架","art":"shelf","hp":85,"solid":true,"salvage":"ECO_PLANK","production_recipe":"rack_dry","size":Vector2(32,40)},
	"ECO_BUILD_CONVEYOR":{"name":"传送带","art":"conveyor","hp":100,"solid":false,"salvage":"ECO_RAW_METAL","storage_capacity":1,"belt":true,"size":Vector2(32,32)},
	"ECO_BUILD_MIRROR":{"name":"镜子","art":"mirror","hp":70,"solid":true,"salvage":"ECO_QUARTZ","inspect_actor":true,"size":Vector2(32,40)},
	"ECO_BUILD_NOTICE_BOARD":{"name":"公告板","art":"notice_board","hp":80,"solid":true,"salvage":"ECO_PLANK","inspect_local":true,"size":Vector2(32,32)},
	"ECO_BUILD_DRINK_TROUGH":{"name":"饮水槽","art":"sink","hp":100,"solid":true,"salvage":"ECO_PLANK","water_capacity":30,"size":Vector2(32,32),"animal_drink":true},
	"ECO_BUILD_IRRIGATION":{"name":"灌溉渠","art":"pipe","hp":80,"solid":false,"salvage":"ECO_STONE","pipe":true,"irrigate":true,"size":Vector2(32,32)},
	"ECO_BUILD_SPRINKLER":{"name":"喷灌器","art":"drain","hp":90,"solid":false,"salvage":"ECO_RAW_METAL","pipe":true,"irrigate":true,"size":Vector2(32,24)},
	"ECO_BUILD_FEED_TROUGH":{"name":"饲料槽","art":"barrel","hp":100,"solid":true,"salvage":"ECO_PLANK","storage_capacity":8,"feed":true,"size":Vector2(32,32),"storage_groups":["fruit"]},
	"ECO_BUILD_GENERATOR":{"name":"发电机","art":"generator","hp":160,"solid":true,"salvage":"ECO_RAW_METAL","power":"source","fuel":2,"fuel_item":"ECO_CHARCOAL","duration":180,"generate":24,"size":Vector2(32,48)},
	"ECO_BUILD_BATTERY":{"name":"蓄电池","art":"battery","hp":120,"solid":true,"salvage":"ECO_RAW_METAL","power":"battery","charge_capacity":120,"ambient_capture":{"channel":"charge","ratio":12,"limit":12},"size":Vector2(32,40)},
	"ECO_BUILD_WIRE":{"name":"电线","art":"pipe","hp":65,"solid":false,"salvage":"ECO_RAW_METAL","power":"wire","size":Vector2(32,20)},
	"ECO_BUILD_SWITCH":{"name":"开关","art":"switch","hp":80,"solid":true,"salvage":"ECO_RAW_METAL","power":"switch","size":Vector2(24,36)},
	"ECO_BUILD_SENSOR":{"name":"传感器","art":"sensor","hp":80,"solid":true,"salvage":"ECO_RAW_METAL","power":"load","demand":1,"sensor":true,"size":Vector2(24,36)},
	"ECO_BUILD_ACTUATOR":{"name":"执行器","art":"switch","hp":95,"solid":true,"salvage":"ECO_RAW_METAL","power":"load","demand":3,"actuator":true,"size":Vector2(24,36)},
	"ECO_BUILD_MOTOR":{"name":"电动机","art":"mill","hp":120,"solid":true,"salvage":"ECO_RAW_METAL","power":"load","demand":4,"motor":true,"drive_force":2.0,"size":Vector2(32,32)},
	"ECO_BUILD_SHAFT":{"name":"传动轴","art":"shaft","hp":80,"solid":false,"salvage":"ECO_RAW_METAL","transmission":1.0,"efficiency":1.0,"size":Vector2(32,27)},
	"ECO_BUILD_GEAR":{"name":"齿轮","art":"item:GOLDENGEAR","hp":85,"solid":false,"salvage":"ECO_RAW_METAL","transmission":2.0,"efficiency":0.9,"size":Vector2(24,24)},
	"ECO_BUILD_PULLEY":{"name":"滑轮","art":"pulley","hp":75,"solid":false,"salvage":"ECO_CORD","transmission":2.0,"efficiency":0.9,"mechanical_output":true,"size":Vector2(40,29)},
	"ECO_BUILD_HEATER":{"name":"加热器","art":"heater","hp":100,"solid":true,"salvage":"ECO_RAW_METAL","power":"load","demand":8,"thermal":6,"size":Vector2(24,40)},
	"ECO_BUILD_COOLER":{"name":"冷却器","art":"cooler","hp":100,"solid":true,"salvage":"ECO_RAW_METAL","power":"load","demand":8,"thermal":-6,"size":Vector2(24,40)},
	"ECO_BUILD_FAN":{"name":"风扇","art":"mixer","hp":85,"solid":true,"salvage":"ECO_RAW_METAL","power":"load","demand":4,"airflow":2,"size":Vector2(24,40)},
}
const STORABLE=["ECO_LIMESTONE","ECO_BASALT","ECO_QUARTZ","ECO_CLAY","ECO_WOOD","ECO_STONE","ECO_RAW_METAL","ECO_RAW_STONE","ECO_RAW_SLUDGE","ECO_PLANK","ECO_FIBER","ECO_CORD","ECO_CLOTH","ECO_RATION","ECO_DRESSING","ECO_CANTEEN","ECO_CANTEEN_FULL","ECO_FRUIT_DRINK","ECO_COOKED_FRUIT","ECO_FRUIT_SALAD","ECO_CHARCOAL","ECO_REFINED_METAL","ECO_COMPOST","ECO_DRIED_FRUIT","ECO_FERMENTED_FRUIT"]
const SETTINGS={
	"sieve":[{"label":"石料","material":"ECO_STONE"},{"label":"原石","material":"ECO_RAW_STONE"},{"label":"木材","material":"ECO_WOOD"},{"label":"黏土","material":"ECO_CLAY"}],
	"counter":[{"label":"1","threshold":1},{"label":"3","threshold":3},{"label":"5","threshold":5}],
	"regulator":[{"label":"土壤 35-45","metric":"moisture","low":35.0,"high":45.0},{"label":"液位 25-75%","metric":"liquid_level","low":0.25,"high":0.75}],

	"turnout":[{"label":"西→北","direction":Vector2i.UP,"ports":[Vector2i.LEFT,Vector2i.UP]},{"label":"西→南","direction":Vector2i.DOWN,"ports":[Vector2i.LEFT,Vector2i.DOWN]},{"label":"北→东","direction":Vector2i.RIGHT,"ports":[Vector2i.UP,Vector2i.RIGHT]},{"label":"南→东","direction":Vector2i.RIGHT,"ports":[Vector2i.DOWN,Vector2i.RIGHT]}],
	"ratio":[{"label":"1:1","ratio":1.0},{"label":"2:1","ratio":2.0},{"label":"1:2","ratio":0.5}],
	"pressure":[{"label":"质量 >= 1 kg","metric":"pressure","op":"ge","value":1.0},{"label":"质量 >= 30 kg","metric":"pressure","op":"ge","value":30.0}],
	"float":[{"label":"液位 >= 50%","metric":"liquid_level","op":"ge","value":0.5},{"label":"液位 <= 20%","metric":"liquid_level","op":"le","value":0.2}],
	"limit":[{"label":"平台到位","metric":"carrier_present","op":"ge","value":1.0},{"label":"平台离开","metric":"carrier_present","op":"le","value":0.0}],
	"logic":[{"label":"AND","logic":"all"},{"label":"OR","logic":"any"},{"label":"NOT","logic":"not"}],
	"gate_output":[{"label":"打开通路","command":"gate","value":true},{"label":"关闭通路","command":"gate","value":false},{"label":"向东推动","command":"push","direction":Vector2i.RIGHT},{"label":"向南推动","command":"push","direction":Vector2i.DOWN},{"label":"向西推动","command":"push","direction":Vector2i.LEFT},{"label":"向北推动","command":"push","direction":Vector2i.UP},{"label":"向东南推动","command":"push","direction":Vector2i(1,1)},{"label":"向西南推动","command":"push","direction":Vector2i(-1,1)},{"label":"向西北推动","command":"push","direction":Vector2i(-1,-1)},{"label":"向东北推动","command":"push","direction":Vector2i(1,-1)}],
	"timer":[{"label":"每小时","metric":"clock","op":"le","value":0.0,"period":60},{"label":"每2小时","metric":"clock","op":"le","value":0.0,"period":120},{"label":"每6小时","metric":"clock","op":"le","value":0.0,"period":360},{"label":"每天","metric":"clock","op":"le","value":0.0,"period":1440}],
	"belt":[{"label":"向东","direction":Vector2i.RIGHT},{"label":"向南","direction":Vector2i.DOWN},{"label":"向西","direction":Vector2i.LEFT},{"label":"向北","direction":Vector2i.UP}],
	"sensor":[{"label":"明亮 ≥ 45%","metric":"light","op":"ge","value":0.45},{"label":"土壤湿度 ≤ 35","metric":"moisture","op":"le","value":35.0},{"label":"温度 ≥ 30°C","metric":"temperature","op":"ge","value":30.0},{"label":"黑暗 ≤ 20%","metric":"light","op":"le","value":0.20}],
	"actuator":[{"label":"打开通路","command":"gate","value":true},{"label":"关闭通路","command":"gate","value":false},{"label":"接通电路","command":"switch","value":true},{"label":"断开电路","command":"switch","value":false}],
	"mechanical_output":[{"label":"牵引打开","command":"gate","value":true},{"label":"牵引关闭","command":"gate","value":false},{"label":"提升货物","command":"haul","value":true},{"label":"降下货物","command":"haul","value":false}]
}
static func settings(r:Dictionary)->Array:
	var spec:Dictionary=TYPES.get(type_of(r),{})
	if spec.has("setting_group"):return SETTINGS[spec.setting_group]
	for key in SETTINGS:
		if spec.get(key,false):return SETTINGS[key]
	return []
static func setting(r:Dictionary)->Dictionary:
	var options:=settings(r)
	return {} if options.is_empty() else options[clampi(int(r.building.get("setting",0)),0,options.size()-1)]
static var textures:Dictionary={}
static var fire_frames:SpriteFrames
static var smelter_frames:SpriteFrames
static func smelter_animation()->SpriteFrames:
	if smelter_frames==null:
		smelter_frames=SpriteFrames.new()
		smelter_frames.set_animation_speed("default",5.0)
		for name in ["smelter_on","smelter_on2","smelter_on3"]:
			var tex:=texture(name)
			if tex!=null:smelter_frames.add_frame("default",tex)
	return smelter_frames
static func animation()->SpriteFrames:
	if fire_frames==null:
		fire_frames=SpriteFrames.new()
		fire_frames.set_animation_speed("default",6.0)
		for name in ["fire_on","fire_on2","fire_on3"]:
			var tex:=texture(name)
			if tex!=null:fire_frames.add_frame("default",tex)
	return fire_frames
static func id_at(p:Vector2i)->String:return "structure:%d_%d"%[p.x,p.y]
static func layer(item:String)->int:
	return int(TYPES.get(item,{}).get("layer",2))
static func water_cross(item:String)->bool:
	return TYPES.get(item,{}).get("water_cross",false)
static func water_support(w,p:Vector2i,rs:Dictionary)->bool:
	var id:=id_at(p)
	for key in [id,id+":floor"]:
		var r:Dictionary=rs.get(key,{})
		if water_cross(type_of(r)) and (not gate(type_of(r)) or r.building.open):return true
	return false
static func priority(r:Dictionary)->int:
	if upper(r):return -1
	return layer(type_of(r)) if is_building(r) else 3
static func upper(r:Dictionary)->bool:
	return is_building(r) and str(r.id).ends_with(":upper")
static func upper_allowed(item:String)->bool:
	return TYPES.get(item,{}).get("upper",false)
static func upper_at(p:Vector2i,rs:Dictionary)->Dictionary:
	return rs.get(id_at(p)+":upper",{})
static func upper_blocked(p:Vector2i,rs:Dictionary)->bool:
	var r:=upper_at(p,rs)
	return upper(r) and TYPES[type_of(r)].solid
static func owner_body(w,owner:String)->Dictionary:
	var uid:String=w.get_meta("native_player_uid","") if owner==w.Trainer.PLAYER else owner.trim_prefix("trainer:human:") if owner.begins_with("trainer:human:") else ""
	return w.animals.get(uid,{})
## One live reservation query for manual, native and resumed production.
static func station_busy(w,a:Dictionary,uid:String)->bool:
	if uid!="" and not a.get("player_avatar",false) and w.get_meta("manual_craft_station","")==uid:return true
	for who in w.trainers:
		if who!=w.Trainer.PLAYER and not who.begins_with("trainer:human:"):continue
		var other:=owner_body(w,who)
		if other.is_empty() or other.get("uid","")==a.get("uid","") or not other.alive or other.hp<=0:continue
		if other.get("human_job",{}).get("station","")==uid:return true
	return false
static func actor_upper(w,owner:String)->bool:
	return deck_supported(w,owner_body(w,owner))
static func same_level(w,r:Dictionary,owner:String)->bool:
	return elevated(r) or upper(r)==actor_upper(w,owner)
static func furniture_at(w,a:Dictionary)->Dictionary:
	var p:Vector2i=w.pos(a.cell)
	return upper_at(p,w.resources) if deck_supported(w,a) else w.resources.get(w.resource_at(p),{})
static func upper_place_allowed(w,p:Vector2i,item:String)->bool:
	var r:=elevated_at(p,w.resources)
	return upper_allowed(item) and type_of(r)=="ECO_BUILD_PLATFORM" and upper_at(p,w.resources).is_empty() and r.occupants.is_empty() and body_clear(w,p)
static func layer_at(w,p:Vector2i,l:int)->Dictionary:
	return layer_from(w.resources,p,l)
static func layer_from(rs:Dictionary,p:Vector2i,l:int)->Dictionary:
	var id:=id_at(p)
	for key in [id,id+":floor",id+":object",id+":roof"]:
		var r:Dictionary=rs.get(key,{})
		if is_building(r) and not upper(r) and layer(type_of(r))==l:return r
	return {}
static func placement_id(w,p:Vector2i,item:String)->String:
	var base:=id_at(p)
	match layer(item):
		0:return base+":roof"
		1:return base+":floor" if w.resources.has(base) else base
		_:return base+":object" if w.resources.has(base) else base
static func choose_primary(w,index:Dictionary,r:Dictionary)->void:
	var p:Vector2i=w.pos(r.cell)
	var old:Dictionary=w.resources.get(index.get(p,""),{})
	if old.is_empty() or priority(r)>priority(old):index[p]=r.id
static func supporting_wall(w,p:Vector2i,rs:Dictionary={})->bool:
	return bool(TYPES.get(type_of(layer_from(w.resources if rs.is_empty() else rs,p,2)),{}).get("support",false))
static func roof_supported(w,p:Vector2i,rs:Dictionary={})->bool:
	# A bounded span follows actual contiguous roof tiles back to a wall
	# or door frame; opening the door never removes structural support.
	var queue:Array=[p];var distance:Dictionary={p:0};var i:=0
	while i<queue.size():
		var at:Vector2i=queue[i];i+=1
		if supporting_wall(w,at,rs):return true
		for d in w.DIRS:
			var n:Vector2i=at+d
			if not w.inside(n):continue
			if supporting_wall(w,n,rs):return true
			var t:=type_of(layer_from(w.resources if rs.is_empty() else rs,n,0))
			if int(distance[at])>=3 or distance.has(n) or not (roof_cover(t) or TYPES.get(t,{}).get("span_support",false)):continue
			distance[n]=int(distance[at])+1;queue.append(n)
	return false
static func collapse_unsupported(w)->void:
	var removed:Array=[]
	for id in w.resource_kind_index.get("structure",[]):
		var r:Dictionary=w.resources.get(id,{})
		if (roof_cover(type_of(r)) or TYPES.get(type_of(r),{}).has("shade") or TYPES.get(type_of(r),{}).get("span_support",false)) and not roof_supported(w,w.pos(r.cell)):removed.append(id)
	for id in removed:
		var r:Dictionary=w.resources[id]
		w.event("building_roof_collapsed","",{"id":id,"cell":r.cell.duplicate(),"lost":type_of(r)})
		w.resources.erase(id)
static func type_of(r:Dictionary)->String:
	var b:Variant=r.get("building",{})
	return str(b.get("type","")) if b is Dictionary else ""
static func is_building(r:Dictionary)->bool:return r.get("kind")=="structure" and TYPES.has(type_of(r))
static func live(w,r:Dictionary)->bool:
	return is_building(r) and w.resources.has(r.id) and is_same(w.resources[r.id],r)
static func solid(r:Dictionary)->bool:
	return is_building(r) and not upper(r) and TYPES[type_of(r)].solid and not r.building.get("open",false)
static func trunk(r:Dictionary)->Vector3:
	if not solid(r):return Vector3.ZERO
	var t:=type_of(r)
	var half:float=TYPES[t].get("collision_half_width",16.0)
	return Vector3(half,half,float(TYPES[t].get("collision_height",16.0)))
static func elevated(r:Dictionary)->bool:
	return is_building(r) and TYPES[type_of(r)].get("deck",false)
static func elevated_at(p:Vector2i,rs:Dictionary)->Dictionary:
	var id:=id_at(p)
	for key in [id,id+":object",id+":roof"]:
		var r:Dictionary=rs.get(key,{})
		if elevated(r):return r
	return {}
## Sparse spatial query, using the world's existing structure index.
## Empty forest cells must not allocate three synthetic building IDs per
## collision check. Non-indexed worlds retain the same exact lookup.
static func platform_cells(w,rect:Rect2i)->Array:
	var out:Array=[]
	if w.kanto_test_profile:
		var ids:Array=w.resource_kind_index.get("structure",[])
		if ids.is_empty():return out
		if ids.size()>32:
			ids=w.indexed_resource_ids("structure",rect.get_center(),maxi(rect.size.x,rect.size.y))
		for id in ids:
			var r:Dictionary=w.resources.get(id,{})
			if not TYPES.get(type_of(r),{}).get("furniture_support",false):continue
			var p:Vector2i=w.pos(r.cell)
			if rect.has_point(p) and is_same(elevated_at(p,w.resources),r) and not out.has(p):out.append(p)
	else:
		for y in range(rect.position.y,rect.end.y):
			for x in range(rect.position.x,rect.end.x):
				var p:=Vector2i(x,y)
				if TYPES.get(type_of(elevated_at(p,w.resources)),{}).get("furniture_support",false):out.append(p)
	return out
static func deck_supported(w,a:Dictionary)->bool:
	return elevated(w.resources.get(a.get("attached",""),{}))
static func deck_point(w,a:Dictionary,r:Dictionary)->Vector3:
	var p:Vector2i=w.pos(r.cell)
	return Vector3(p.x*32.0,p.y*32.0,32.5+w.SpatialMotion.core_volume(a).z)
static func deck_fits(w,a:Dictionary)->bool:
	var ext:Vector3=w.SpatialMotion.core_volume(a)
	return w.Profiles.mobile(a) and not w.Profiles.aquatic_resident(a) and maxf(ext.x,ext.y)<=15.5 and ext.z<=60.0 and w.Profiles.Size.mass_kg(w,a)<=250.0
## Local upper-level routing. No independent agent positions or permanent paths.
static func deck_path(w,a:Dictionary,start:Vector2i,goal:Vector2i,leave:bool=false)->Array:
	var paths:Dictionary={start:[]};var queue:Array=[start];var i:=0
	while i<queue.size() and i<128:
		var p:Vector2i=queue[i];i+=1
		if not leave and p==goal:return paths[p]
		var r:=elevated_at(p,w.resources)
		if r.is_empty():continue
		for d in w.DIRS:
			var q:Vector2i=p+d
			if not w.inside(q) or paths.has(q):continue
			var next:=elevated_at(q,w.resources)
			if next.is_empty():
				if leave and access_mode(w,a,r)!="" and w.walkable(q):return paths[p]+[q]
				continue
			if upper_blocked(q,w.resources) or not next.occupants.is_empty() or paths[p].size()>=24:continue
			paths[q]=paths[p]+[q];queue.append(q)
	return []
static func navigate_upper(w,a:Dictionary,goal:Vector2i,leave:bool=false)->bool:
	if not deck_fits(w,a) or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):return false
	var here:Vector2i=w.pos(a.cell)
	if deck_supported(w,a):
		var path:=deck_path(w,a,here,goal,leave)
		return not path.is_empty() and w.Motor.queue_deck(w,a,path[0])
	if leave or upper_blocked(goal,w.resources):return false
	var choices:Array=[]
	for id in w.indexed_resource_ids("structure",goal,24):
		var r:Dictionary=w.resources[id]
		if access_mode(w,a,r)=="" or not r.occupants.is_empty():continue
		var entry:Vector2i=w.pos(r.cell)
		if entry!=goal and deck_path(w,a,entry,goal).is_empty():continue
		for d in w.DIRS:
			var p:Vector2i=entry+d
			if not w.walkable(p) or w.distance(here,p)>32:continue
			choices.append({"entry":entry,"stand":p,"cost":w.distance(here,p)})
	choices.sort_custom(func(x,y):return x.cost<y.cost)
	for c in choices.slice(0,8):
		if here==c.stand:
			if w.Motor.queue_deck(w,a,c.entry):return true
		else:
			var path:Array[Vector2i]=w.route(here,c.stand,false,w.ground_blockers(a.uid))
			if not path.is_empty() and w.Motor.queue_ground(w,a,path[0],"crawl"):return true
	return false
static func deck_route(w,a:Dictionary,origin:Vector3,dest:Vector3,host:String,rs:Dictionary)->Array:
	if not deck_fits(w,a):return []
	var from:=Vector2i(roundi(origin.x/32.0),roundi(origin.y/32.0))
	var to:=Vector2i(roundi(dest.x/32.0),roundi(dest.y/32.0))
	if w.distance(from,to)!=1:return []
	var old:Dictionary=rs.get(a.attached,{})
	var target:Dictionary=rs.get(host,{})
	if elevated(old) and origin.distance_to(deck_point(w,a,old))>0.01:return []
	if elevated(old) and dest.z>0:
		if not elevated(target) or upper_blocked(to,rs) or dest.distance_to(deck_point(w,a,target))>0.01:return []
		return [w.Motor.pack3(origin),w.Motor.pack3(dest)]
	var ascend:=origin.z==0 and dest.z>0
	var descend:=origin.z>0 and dest.z==0
	if not ascend and not descend:return []
	var r:Dictionary=target if ascend else old
	if access_mode(w,a,r)=="" or (ascend and a.attached!="") or (descend and host!=a.attached):return []
	var upper:=dest if ascend else origin
	var ground:=origin if ascend else dest
	if upper.distance_to(deck_point(w,a,r))>0.01:return []
	var d:=Vector2(upper.x-ground.x,upper.y-ground.y).normalized()
	var ext:Vector3=w.SpatialMotion.core_volume(a)
	var room:=maxf(0.0,32.0-trunk(r).x-(ext.x if d.x!=0 else ext.y)-0.75)
	var offset:=0.0 if access_mode(w,a,r)=="ladder" else minf(10.0,room)
	var top:=ground+Vector3(d.x*offset,d.y*offset,upper.z)
	var raw:Array=[ground,top,upper]
	if descend:raw.reverse()
	return raw.map(func(v):return w.Motor.pack3(v))
static func access_mode(w,a:Dictionary,r:Dictionary)->String:
	if not elevated(r) or not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a):return ""
	var mode:String=TYPES[type_of(r)].get("access","")
	if mode=="ladder" and not (w.Profiles.capability(a,"climb") or (w.Profiles.has_part(a,"hand") and w.Profiles.has_part(a,"foot"))):return ""
	if mode=="perch" and not (w.Profiles.flies(a) or w.Profiles.capability(a,"climb")):return ""
	return mode
## Bounded local deck graph. Uses the supplied resource ledger, including on
## restore; topology is reconstructed, not accepted from an untrusted route.
static func cross_paths(w,a:Dictionary,origin:Vector2i,host:String,rs:Dictionary)->Dictionary:
	var first:Dictionary=rs.get(host,{})
	if access_mode(w,a,first)=="" or w.distance(origin,w.pos(first.cell))!=1:return {}
	var extent:Vector3=w.SpatialMotion.core_volume(a)
	if maxf(extent.x,extent.y)>15.5 or extent.z>60.0 or w.Profiles.Size.mass_kg(w,a)>250.0:return {}
	var start:Vector2i=w.pos(first.cell)
	var queue:Array=[start];var paths:Dictionary={start:[start]}
	var exits:Dictionary={};var i:=0
	while i<queue.size():
		var p:Vector2i=queue[i];i+=1
		var path:Array=paths[p]
		var r:=elevated_at(p,rs)
		for d in w.DIRS:
			var q:Vector2i=p+d
			if not w.inside(q) or q==origin:continue
			var next:=elevated_at(q,rs)
			if next.is_empty():
				if access_mode(w,a,r)!="" and not exits.has(q):exits[q]=path
			elif path.size()<6 and not paths.has(q) and not upper_blocked(q,rs):
				paths[q]=path+[q];queue.append(q)
	return exits
static func cross_goals(w,a:Dictionary,host:String)->Array:
	var origin:Vector2i=w.pos(a.cell)
	var paths:=cross_paths(w,a,origin,host,w.resources)
	var out:Array=[]
	for p in paths:
		if w.walkable(p):out.append(p)
	var forward:Vector2i=w.pos(w.resources[host].cell)-origin
	out.sort_custom(func(x,y):
		var dx:int=(x.x-origin.x)*forward.x+(x.y-origin.y)*forward.y;var dy:int=(y.x-origin.x)*forward.x+(y.y-origin.y)*forward.y
		if dx!=dy:return dx>dy
		var ox:int=w.distance(origin,x)-absi(dx);var oy:int=w.distance(origin,y)-absi(dy)
		return ox<oy if ox!=oy else w.key(x)<w.key(y))
	return out
static func cross_route(w,a:Dictionary,origin:Vector3,dest:Vector3,host:String,rs:Dictionary)->Array:
	if origin.z!=0.0 or dest.z!=0.0 or origin==dest:return []
	var from:=Vector2i(roundi(origin.x/32.0),roundi(origin.y/32.0))
	var to:=Vector2i(roundi(dest.x/32.0),roundi(dest.y/32.0))
	if origin.distance_to(Vector3(from.x*32,from.y*32,0))>0.001 or dest.distance_to(Vector3(to.x*32,to.y*32,0))>0.001:return []
	var path:Array=cross_paths(w,a,from,host,rs).get(to,[])
	if path.is_empty():return []
	var extent:Vector3=w.SpatialMotion.core_volume(a)
	var z:=32.0+extent.z+0.5
	var entry:Dictionary=rs[host]
	var exit:=elevated_at(path[-1],rs)
	var raw:Array=[origin]
	var first:Vector2i=path[0];var last:Vector2i=path[-1]
	var entry_dir:=Vector2(first-from);var exit_dir:=Vector2(last-to)
	for side in [[origin,entry_dir,entry],[dest,exit_dir,exit]]:
		var ground:Vector3=side[0];var d:Vector2=side[1];var r:Dictionary=side[2]
		var width:float=trunk(r).x
		var room:=maxf(0.0,32.0-width-(extent.x if d.x!=0 else extent.y)-0.75)
		var offset:=0.0 if access_mode(w,a,r)=="ladder" else minf(10.0,room)
		var top:=ground+Vector3(d.x*offset,d.y*offset,z)
		if ground==origin:raw.append(top)
		else:
			for p in path:raw.append(Vector3(p.x*32,p.y*32,z))
			raw.append(top);raw.append(dest)
	var result:Array=[]
	for point in raw:
		if result.is_empty() or w.Motor.unpack3(result[-1]).distance_to(point)>0.001:result.append(w.Motor.pack3(point))
	return result
static func near(w,r:Dictionary,at:Vector2i)->bool:
	return live(w,r) and w.inside(at) and w.distance(at,w.pos(r.cell))<=1
static func layer_allowed(w,p:Vector2i,item:String="")->bool:
	if not w.inside(p):return false
	var spec:Dictionary=TYPES.get(item,{})
	if spec.get("portal_gate",false):
		var portal:=portal_link(w,p)
		return not portal.is_empty() and portal.entry.open and portal.cave.portals.filter(func(e):return e.open).size()>1 and w.resource_at(p)=="" and w.walkable(p) and p!=w.player_obstacle
	if w.Caves.near_portal(w,p,2):return false
	if spec.get("cellar",false) and (not w.caves_enabled or new_cellar_id(w)=="" or not w.Caves.clear_surface(w,p)):return false
	if spec.get("nestbox",false) and adjacent_tree(w,p).is_empty():return false
	if spec.get("filter",false) and not w.DIRS.any(func(d):return w.Entities.liquid_at(w,p+d)):return false
	if water_cross(item):
		return w.water_cells.has(w.key(p)) and (w.Entities.water_depth(w,p)==1 or (spec.get("floating_support",false) and w.Entities.liquid_at(w,p))) and w.resource_at(p)=="" and p!=w.player_obstacle and p!=w.player_previous and w.DIRS.any(func(d):return w.inside(p+d) and not w.water_cells.has(w.key(p+d)) and w.walkable(p+d))
	if w.water_cells.has(w.key(p)):return false
	var primary:Dictionary=w.resources.get(w.resource_at(p),{})
	if not primary.is_empty() and (item=="" or not is_building(primary)):return false
	if item!="":
		if not layer_at(w,p,layer(item)).is_empty():return false
		if TYPES.get(item,{}).get("deck",false) and not elevated_at(p,w.resources).is_empty():return false
		if spec.get("furniture_support",false) and (not w.walkable(p) or p==w.player_obstacle or not body_clear(w,p)):return false
		if spec.get("mobile_platform",false) and not TYPES.get(type_of(layer_at(w,p,2)),{}).get("axis",false):return false
		if (roof_cover(item) or spec.has("shade") or spec.get("span_support",false)) and not roof_supported(w,p):return false
		if TYPES.get(item,{}).get("well",false) and spring_source(w,p).is_empty():return false
		# Nonblocking layers may be installed above/below furniture without
		# changing the body's ground collision.
		if layer(item)<2:return true
	if not w.walkable(p):return false
	if p==w.player_obstacle or p==w.player_previous:return false
	return true
static func safe_cell(w,p:Vector2i,item:String="")->bool:
	if not layer_allowed(w,p,item):return false
	if item!="" and layer(item)<2 and not water_cross(item):return true
	return body_clear(w,p)
static func body_clear(w,p:Vector2i)->bool:
	# Reject existing bodies and motor reservations, not just the logical cell.
	if not w.SpatialMotion.player_clear(w,p,p):return false
	if "detailed_records" in w:
		# Archived production may not build over a currently materialized
		# resident or its active motion reservation.
		for a in w.detailed_records.values():
			if not w.visible_body(a):continue
			if w.distance(w.pos(a.cell),p)<=2:return false
	for a in w.animals.values():
		if not w.visible_body(a):continue
		if not a.get("rt_walk",{}).is_empty() and w.distance(w.pos(a.cell),p)<=2:return false
		var route:Array=a.get("rt_space",{}).get("route",[])
		for i in range(1,route.size()):
			var f:=Vector2(float(route[i-1][0]),float(route[i-1][1]))
			var t:=Vector2(float(route[i][0]),float(route[i][1]))
			if Geometry2D.get_closest_point_to_segment(Vector2(p)*32,f,t).distance_to(Vector2(p)*32)<48:return false
	return true
static func worker_ready(w,a:Dictionary,p:Vector2i,at:Vector2i,owner:String="trainer:player")->bool:
	if not w.Trainer.owned(a,owner) or not w.Profiles.mobile(a) or w.Profiles.airborne(a) or a.attached!="" or a.energy<8 or a.hunger>=65 or a.thirst>=65:return false
	if w.Defense.active(a) or not w.Defense.grounded(a) or w.duel_of(a.uid)!="" or w.rampage_ids.has(a.uid) or a.has("material_job") or a.has("material_carry") or a.has("meat_carry") or a.has("bird_hunt") or a.has("caught_by"):return false
	var here:Vector2i=w.pos(a.cell)
	if here==p or w.distance(here,p)!=1 or w.distance(here,at)>3:return false
	if w.Motor.point(a).distance_to(Vector2(p)*32.0)>48.0:return false
	return w.Profiles.has_part(a,"claw") or w.Profiles.has_part(a,"talon") or (w.Profiles.has_part(a,"wrap") and w.Profiles.Size.mass_kg(w,a)>=4.0)
static func worker(w,p:Vector2i,at:Vector2i,owner:String="trainer:player")->Dictionary:
	for uid in w.Trainer.team(w,owner):
		var a:Dictionary=w.animals[uid]
		if worker_ready(w,a,p,at,owner):return a
	return {}
static func pay_worker(w,a:Dictionary,p:Vector2i,action:String,cost:float)->void:
	var before:float=a.energy
	w.Profiles.Size.pay_energy(a,maxf(0.0,before-cost))
	var d:Vector2i=p-w.pos(a.cell)
	a.direction=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	a.activity="rodent_nibble" if w.Profiles.rodent(a) else "rest"
	w.event("building_team_work",a.uid,{"action":action,"cell":w.xy(p),"energy_before":before,"energy_after":a.energy})
static func place(w,needs:Dictionary,item:String,p:Vector2i,at:Vector2i,assist:bool=false,owner:String="trainer:player")->bool:
	var upstairs:=actor_upper(w,owner)
	if w.biology_pending() or not TYPES.has(item) or not w.inside(at) or w.distance(at,p)>1 or (at==p and layer(item)==2):return false
	if upstairs:
		if assist or not upper_place_allowed(w,p,item):return false
	elif not safe_cell(w,p,item):return false
	var helper:Dictionary=worker(w,p,at,owner) if assist else {}
	if assist and helper.is_empty():return false
	var energy:=2.0 if helper.is_empty() else 0.5
	var bag=w.Trainer.bag(w,owner)
	if bag==null or not bag.remove(item) or not S.spend(needs,energy):return false
	var id:=id_at(p)+":upper" if upstairs else placement_id(w,p,item)
	w.add_resource(id,"structure",p,1)
	w.resources[id].building={"type":item,"hp":int(TYPES[item].hp),"open":false,"fuel_until":0,"storage":{}}
	if TYPES[item].get("portal_gate",false):w.resources[id].building.open=true
	if TYPES[item].get("cellar",false):
		var cid:=new_cellar_id(w)
		var c:Dictionary=w.Caves.make(cid,"mountain",[w.xy(p)])
		c.tiles.clear()
		w.Caves.room(c,Rect2i(5,13,5,5),"storage",96)
		w.Caves.corridor(c,Vector2i(7,17),Vector2i(7,18),96)
		c.created=w.minute;c.last_used=w.minute
		w.caves[cid]=c
		w.event("building_cellar_created","",{"id":id,"cave":cid})
	if water_capacity(item)>0:w.resources[id].building.water=0
	if TYPES[item].has("work_capacity"):w.resources[id].building.work=0
	if hourly_state(item) or periodic_production(item) or scheduled_facility(item):w.resources[id].building.work_at=w.minute
	if TYPES[item].get("rain_collect",false):w.Entities.soil_at(w,p)
	for field in process_fields(item):w.resources[id].building[field]=false if field=="signal_prev" else 0
	var role:String=TYPES[item].get("power","")
	if role!="":
		var electrical:Dictionary=w.resources[id].building
		electrical.power_at=w.minute
		if role=="battery":electrical.charge=0
		if role=="switch":electrical.enabled=true
		if role=="load":electrical.powered_until=0
		power_invalidate(w,w.resources[id])
	w.trainers[owner].bag=bag.snapshot()
	w._rebuild_geometry()
	if not helper.is_empty():pay_worker(w,helper,p,"build",4.0)
	w.event("player_built" if owner==w.Trainer.PLAYER else "human_built","",{"owner":owner,"id":id,"item":item,"cell":w.xy(p),"energy":energy,"helper":helper.get("uid","")})
	return true
static func duration(item:String)->int:
	return int(TYPES.get(item,{}).get("duration",0))
static func storage_capacity(item:String)->int:
	return int(TYPES.get(item,{}).get("storage_capacity",0))
static func lit(w,r:Dictionary)->bool:return duration(type_of(r))>0 and int(r.building.fuel_until)>w.minute
static func visual_lit(w,r:Dictionary)->bool:return (lit(w,r) and power_role(r)!="source" and not TYPES.get(type_of(r),{}).has("process")) or (TYPES.get(type_of(r),{}).get("signal_lamp",false) and power_active(w,r))
static func sleep_bonus(r:Dictionary)->float:
	return float(TYPES.get(type_of(r),{}).get("sleep_bonus",1.0))
static func rest_bonus(r:Dictionary)->float:
	return float(TYPES.get(type_of(r),{}).get("rest_bonus",1.0))
static func art(r:Dictionary,now:int)->String:
	var id:=type_of(r)
	if TYPES.get(id,{}).has("enabled_art") and r.building.get("enabled",false):return str(TYPES[id].enabled_art)
	if TYPES.get(id,{}).has("axis_art") and setting(r).direction.y!=0:return str(TYPES[id].axis_art)
	if gate(id) and r.building.open:return str(TYPES[id].open_art)
	if TYPES.get(id,{}).has("closed_art"):return str(TYPES[id].closed_art)
	if TYPES.get(id,{}).has("lit_art") and int(r.building.fuel_until)>now:return TYPES[id].lit_art
	return TYPES.get(id,{}).get("art","")
static func texture(name:String)->Texture2D:
	if name=="":return null
	if not textures.has(name):
		var path:String="res://runtime/pokemon_art/items/"+name.trim_prefix("item:")+".png" if name.begins_with("item:") else ("res://runtime/ecology/data/" if name.begins_with("env17_") else ART)+name+".png"
		var im:=Image.load_from_file(ProjectSettings.globalize_path(path))
		if im!=null and not im.is_empty():textures[name]=ImageTexture.create_from_image(im)
	return textures.get(name)
static func station_matches(r:Dictionary,item:String)->bool:
	var t:=type_of(r)
	return t!="" and item!="" and (t==item or TYPES.get(t,{}).get("station","")==item)
static func station_catalog(w,center:Vector2i,radius:int)->Dictionary:
	var out:Dictionary={}
	for id in w.indexed_resource_ids("structure",center,radius):
		var r:Dictionary=w.resources[id];var item:=type_of(r)
		if item=="" or upper(r):continue
		var d:int=w.distance(center,w.pos(r.cell))
		if d>radius:continue
		var keys:Array=[item]
		var alias:String=TYPES.get(item,{}).get("station","")
		if alias!="" and alias!=item:keys.append(alias)
		for key in keys:
			var remaining:=maxi(0,int(r.building.fuel_until)-w.minute)
			if out.has(key):
				var prior:Dictionary=out[key]
				if (prior.remaining>0 and remaining==0) or ((prior.remaining>0)==(remaining>0) and prior.distance<=d):continue
			out[key]={"distance":d,"remaining":remaining,"uid":id}
	return out
static func nearby(w,at:Vector2i,item:String)->Dictionary:
	var fallback:Dictionary={}
	for d in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		var r:Dictionary=w.resources.get(w.resource_at(at+d),{})
		var t:=type_of(r)
		if not station_matches(r,item):continue
		if duration(t)==0:return r
		if fallback.is_empty() or int(r.building.fuel_until)>int(fallback.building.fuel_until):fallback=r
	return fallback
static func craft_factor(w,at:Vector2i,owner:String="trainer:player")->float:
	var factor:=1.0
	for d in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		var r:Dictionary=upper_at(at+d,w.resources) if actor_upper(w,owner) else w.resources.get(w.resource_at(at+d),{})
		factor=minf(factor,float(TYPES.get(type_of(r),{}).get("craft_factor",1.0)))
	return factor
static func boundary(w,p:Vector2i)->bool:
	var r:Dictionary=w.resources.get(w.resource_at(p),{})
	return bool(TYPES.get(type_of(r),{}).get("boundary",false)) and not r.building.get("open",false)
static func roof_cover(t:String)->bool:return TYPES.get(t,{}).get("roof_cover",false)
static func portal_link(w,p:Vector2i)->Dictionary:
	for c in w.caves.values():
		for e in c.portals:
			if not e.get("aquatic",false) and w.pos(e.surface)==p:return {"cave":c,"entry":e}
	return {}
static func new_cellar_id(w)->String:
	for i in range(95,-1,-1):
		var id:="cave:mountain:local_%02d"%i
		if not w.caves.has(id):return id
	return ""
static func adjacent_tree(w,p:Vector2i)->Dictionary:
	for d in w.DIRS:
		var r:Dictionary=w.resources.get(w.resource_at(p+d),{})
		if r.get("kind","")=="tree" and r.get("environment",{}).get("health",0)>0:return r
	return {}
static func light_path_clear(w,origin:Vector2i,target:Vector2i)->bool:
	var delta:=target-origin
	var steps:=maxi(absi(delta.x),absi(delta.y))
	var prior:=origin
	for i in range(1,steps+1):
		var v:=Vector2(origin).lerp(Vector2(target),float(i)/float(steps))
		var p:=Vector2i(roundi(v.x),roundi(v.y))
		if p.x!=prior.x and p.y!=prior.y and boundary(w,Vector2i(p.x,prior.y)) and boundary(w,Vector2i(prior.x,p.y)):return false
		if p!=target and boundary(w,p):return false
		prior=p
	return true
static func rooms(w)->Dictionary:
	if w.has_meta("building_rooms"):return w.get_meta("building_rooms")
	var roofs:Dictionary={};var heat:Dictionary={};var windows:Array=[];var lights:Dictionary={}
	for id in w.resource_kind_index.get("structure",[]):
		var r:Dictionary=w.resources.get(id,{})
		var typ:=type_of(r)
		if TYPES.get(typ,{}).has("daylight"):windows.append(r)
		if (duration(typ)>0 and TYPES[typ].get("power","")!="source" and not TYPES[typ].has("process")) or TYPES.get(typ,{}).get("signal_lamp",false):
			var center:Vector2i=w.pos(r.cell)
			for y in range(-4,5):
				for x in range(-4,5):
					var dist:=absi(x)+absi(y)
					if dist>4:continue
					var q:=center+Vector2i(x,y)
					if not w.inside(q) or not light_path_clear(w,center,q):continue
					if not lights.has(q):lights[q]=[]
					lights[q].append([id,0.85/(1.0+0.5*dist)])
		if roof_cover(typ):
			var p:Vector2i=w.pos(r.cell)
			if not boundary(w,p):roofs[p]=true
		elif TYPES.get(type_of(r),{}).get("heat",false) or TYPES.get(typ,{}).has("thermal") or TYPES.get(typ,{}).has("airflow") or TYPES.get(typ,{}).has("solar_thermal"):
			var p:Vector2i=w.pos(r.cell)
			for y in range(-2,3):
				for x in range(-2,3):
					if absi(x)+absi(y)>2:continue
					var q:=p+Vector2i(x,y)
					if not w.inside(q) or not light_path_clear(w,p,q):continue
					if not heat.has(q):heat[q]=[]
					heat[q].append([id,3.0/float(1+absi(x)+absi(y))])
	var seen:Dictionary={};var result:Dictionary={}
	for seed in roofs:
		if seen.has(seed):continue
		var queue:Array=[seed];seen[seed]=true
		var closed:=true;var i:=0
		while i<queue.size():
			var p:Vector2i=queue[i];i+=1
			for d in w.DIRS:
				var n:Vector2i=p+d
				if not w.inside(n):closed=false;continue
				if boundary(w,n):continue
				if not roofs.has(n):closed=false;continue
				if not seen.has(n):seen[n]=true;queue.append(n)
		if closed:
			for p in queue:result[p]=seed
	w.set_meta("building_rooms",result)
	w.set_meta("building_heat_sites",heat)
	var vents:Dictionary={}
	for id in w.resource_kind_index.get("structure",[]):
		var r:Dictionary=w.resources.get(id,{})
		var rate:float=TYPES.get(type_of(r),{}).get("ventilation",0.0)
		if rate<=0:continue
		var p:Vector2i=w.pos(r.cell);var touched:Dictionary={}
		for d in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
			var q:Vector2i=p+d
			if result.has(q):touched[result[q]]=true
		for room in touched:vents[room]=minf(0.8,float(vents.get(room,0.0))+rate)
	w.set_meta("building_ventilation",vents)
	# Multi-source bounded flood fill over the existing room partition.
	# Window rays cannot leak through an opaque wall into another room.
	var daylight:Dictionary={};var lit_cells:Array=[]
	for window in windows:
		var p:Vector2i=w.pos(window.cell)
		var exposed:=false
		for d in w.DIRS:
			var q:Vector2i=p+d
			if w.inside(q) and not boundary(w,q) and not roofs.has(q):exposed=true;break
		if not exposed:continue
		for d in w.DIRS:
			var q:Vector2i=p+d
			if not result.has(q):continue
			var intensity:float=TYPES[type_of(window)].daylight
			if intensity<=float(daylight.get(q,0.16)):continue
			daylight[q]=intensity;lit_cells.append(q)
	var cursor:=0
	while cursor<lit_cells.size():
		var p:Vector2i=lit_cells[cursor];cursor+=1
		var intensity:=float(daylight[p])-0.22
		if intensity<=0.16:continue
		for d in w.DIRS:
			var q:Vector2i=p+d
			if not result.has(q) or result[q]!=result[p] or intensity<=float(daylight.get(q,0.16)):continue
			daylight[q]=intensity;lit_cells.append(q)
	w.set_meta("building_daylight",daylight)
	w.set_meta("building_light_sites",lights)
	return result
static func indoor(w,p:Vector2i)->bool:
	return rooms(w).has(p)
static func daylight_factor(w,p:Vector2i)->float:
	if w.resource_kind_index.get("structure",[]).is_empty():return 1.0
	var screen:=layer_at(w,p,2)
	if TYPES.get(type_of(screen),{}).has("closed_shade") and not screen.building.open:return float(TYPES[type_of(screen)].closed_shade)
	var overlay:=layer_at(w,p,0)
	if TYPES.get(type_of(overlay),{}).has("shade"):return float(TYPES[type_of(overlay)].shade)
	if not rooms(w).has(p):return 0.70 if not layer_at(w,p,0).is_empty() else 1.0
	return float(w.get_meta("building_daylight",{}).get(p,0.16))
static func local_light(w,p:Vector2i,at:int=-1,exclude_indicators:bool=false)->float:
	var brightness:float=w.Climate.light(w,at)
	if w.resource_kind_index.get("structure",[]).is_empty():return brightness
	brightness*=daylight_factor(w,p)
	var room:Dictionary=rooms(w)
	var now:int=w.minute if at<0 else at
	for entry in w.get_meta("building_light_sites",{}).get(p,[]):
		var r:Dictionary=w.resources.get(entry[0],{})
		if not r.is_empty() and (int(r.building.fuel_until)>now or (not exclude_indicators and TYPES[type_of(r)].get("signal_lamp",false) and power_active(w,r,now))) and room.get(p)==room.get(w.pos(r.cell)):
			brightness+=float(entry[1])
	return clampf(brightness,0.0,1.0)
static func local_temperature(w,p:Vector2i,outside:float,at:int=-1)->float:
	if w.resource_kind_index.get("structure",[]).is_empty():return outside
	var inside_room:=indoor(w,p)
	var t:=lerpf(outside,float(w.Climate.daily(w,at).temperature),0.65) if inside_room else outside
	var now:int=w.minute if at<0 else at
	var airflow:=0.0
	# Bounded local search only when constructed objects exist.
	var room:Dictionary=rooms(w)
	for entry in w.get_meta("building_heat_sites",{}).get(p,[]):
		var r:Dictionary=w.resources.get(entry[0],{})
		if TYPES.get(type_of(r),{}).get("heat",false) and int(r.building.fuel_until)>now and room.get(p)==room.get(w.pos(r.cell)):t+=float(entry[1])
		if TYPES.get(type_of(r),{}).has("solar_thermal") and room.get(p)==room.get(w.pos(r.cell)):
			t+=float(TYPES[type_of(r)].solar_thermal)*float(entry[1])/3.0*w.Climate.light(w,now)*daylight_factor(w,w.pos(r.cell))
		if power_active(w,r,now) and room.get(p)==room.get(w.pos(r.cell)):
			var spec:Dictionary=TYPES[type_of(r)]
			t+=float(spec.get("thermal",0))*float(entry[1])/3.0
			airflow+=float(spec.get("airflow",0))*float(entry[1])/3.0
	if t>20.0:t-=minf(t-20.0,airflow)
	if inside_room:t=lerpf(t,outside,float(w.get_meta("building_ventilation",{}).get(room[p],0.0)))
	elif TYPES.get(type_of(layer_at(w,p,0)),{}).has("shade"):t-=3.0*w.Climate.light(w,at)
	return clampf(t,outside-18.0,outside+18.0)
static func gate(t:String)->bool:return TYPES.get(t,{}).has("open_art")
static func surface_cost(w,p:Vector2i)->float:
	var base:=float(TYPES.get(type_of(layer_at(w,p,1)),{}).get("move_cost",1.0))
	return base/maxf(0.1,float(TYPES.get(type_of(layer_at(w,p,2)),{}).get("contact_speed",1.0)))
static func contact(w,a:Dictionary,r:Dictionary)->bool:
	var typ:=type_of(r)
	if not TYPES.has(typ) or not TYPES[typ].has("trigger_damage") or upper(r) or not a.alive or a.is_egg or a.hp<=0:return false
	if int(r.building.hp)!=int(TYPES[typ].hp):return false
	if w.pos(r.cell)!=w.pos(a.cell) or a.attached!="" or a.has("underground") or w.Profiles.airborne(a):return false
	r.building.hp=1
	w.Vitals.harm(w,a,float(TYPES[typ].trigger_damage))
	w.event("building_trap_triggered",a.uid,{"id":r.id,"cell":r.cell.duplicate(),"hp":r.building.hp})
	return true
static func water_capacity(t:String)->int:return int(TYPES.get(t,{}).get("water_capacity",0))
static func spring_source(w,p:Vector2i)->Dictionary:
	var fallback:Dictionary={}
	for d in w.DIRS:
		var r:Dictionary=w.resources.get(w.resource_at(p+d),{})
		if r.get("kind","")!="spring":continue
		if int(r.stock)>0:return r
		if fallback.is_empty():fallback=r
	return fallback
static func hydraulic_node(t:String)->bool:
	var row:Dictionary=TYPES.get(t,{})
	return water_capacity(t)>0 or row.get("pipe",false) or row.get("drain",false)
static func hydraulic_pass(r:Dictionary)->bool:
	return hydraulic_node(type_of(r)) and (not TYPES.get(type_of(r),{}).get("sluice",false) or r.building.open)
## One topology traversal for every channel. The channel supplies only its
## admission rule; callers own their actual resource settlement.
static func connected(w,start:Dictionary,admit:Callable,expand:Callable=Callable(),edge:Callable=Callable())->Dictionary:
	if not live(w,start) or not admit.call(start):return {}
	var queue:Array=[start];var distances:Dictionary={start.id:0};var i:=0
	while i<queue.size():
		var node:Dictionary=queue[i];i+=1
		if node.id!=start.id and expand.is_valid() and not expand.call(node):continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(node.cell)+d
			if not w.inside(q):continue
			var peer:=upper_at(q,w.resources) if upper(node) else layer_at(w,q,2)
			if peer.is_empty() or distances.has(peer.id) or not admit.call(peer):continue
			if edge.is_valid() and not edge.call(node,peer,d):continue
			distances[peer.id]=int(distances[node.id])+1;queue.append(peer)
	return distances
static func network_stores(w,r:Dictionary)->Array:
	var out:Array=[]
	var t:=type_of(r)
	if not live(w,r) or not hydraulic_pass(r):return out
	# Only topology is cached. Every debit reads the live authoritative
	# reservoir. Geometry rebuild already invalidates topology on placement,
	# destruction, migration and restore. No independent simulation clock.
	var cache:Dictionary=w.get_meta("building_water_components",{})
	if cache.get("epoch",-1)!=w.native_ground_static_epoch:
		cache={"epoch":w.native_ground_static_epoch,"nodes":{}}
		w.set_meta("building_water_components",cache)
	var nodes:Dictionary=cache.nodes
	if not nodes.has(r.id):
		var component:=connected(w,r,hydraulic_pass)
		var stores:Array=component.keys().filter(func(id):return water_capacity(type_of(w.resources[id]))>0)
		stores.sort()
		for id in component:nodes[id]=stores
	# Local storage first, then stable ID order; a shared reservoir appears
	# exactly once even in a loop or when reached by multiple paths.
	if water_capacity(t)>0:out.append(r)
	for id in nodes[r.id]:
		if id!=r.id:out.append(w.resources[id])
	return out
static func network_water(w,r:Dictionary)->int:
	return water_total(network_stores(w,r))
static func water_total(stores:Array)->int:
	var n:=0
	for store in stores:n+=int(store.building.water)
	return n
static func network_room(stores:Array)->int:
	var n:=0
	for store in stores:n+=water_capacity(type_of(store))-int(store.building.water)
	return n
## Signed stock operation: positive deposits, negative withdrawals.
## Both electricity and water retain their existing canonical fields.
## Returns the signed remainder, so overflow is never silently created.
static func stock_delta(stores:Array,field:String,n:int,capacity:Callable)->int:
	for store in stores:
		var before:int=store.building[field]
		var after:=clampi(before+n,0,int(capacity.call(type_of(store))))
		store.building[field]=after;n-=after-before
		if n==0:break
	return n
static func network_debit(stores:Array,n:int)->int:
	return n+stock_delta(stores,"water",-n,water_capacity)
static func network_credit(stores:Array,n:int)->int:
	return n-stock_delta(stores,"water",n,water_capacity)
## One tile of water column at full capacity, on the authoritative terrain.
## Water remains integer stock; no duplicate pipe inventory.
static func water_head(w,r:Dictionary)->float:
	var capacity:=water_capacity(type_of(r))
	return float(w.Entities.Heightfield.height(w,w.pos(r.cell)))/32.0+float(r.building.water)/float(capacity) if capacity>0 else 0.0
static func hydraulic_distance(w,source:Dictionary,target:Dictionary)->int:
	return int(connected(w,source,hydraulic_pass).get(target.id,-1))
static func flow_hourly(w)->void:
	# Existing native and dormant resource clocks call this once per hour.
	# One conservative flux per component; never run per actor/frame.
	var seen:Dictionary={}
	for id in w.resource_kind_index.get("structure",[]):
		if seen.has(id):continue
		var r:Dictionary=w.resources.get(id,{})
		if water_capacity(type_of(r))<=0:continue
		var stores:=network_stores(w,r)
		if stores.size()<2:continue
		stores.sort_custom(func(a,b):return str(a.id)<str(b.id))
		var high:Dictionary={};var low:Dictionary={}
		for store in stores:
			seen[store.id]=true
			# An empty uphill tank cannot supply water; a full downhill one cannot receive it.
			if int(store.building.water)>0 and (high.is_empty() or water_head(w,store)>water_head(w,high)):high=store
			if int(store.building.water)<water_capacity(type_of(store)) and (low.is_empty() or water_head(w,store)<water_head(w,low)):low=store
		if high.is_empty() or low.is_empty():continue
		var difference:=water_head(w,high)-water_head(w,low)
		if difference<=0.0:continue
		var a:=water_capacity(type_of(high));var b:=water_capacity(type_of(low))
		var distance:=hydraulic_distance(w,high,low)
		if distance<=0:continue
		# Path resistance scales with length. Bound the flux by equilibrium,
		# actual source water and destination room to prevent oscillation.
		var equilibrium:=floori(difference/(1.0/float(a)+1.0/float(b))+0.000001)
		var rate:=maxi(1,floori(24.0*difference/float(distance)))
		var amount:=mini(equilibrium,mini(rate,mini(int(high.building.water),b-int(low.building.water))))
		if amount<=0:continue
		high.building.water-=amount;low.building.water+=amount
		w.event("building_water_flow","",{"from":high.id,"to":low.id,"amount":amount,"distance":distance,"head":difference})
	facility_hourly(w)
## Finite electricity ledger; one connected-component settlement per hour.
static func power_role(r:Dictionary)->String:
	return str(TYPES.get(type_of(r),{}).get("power",""))
static func power_connected(r:Dictionary)->bool:
	return not upper(r) and power_role(r)!="" and (power_role(r)!="switch" or r.building.enabled)
static func power_active(w,r:Dictionary,at:int=-1)->bool:
	var now:int=w.minute if at<0 else at
	return power_role(r)=="load" and int(r.building.power_at)<=now and int(r.building.powered_until)>now
## Convert an existing, finite environment channel into stored electricity.
## Paid skill residuals and weather use the same ambient ledger. Game-unit
## conversion is explicit; no direct dependence on a particular move ID.
static func capture_ambient(w,r:Dictionary)->int:
	var spec:Dictionary=TYPES.get(type_of(r),{}).get("ambient_capture",{})
	if not live(w,r) or spec.is_empty() or power_role(r)!="battery" or w.ambient_energy.is_empty():return 0
	var ratio:int=spec.ratio
	var limit:=mini(int(spec.limit),int(TYPES[type_of(r)].charge_capacity)-int(r.building.charge))
	var taken:=0
	for d in [Vector2i.ZERO]+w.DIRS:
		if taken>=limit:break
		var p:Vector2i=w.pos(r.cell)+d
		if not w.inside(p):continue
		var n:=mini(limit-taken,floori(float(w.AmbientTransport.amount(w,p,spec.channel))/ratio))
		if n<=0:continue
		var amount:=n-stock_delta([r],"charge",n,func(t):return int(TYPES[t].charge_capacity))
		if amount<=0:continue
		w.AmbientTransport.add(w,p,spec.channel,-amount*ratio)
		var sink:="ambient_"+str(spec.channel)+"_sink"
		w.totals[sink]=int(w.totals.get(sink,0))+amount*ratio
		taken+=amount
		w.event("building_energy_captured","",{"id":r.id,"cell":w.xy(p),"channel":spec.channel,"input":amount*ratio,"charge":amount})
	if w.ambient_energy.is_empty():w.ambient_minute=-1
	return taken
static func power_invalidate(w,start:Dictionary)->void:
	# A topology edit only affects the connected component it touches.
	# Call before opening a closed circuit or removing a node, and after reconnecting.
	for id in connected(w,start,power_connected):
		var r:Dictionary=w.resources[id]
		if power_role(r)=="load":r.building.powered_until=0
static func power_hourly(w)->void:
	var seen:Dictionary={};var actions:Array=[];var drives:Array=[]
	for id in w.resource_kind_index.get("structure",[]):
		var first:Dictionary=w.resources.get(id,{})
		if seen.has(id) or not power_connected(first):continue
		var nodes:Array=[]
		for member in connected(w,first,power_connected):
			seen[member]=true;nodes.append(w.resources[member])
		if nodes.any(func(n):return int(n.building.power_at)>=w.minute):continue
		nodes.sort_custom(func(a,b):return str(a.id)<str(b.id))
		var supply:=0;var stored:=0;var batteries:Array=[];var consumers:Array=[]
		for r in nodes:
			var role:=power_role(r);var spec:Dictionary=TYPES[type_of(r)];var b:Dictionary=r.building
			if role=="source" and spec.get("ambient_power","")=="light":
				var elapsed:=clampi(w.minute-int(b.power_at),0,60)
				var solar:=float(w.Climate.light(w,w.minute-int(elapsed/2)))*daylight_factor(w,w.pos(r.cell))
				supply+=floori(float(spec.generate)*solar*float(elapsed)/60.0)
			elif role=="source" and int(b.fuel_until)>0:
				var start:=maxi(maxi(int(b.power_at),w.minute-60),int(b.fuel_until)-duration(type_of(r)))
				var minutes:=maxi(0,mini(w.minute,int(b.fuel_until))-start)
				supply+=floori(float(spec.generate)*minutes/60.0)
			elif role=="battery":
				capture_ambient(w,r)
				batteries.append(r);stored+=int(b.charge)
			elif role=="load":
				consumers.append(r);b.powered_until=0
			b.power_at=w.minute
		var available:=supply+stored;var spent:=0
		for r in consumers:
			var demand:int=TYPES[type_of(r)].demand
			if available-spent<demand:continue
			spent+=demand;r.building.powered_until=w.minute+60
			if TYPES[type_of(r)].get("actuator",false) or TYPES[type_of(r)].get("signal_output",false):actions.append(r)
			if TYPES[type_of(r)].has("drive_force"):drives.append(r)
		var net:=stock_delta(batteries,"charge",supply-spent,func(t):return int(TYPES[t].charge_capacity))
		if supply>0 or spent>0:w.event("building_power_settled","",{"generated":supply,"consumed":spent,"stored_before":stored,"stored_after":stored+supply-spent-maxi(0,net),"spill":maxi(0,net)})
	sample_counters(w)
	for actuator in actions:
		automate(w,actuator,true)
	for drive in drives:
		if power_active(w,drive):mechanical_run(w,drive,int(TYPES[type_of(drive)].demand),float(TYPES[type_of(drive)].drive_force))
## Conditions and commands are independent of specific building IDs.
static func measure(w,p:Vector2i,metric:String,exclude_indicators:bool=false)->float:
	match metric:
		"light":return local_light(w,p,-1,exclude_indicators)
		"temperature":return local_temperature(w,p,w.Climate.air_temperature(w))
		"pressure":
			var total:=0.0;var tables:Array=[w.animals]
			if "detailed_records" in w:tables.append(w.detailed_records)
			for table in tables:
				for a in table.values():
					if not w.visible_body(a) or a.has("underground") or a.attached!="":continue
					var point:Vector3=w.Motor.point3(w,a)
					if point.z>1.0 or Vector2i(roundi(point.x/32.0),roundi(point.y/32.0))!=p:continue
					total+=float(w.Profiles.Size.mass_kg(w,a))
			return total
		"liquid_level":
			var level:=-1.0
			for d in w.DIRS:
				var r:=layer_at(w,p+d,2);var cap:=water_capacity(type_of(r))
				if cap>0:level=maxf(level,float(r.building.water)/float(cap))
			return NAN if level<0 else level
		"carrier_present":
			for d in w.DIRS:
				if TYPES.get(type_of(layer_at(w,p+d,0)),{}).get("mobile_platform",false):return 1.0
			return 0.0
		"moisture":
			var lowest:=INF
			for d in w.DIRS:
				if not w.inside(p+d):continue
				var soil:Dictionary=w.Entities.soil_at(w,p+d)
				if not soil.is_empty():lowest=minf(lowest,float(soil.moisture))
			return lowest if is_finite(lowest) else NAN
	return NAN
static func condition(w,p:Vector2i,rule:Dictionary,exclude_indicators:bool=false)->bool:
	var value:=float(w.minute%int(rule.period)) if rule.get("metric","")=="clock" and rule.has("period") else measure(w,p,str(rule.get("metric","")),exclude_indicators)
	if not is_finite(value):return false
	# Exact same pure conditional interpreter as free skills.
	return w.Realtime.Program.VM.Flow.matches({"op":"gte" if rule.op=="ge" else "lte","metric":rule.metric,"value":rule.value},{rule.metric:value})
static func control(w,r:Dictionary,command:String,value:bool,at:Vector2i=Vector2i(-1,-1))->bool:
	if not live(w,r):return false
	if command=="switch" and power_role(r)=="switch":
		if r.building.enabled==value:return false
		if r.building.enabled:power_invalidate(w,r)
		r.building.enabled=value
		if value:power_invalidate(w,r)
		return true
	if command!="gate" or not gate(type_of(r)) or r.building.open==value:return false
	var p:Vector2i=w.pos(r.cell)
	var portal:Dictionary={}
	if TYPES[type_of(r)].get("portal_gate",false):
		portal=portal_link(w,p)
		if portal.is_empty() or (not value and portal.cave.portals.filter(func(e):return e.open).size()<=1):return false
	if not value and (TYPES[type_of(r)].solid or water_cross(type_of(r))) and (p==at or p==w.player_obstacle or not body_clear(w,p)):return false
	r.building.open=value
	if not portal.is_empty():portal.entry.open=value
	w._rebuild_geometry()
	return true
static func signal_value(w,r:Dictionary,visited:Dictionary={},exclude_indicators:bool=false)->bool:
	var spec:Dictionary=TYPES.get(type_of(r),{})
	if not live(w,r) or visited.has(r.id):return false
	if spec.get("manual_signal",false):return r.building.enabled
	if not spec.get("sensor",false) or not power_active(w,r):return false
	if spec.get("process","")=="count":return int(r.building.count)>=int(setting(r).threshold)
	if not spec.get("signal_logic",false):return condition(w,w.pos(r.cell),setting(r),exclude_indicators)
	# Logic inputs are direct neighbours; explicit ports prevent feedback via wires.
	var branch:=visited.duplicate();branch[r.id]=true
	var values:Array=[]
	for d in w.DIRS:
		var peer:=layer_at(w,w.pos(r.cell)+d,2);var row:Dictionary=TYPES.get(type_of(peer),{})
		if peer.is_empty() or branch.has(peer.id) or not (row.get("sensor",false) or row.get("manual_signal",false)):continue
		# Do not recursively connect undirected logic gates to each other.
		if row.get("signal_logic",false):continue
		values.append(signal_value(w,peer,branch,exclude_indicators))
	if values.is_empty():return false
	match setting(r).logic:
		"all":return values.all(func(v):return v)
		"any":return values.any(func(v):return v)
		"not":return values.size()==1 and not values[0]
	return false
static func automate(w,actuator:Dictionary,exclude_indicators:bool=false)->void:
	if not power_active(w,actuator):return
	var p:Vector2i=w.pos(actuator.cell);var sensed:=false
	for id in connected(w,actuator,signal_node,signal_relay):
		if signal_value(w,w.resources[id],{},exclude_indicators):sensed=true;break
	if TYPES[type_of(actuator)].get("signal_output",false):
		if not sensed:actuator.building.powered_until=0
		elif TYPES[type_of(actuator)].get("signal_alarm",false):w.event("building_alarm","",{"id":actuator.id,"cell":actuator.cell})
		return
	var cmd:=setting(actuator)
	if TYPES[type_of(actuator)].get("feedback",false):
		var v:=measure(w,p,cmd.metric,exclude_indicators)
		if not is_finite(v) or (v>float(cmd.low) and v<float(cmd.high)):return
		cmd={"command":"gate","value":v<=float(cmd.low)}
	elif not sensed:return
	for d in w.DIRS:
		if not power_active(w,actuator):break
		for l in [2,1]:
			var r:=layer_at(w,p+d,l)
			if control(w,r,cmd.command,cmd.value):
				w.event("building_actuated","",{"id":actuator.id,"target":r.id,"command":cmd.command,"open":cmd.value})
static func signal_relay(r:Dictionary)->bool:
	return power_connected(r) and power_role(r) in ["wire","switch"]
static func signal_node(r:Dictionary)->bool:
	var spec:Dictionary=TYPES.get(type_of(r),{})
	return signal_relay(r) or (not upper(r) and (spec.get("sensor",false) or spec.get("actuator",false) or spec.get("signal_output",false) or spec.get("manual_signal",false)))
static func mechanical_relay(r:Dictionary)->bool:
	var spec:Dictionary=TYPES.get(type_of(r),{})
	return not upper(r) and spec.has("transmission") and (not spec.get("mechanical_disconnect",false) or r.building.open) and (not spec.get("mechanical_brake",false) or not r.building.open)
static func mechanical_node(r:Dictionary)->bool:
	var spec:Dictionary=TYPES.get(type_of(r),{})
	return not upper(r) and (mechanical_relay(r) or spec.has("drive_force") or spec.get("irrigate",false) or spec.get("pump",false) or spec.get("mechanical_brake",false))
static func mechanical_edge(a:Dictionary,b:Dictionary,d:Vector2i)->bool:
	for i in range(2):
		var r:=a if i==0 else b
		if not TYPES.get(type_of(r),{}).get("axis",false):continue
		var config:=setting(r);var axis:Vector2i=config.direction
		var port:=d if i==0 else -d
		if not port in config.get("ports",[axis,-axis]):return false
	return true
static func work_capacity(t:String)->int:return int(TYPES.get(t,{}).get("work_capacity",0))
## A lumped fixed-mass accumulator. Work is the only stored state;
## normalized differential pressure/force follows a monotonic energy curve.
## Other mechanical stores retain their existing constant force.
static func stored_force(r:Dictionary)->float:
	var capacity:=work_capacity(type_of(r))
	if capacity<=0 or int(r.building.work)<=0:return 0.0
	var spec:Dictionary=TYPES[type_of(r)]
	if not spec.has("work_force_max"):return 2.0
	return float(spec.work_force_max)*sqrt(clampf(float(r.building.work)/float(capacity),0.0,1.0))
## Per-source, finite work settlement over the same topology as water/power.
## The shortest route is authoritative; loops do not multiply torque/work.
static func mechanical_run(w,source:Dictionary,budget:int,force:float,store_work:bool=true)->int:
	if budget<=0 or not live(w,source) or not mechanical_node(source):return 0
	var routes:=connected(w,source,mechanical_node,mechanical_relay,mechanical_edge)
	var ids:Array=routes.keys()
	ids.sort_custom(func(a,b):return int(routes[a])<int(routes[b]) if routes[a]!=routes[b] else str(a)<str(b))
	# This is a rigid drive graph, not a differential. An engaged reachable
	# brake holds the connected shaft before any load receives work.
	for id in ids:
		var brake:Dictionary=w.resources[id]
		if not TYPES[type_of(brake)].get("mechanical_brake",false) or not brake.building.open:continue
		w.event("building_work_braked","",{"id":id,"work":budget})
		w.event("building_mechanical_work","",{"source":source.id,"budget":budget,"used":budget,"remainder":0})
		return budget
	var ratios:Dictionary={};var efficiencies:Dictionary={};var left:=budget;var platform_moved:=false
	for id in ids:
		var r:Dictionary=w.resources[id];var spec:Dictionary=TYPES[type_of(r)]
		var ratio:=1.0;var efficiency:=1.0;var p:Vector2i=w.pos(r.cell)
		if id!=source.id:
			for d in w.DIRS:
				var peer:=layer_at(w,p+d,2)
				if not peer.is_empty() and ratios.has(peer.id) and int(routes[peer.id])==int(routes[id])-1 and (peer.id==source.id or mechanical_relay(peer)) and mechanical_edge(peer,r,-d):
					ratio=ratios[peer.id];efficiency=efficiencies[peer.id];break
		ratio=clampf(ratio*float(setting(r).get("ratio",spec.get("transmission",1.0))),0.125,8.0)
		efficiency*=float(spec.get("efficiency",1.0))
		ratios[id]=ratio;efficiencies[id]=efficiency
		if left<=0:break
		if spec.get("pump",false):
			var moved:=pump_water(w,r,mini(4,floori(float(left)*efficiency)))
			if moved>0:left-=ceili(float(moved)/efficiency)
		if not platform_moved and spec.get("axis",false):
			var cost:=move_platform(w,r,left,force,ratio,efficiency)
			if cost>0:left-=cost;platform_moved=true
		if store_work and id!=source.id and work_capacity(type_of(r))>0:
			var offer:=mini(floori(float(left)*efficiency),work_capacity(type_of(r))-int(r.building.work))
			if offer>0:
				var saved:=offer-stock_delta([r],"work",offer,work_capacity)
				left-=ceili(float(saved)/efficiency)
				w.event("building_work_stored","",{"id":r.id,"input":ceili(float(saved)/efficiency),"stored":saved})
		if spec.get("irrigate",false):
			var rate:=mini(4,floori(float(left)*efficiency))
			var moved:=irrigate(w,r,rate)
			if moved>0:left-=ceili(float(moved)/efficiency)
		if not spec.get("mechanical_output",false):continue
		var cmd:=setting(r)
		if cmd.command=="push":
			left-=push_resource(w,r,cmd.direction,left,force,ratio,efficiency)
			continue
		if cmd.command=="haul":
			left-=haul(w,r,cmd.value,left,force,ratio,efficiency)
			continue
		for d in w.DIRS:
			for l in [2,1]:
				var target:=layer_at(w,p+d,l)
				if not gate(type_of(target)) or target.building.open==cmd.value:continue
				var load_force:=clampf(float(TYPES[type_of(target)].hp)/25.0,2.0,6.0)
				var cost:=Dynamics.work_required(load_force,0.5,force,ratio,efficiency)
				if cost<0 or cost>left:continue
				if control(w,target,cmd.command,cmd.value):
					left-=cost
					w.event("building_mechanical_actuated","",{"source":source.id,"relay":id,"target":target.id,"work":cost,"ratio":ratio,"open":cmd.value})
	var used:=budget-left
	if used>0:w.event("building_mechanical_work","",{"source":source.id,"budget":budget,"used":used,"remainder":left})
	return used
## A discrete carrier uses the same deck, attachment and finite work ledger.
## Rail direction is configured through the existing orientation action.
static func move_platform(w,rail:Dictionary,budget:int,force:float,ratio:float,efficiency:float)->int:
	var p:Vector2i=w.pos(rail.cell);var platform:=layer_at(w,p,0)
	if not TYPES.get(type_of(platform),{}).get("mobile_platform",false):return 0
	var d:Vector2i=setting(rail).direction
	var q:=p+d
	if not w.inside(q) or w.region_id(p)!=w.region_id(q) or not w.walkable(q) or w.Caves.near_portal(w,q,2):return 0
	var next:=layer_at(w,q,2)
	if not TYPES.get(type_of(next),{}).get("axis",false) or not mechanical_edge(rail,next,d) or not layer_at(w,q,0).is_empty() or not upper_at(p,w.resources).is_empty() or not upper_at(q,w.resources).is_empty():return 0
	if w.Entities.Heightfield.height(w,p)!=w.Entities.Heightfield.height(w,q) or not body_clear(w,q):return 0
	var rider:Dictionary={}
	if not platform.occupants.is_empty():
		rider=w.animals.get(platform.occupants[0],{})
		if rider.is_empty() or rider.attached!=platform.id or rider.has("rt_walk") or rider.has("rt_space") or rider.has("rt_air") or w.duel_of(rider.uid)!="":return 0
		var from:=deck_point(w,rider,platform)
		var to:=from+Vector3(d.x*32,d.y*32,0)
		if not w.SpatialMotion.permits(w,rider,from,to):return 0
	if not relocation_clear(w,platform,q,rider.get("uid","")):return 0
	var load_force:=1.0+float(platform.building.storage.values().reduce(func(sum,n):return sum+int(n),0))*0.05
	if not rider.is_empty():load_force+=w.Profiles.Size.mass_kg(w,rider)/100.0
	var cost:=Dynamics.work_required(load_force,1.0,force,ratio,efficiency)
	if cost<0 or cost>budget:return 0
	var old_id:String=platform.id
	if not relocate(w,platform,q,rider):return 0
	w.event("building_platform_moved","",{"from":old_id,"to":platform.id,"work":cost,"rider":rider.get("uid","")})
	return cost
## Shared canonical relocation. Callers prove clearance and pay their own work.
static func relocate(w,r:Dictionary,q:Vector2i,rider:Dictionary={})->bool:
	var old_id:String=r.id;var new_id:=placement_id(w,q,type_of(r))
	if w.resources.has(new_id):return false
	w.resources.erase(old_id);r.id=new_id;r.cell=w.xy(q);w.resources[new_id]=r
	if not rider.is_empty():
		rider.cell=w.xy(q);rider.attached=new_id
		if rider.uid==w.get_meta("native_player_uid",""):w.player_obstacle=q;w.player_previous=q
	w._rebuild_geometry()
	return true
## Shared swept-box collision for moving loads; no secondary physics world.
static func relocation_clear(w,r:Dictionary,q:Vector2i,rider:String="")->bool:
	var p:Vector2i=w.pos(r.cell)
	var ext:=Vector3(16,16,1) if elevated(r) else trunk(r)
	if ext==Vector3.ZERO:ext=Vector3(12,12,8)
	var z:=31.0 if elevated(r) else ext.z
	var f:Vector3=w.Entities.Heightfield.absolute(w,Vector3(p.x*32,p.y*32,z))
	var t:Vector3=w.Entities.Heightfield.absolute(w,Vector3(q.x*32,q.y*32,z))
	var lo:=Vector2i(mini(p.x,q.x),mini(p.y,q.y))-Vector2i(2,2)
	var hi:=Vector2i(maxi(p.x,q.x),maxi(p.y,q.y))+Vector2i(3,3)
	for row in w.solid_candidates(Rect2i(lo,hi-lo)):
		if row[1]==r.id:continue
		var other:Dictionary=w.resources[row[1]]
		if not w.Entities.solid(other):continue
		var c:Vector2i=row[0];var half:Vector3=w.Entities.trunk(other)
		var center:Vector3=w.Entities.Heightfield.absolute(w,Vector3(c.x*32,c.y*32,half.z))
		if w.SpatialMotion.swept_overlap(f,t,center,ext+half):return false
	var tables:Array=[w.animals]
	if "detailed_records" in w:tables.append(w.detailed_records)
	for table in tables:
		for a in table.values():
			if a.uid==rider or not w.visible_body(a) or w.distance(w.pos(a.cell),p)>4:continue
			var half:Vector3=w.SpatialMotion.volume(a)
			var point:Vector3=w.Motor.world_point3(w,a)
			if w.SpatialMotion.swept_overlap(f,t,point,ext+half):return false
			var seg:Dictionary=w.space_segments.get(a.uid,{})
			if seg.get("minute",-1)==w.minute:
				var a0:Vector3=w.Entities.Heightfield.absolute(w,seg.from);var a1:Vector3=w.Entities.Heightfield.absolute(w,seg.to)
				if w.SpatialMotion.swept_overlap(f,t,(a0+a1)*0.5,ext+half+(a1-a0).abs()*0.5):return false
	return true
static func push_resource(w,driver:Dictionary,d:Vector2i,budget:int,force:float,ratio:float,efficiency:float)->int:
	if d==Vector2i.ZERO or absi(d.x)>1 or absi(d.y)>1:return 0
	var p:Vector2i=w.pos(driver.cell)+d;var q:=p+d
	if not w.inside(p) or not w.inside(q) or w.region_id(p)!=w.region_id(q):return 0
	var r:=layer_at(w,p,2)
	if not TYPES.get(type_of(r),{}).get("movable",false) or not r.occupants.is_empty() or not layer_at(w,p,0).is_empty() or not layer_at(w,q,0).is_empty():return 0
	if not safe_cell(w,q,type_of(r)) or w.Entities.Heightfield.height(w,p)!=w.Entities.Heightfield.height(w,q):return 0
	if not w.Entities.Heightfield.clear_segment(w,Vector3(p.x*32,p.y*32,0),Vector3(q.x*32,q.y*32,0)):return 0
	# A diagonal load must fit through both flanks, not cut a blocked corner.
	if d.x!=0 and d.y!=0:
		for side in [p+Vector2i(d.x,0),p+Vector2i(0,d.y)]:
			if not w.walkable(side) or w.Entities.Heightfield.height(w,side)!=w.Entities.Heightfield.height(w,p):return 0
	if not relocation_clear(w,r,q):return 0
	var resistance:=float(TYPES[type_of(r)].hp)/80.0+float(r.building.get("water",0))*0.04+float(r.building.storage.values().reduce(func(sum,n):return sum+int(n),0))*0.05
	var cost:=Dynamics.work_required(resistance,d.length(),force,ratio,efficiency)
	if cost<0 or cost>budget:return 0
	var old:String=r.id
	if not relocate(w,r,q):return 0
	w.event("building_mechanical_push","",{"driver":driver.id,"from":old,"to":r.id,"work":cost})
	return cost
## A hoist connects existing ground and elevated storage endpoints. The
## platform, item ledger and upper-level attachment remain their sole owners.
static func haul(w,r:Dictionary,raise:bool,budget:int,force:float,ratio:float,efficiency:float)->int:
	var p:Vector2i=w.pos(r.cell)
	var ground:Array=[];var overhead:Array=[]
	for d in w.DIRS:
		var q:Vector2i=p+d
		var low:=layer_at(w,q,2);var high:=upper_at(q,w.resources)
		if storage_capacity(type_of(low))>0:ground.append(low)
		var host:=elevated_at(q,w.resources)
		if storage_capacity(type_of(high))>0 and not host.is_empty() and host.occupants.is_empty():overhead.append(high)
	for low in ground:
		for high in overhead:
			var a:Vector3=w.Entities.Heightfield.absolute(w,Vector3(w.pos(low.cell).x*32.0,w.pos(low.cell).y*32.0,0.0))
			var b:Vector3=w.Entities.Heightfield.absolute(w,Vector3(w.pos(high.cell).x*32.0,w.pos(high.cell).y*32.0,32.0))
			if not Dynamics.within_span(a,b,72.0):continue
			var cost:=Dynamics.work_required(1.0,a.distance_to(b)/32.0,force,ratio,efficiency)
			if cost<0 or cost>budget:continue
			if storage_move(w,low if raise else high,high if raise else low):
				w.event("building_hoisted","",{"id":r.id,"from":low.id if raise else high.id,"to":high.id if raise else low.id,"work":cost})
				return cost
	return 0
## All transport uses the same resource-owned bags.
static func storage_bag(w,r:Dictionary):
	if not live(w,r):return null
	if w.individual==null and (not w.has_method("load_identity") or not w.load_identity()):return null
	var bag=NextGenPokemonBag.new(w.individual.catalog)
	return bag if is_building(r) and storage_capacity(type_of(r))>0 and bag.restore(r.building.storage) else null
static func feed_from_trough(w,a:Dictionary,r:Dictionary)->bool:
	if not TYPES.get(type_of(r),{}).get("feed",false) or upper(r) or a.hunger<20 or int(a.get("special_food_minute",-1))==w.minute or not w.SpecialFood.ready(w,a) or not near(w,r,w.pos(a.cell)) or w.Motor.point(a).distance_to(Vector2(w.pos(r.cell))*32.0)>48.0:return false
	var bag=storage_bag(w,r)
	if bag==null:return false
	for id in bag.counts.keys():
		if not w.Entities.Berries.wild_food(id):continue
		if not bag.remove(id,1):continue
		if not w.Entities.Berries.nutrition(w,a,id,1):return false
		r.building.storage=bag.snapshot()
		w.event("building_feed_consumed",a.uid,{"id":r.id,"berry":id,"amount":1})
		return true
	return false
static func trough_drink(w,a:Dictionary,r:Dictionary)->bool:
	if not TYPES.get(type_of(r),{}).get("animal_drink",false) or upper(r) or a.thirst<=0 or not w.SpecialFood.ready(w,a) or not near(w,r,w.pos(a.cell)) or w.Motor.point(a).distance_to(Vector2(w.pos(r.cell))*32.0)>48.0:return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var amount:=network_debit(network_stores(w,r),w.Profiles.Size.meal(a,5,profile))
	if amount<=0:return false
	a.thirst=maxf(0.0,float(a.thirst)-w.Profiles.Size.satiation(a,amount,12.0,profile))
	a.activity="drink";w.Experience.nutrition(w,a,"water",float(amount)/w.Profiles.Size.demand(a,profile))
	w.event("building_trough_drunk",a.uid,{"id":r.id,"amount":amount})
	return true
static func animal_supply(w,a:Dictionary,water:bool,contact_only:bool=false)->bool:
	if w.Profiles.aquatic_resident(a) or not w.SpecialFood.ready(w,a) or w.resource_kind_index.get("structure",[]).is_empty():return false
	var here:Vector2i=w.pos(a.cell);var radius:=1 if contact_only else 12
	var options:Array=[]
	for id in w.indexed_resource_ids("structure",here,radius):
		var r:Dictionary=w.resources[id]
		if upper(r):continue
		if water:
			if not TYPES.get(type_of(r),{}).get("animal_drink",false) or network_water(w,r)<=0:continue
		elif not TYPES.get(type_of(r),{}).get("feed",false) or r.building.storage.is_empty():continue
		if w.distance(here,w.pos(r.cell))>radius:continue
		options.append(r)
	options.sort_custom(func(x,y):return w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)))
	for r in options.slice(0,4):
		if (trough_drink(w,a,r) if water else feed_from_trough(w,a,r)):return true
		if not contact_only and w.SpecialFood.approach_source(w,a,w.pos(r.cell)):return true
	return false
static func belt_move(w,src:Dictionary,dst:Dictionary)->bool:
	if upper(src) or upper(dst):return false
	return storage_move(w,src,dst)
static func storage_move(w,src:Dictionary,dst:Dictionary,only:String="")->bool:
	# Reject self-transfers before creating two independent inventory snapshots.
	if src.get("id","")==dst.get("id",""):return false
	var a=storage_bag(w,src);var b=storage_bag(w,dst)
	if a==null or b==null or a.counts.is_empty():return false
	if TYPES[type_of(dst)].get("belt",false) and not b.counts.is_empty():return false
	var ids:Array=a.counts.keys();ids.sort()
	for id in ids:
		if only!="" and id!=only:continue
		if not accepts_storage(w,dst,id):continue
		if not b.counts.has(id) and b.counts.size()>=storage_capacity(type_of(dst)):continue
		# A durable item has exactly one wear record per inventory.
		if Equipment.gear(id) and (b.counts.has(id) or not src.building.get("wear",{}).has(id)):continue
		if not a.transfer_to(b,id,1,storage_capacity(type_of(dst))):continue
		if Equipment.gear(id):
			var wear:Dictionary=src.building.get("wear",{})
			var target:Dictionary=dst.building.get("wear",{})
			target[id]=wear[id];wear.erase(id)
			dst.building.wear=target
			if wear.is_empty():src.building.erase("wear")
			else:src.building.wear=wear
		src.building.storage=a.snapshot();dst.building.storage=b.snapshot()
		w.event("building_item_flow","",{"from":src.id,"to":dst.id,"item":id,"amount":1})
		return true
	return false
static func perishable(w,id:String)->bool:
	return w.Entities.Berries.wild_food(id) or id in ["ECO_FRUIT_DRINK","ECO_FRUIT_SALAD","ECO_COOKED_FRUIT"]
static func accepts_storage(w,r:Dictionary,id:String)->bool:
	if not storable(w,id,r):return false
	var spec:Dictionary=TYPES.get(type_of(r),{})
	if not spec.has("storage_items") and not spec.has("storage_groups"):return true
	if id in spec.get("storage_items",[]):return true
	for group in spec.get("storage_groups",[]):
		if group=="fruit" and w.Entities.Berries.wild_food(id):return true
		if group=="perishable" and perishable(w,id):return true
	return false
static func storage_hourly(w,r:Dictionary)->void:
	if not live(w,r):return
	var spec:Dictionary=TYPES.get(type_of(r),{})
	if storage_capacity(type_of(r))<=0:return
	if w.minute>0 and w.minute%1440==0 and int(r.building.get("food_decay_at",-1))!=w.minute:
		r.building.food_decay_at=w.minute
		if not (spec.get("cold",false) and power_active(w,r)):
			for id in r.building.storage.keys():
				if not perishable(w,id):continue
				var n:=mini(int(r.building.storage[id]),maxi(1,int(r.building.storage[id])/10))
				r.building.storage[id]-=n
				if r.building.storage[id]==0:r.building.storage.erase(id)
				w.event("building_food_spoiled","",{"id":r.id,"item":id,"amount":n})
	if upper(r) or w.minute<=0 or w.minute%360!=0 or not periodic_production(type_of(r)):return
	# Use the existing per-component work timestamp. Legacy storage records
	# without this optional field acquire it on their first due settlement.
	if not claim_work(r,w.minute):return
	if spec.get("hivebox",false):
		if int(r.building.storage.get("ECO_HONEY",0))>=8:return
		var host:Dictionary={}
		for id in w.indexed_resource_ids("flower",w.pos(r.cell),4):
			var f:Dictionary=w.resources[id]
			if f.stock>=2 and f.environment.health>0 and w.distance(w.pos(f.cell),w.pos(r.cell))<=4:host=f;break
		if host.is_empty():return
		host.stock-=2;r.building.storage["ECO_HONEY"]=int(r.building.storage.get("ECO_HONEY",0))+1
		w.totals.nectar_lost=int(w.totals.get("nectar_lost",0))+2
		w.event("building_honey_produced","",{"id":r.id,"source":host.id,"nectar":2,"honey":1})
	elif spec.get("organic",false):
		if int(r.building.storage.get("ECO_FIBER",0))<3 or int(r.building.storage.get("ECO_COMPOST",0))>=999:return
		for id in r.building.storage.keys():
			if not w.Entities.Berries.wild_food(id) or int(r.building.storage[id])<2:continue
			var bag=storage_bag(w,r)
			if bag==null or not bag.exchange({id:2,"ECO_FIBER":3},{"ECO_COMPOST":1},storage_capacity(type_of(r))):return
			r.building.storage=bag.snapshot()
			w.event("building_waste_composted","",{"id":r.id,"fruit":id,"amount":2,"fiber":3,"compost":1});break
	elif spec.get("nestbox",false):
		var tree:=adjacent_tree(w,w.pos(r.cell))
		if tree.is_empty() or int(r.building.storage.get("ECO_FIBER",0))<1:return
		# A constructed box is a material feeder to the original tree-owned
		# nursery, not a second egg/occupant registry.
		if not tree.has("nest"):tree.nest=preload("res://runtime/ecology/ecology_nests.gd").make(tree,w.minute)
		var n:Dictionary=tree.nest
		if n.egg!="" or int(n.materials)>=preload("res://runtime/ecology/ecology_nests.gd").MAX_CAPACITY:return
		r.building.storage.ECO_FIBER-=1
		if r.building.storage.ECO_FIBER==0:r.building.storage.erase("ECO_FIBER")
		n.materials+=1;n.last_work=w.minute
		w.event("building_nest_material","",{"id":r.id,"tree":tree.id,"amount":1})
static func animal_rest(w,a:Dictionary,activity:String)->bool:
	if w.resource_kind_index.get("structure",[]).is_empty() or a.has("underground") or a.is_egg or not a.alive or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.Profiles.aquatic_resident(a):return false
	var here:Vector2i=w.pos(a.cell)
	var home:Dictionary=w.resources.get(a.get("attached",""),{})
	if not home.is_empty():
		if not TYPES.get(type_of(home),{}).get("animal_shelter",false):return false
		a.activity=activity;w.Vitals.restore_energy(a,3.0*(sleep_bonus(home) if activity=="sleep" else rest_bonus(home)),activity=="sleep");return true
	if a.attached!="":return false
	var ids:Array=w.indexed_resource_ids("structure",here,6)
	ids.sort_custom(func(x,y):return w.distance(here,w.pos(w.resources[x].cell))<w.distance(here,w.pos(w.resources[y].cell)))
	for id in ids:
		var r:Dictionary=w.resources[id]
		if not TYPES.get(type_of(r),{}).get("animal_shelter",false) or upper(r):continue
		var p:Vector2i=w.pos(r.cell)
		if elevated(r):
			if access_mode(w,a,r)!="" and navigate_upper(w,a,p):return true
			continue
		if here==p and not w.Profiles.airborne(a):
			a.activity=activity;w.Vitals.restore_energy(a,3.0*(sleep_bonus(r) if activity=="sleep" else rest_bonus(r)),activity=="sleep");return true
		if w.FoodSearch.navigate_to(w,a,p):return true
	return false
static func irrigate(w,r:Dictionary,limit:int)->int:
	return water_to_soil(w,r,limit,70,true)
## Drain and irrigation are the same finite transfer, with different
## target saturation and delivery footprint. Return actual debited stock.
static func water_to_soil(w,r:Dictionary,limit:int,target:int,planters:bool,owner:String="")->int:
	if limit<=0 or upper(r):return 0
	var stores:=network_stores(w,r)
	var budget:=mini(limit,water_total(stores));var initial:=budget
	for d in w.DIRS:
		if budget<=0:break
		var p:Vector2i=w.pos(r.cell)+d
		var floor:=layer_at(w,p,1)
		var planter:bool=planters and TYPES.get(type_of(floor),{}).get("planter",false)
		if not w.inside(p) or (not w.walkable(p) and not planter) or (not floor.is_empty() and not planter) or not layer_at(w,p,2).is_empty():continue
		var soil:Dictionary=w.Entities.soil_at(w,p)
		if soil.is_empty():continue
		var amount:=network_debit(stores,mini(budget,maxi(0,target-int(soil.moisture))))
		if amount<=0:continue
		soil.moisture+=amount;budget-=amount
		var receipt:Dictionary={"id":r.id,"cell":w.xy(p),"amount":amount}
		if owner!="":receipt.owner=owner
		w.event("building_irrigated" if planters else "building_water_drained","",receipt)
		if not planters:break
	return initial-budget
## Manual well and powered pump use one source, one debit and one ledger.
static func pump_water(w,r:Dictionary,limit:int,needs:Dictionary={},owner:String="")->int:
	var source:=spring_source(w,w.pos(r.cell))
	if source.is_empty():return 0
	var stores:=network_stores(w,r)
	var amount:=mini(limit,mini(int(source.stock),network_room(stores)))
	if amount<=0 or (not needs.is_empty() and not S.spend(needs,2.0)):return 0
	amount=network_credit(stores,amount);source.stock-=amount
	w.Entities.More.log_flow(w,"spring","used",amount)
	var receipt:Dictionary={"id":r.id,"source":source.id,"amount":amount}
	if owner!="":receipt.owner=owner
	w.event("building_pump_flow" if owner=="" else "building_water_pumped","",receipt)
	return amount
static func periodic_production(t:String)->bool:
	var spec:Dictionary=TYPES.get(t,{})
	return spec.get("hivebox",false) or spec.get("organic",false) or spec.get("nestbox",false)
static func scheduled_facility(t:String)->bool:
	var spec:Dictionary=TYPES.get(t,{})
	return spec.get("pump",false) or spec.get("irrigate",false) or spec.get("belt",false)
## Hourly callers share one persisted stamp, including dormant ledger replay.
## Old snapshots without the optional facility stamp are admitted once.
static func claim_work(r:Dictionary,now:int)->bool:
	if int(r.building.get("work_at",-1))>=now:return false
	r.building.work_at=now
	return true
static func hourly_state(t:String)->bool:
	var spec:Dictionary=TYPES.get(t,{})
	return spec.has("ambient_drive") or spec.get("rain_collect",false) or spec.has("process")
static func process_fields(t:String)->Array:
	var spec:Dictionary=TYPES.get(t,{})
	var out:Array=[]
	for f in ["vapor","sediment"]:
		if spec.has(f+"_capacity"):out.append(f)
	if spec.get("process","")=="count":out.append_array(["count","signal_prev"])
	return out
static func ambient_work_hourly(w)->void:
	var used:Dictionary={}
	var ids:Array=w.resource_kind_index.get("structure",[]).duplicate();ids.sort()
	for id in ids:
		var r:Dictionary=w.resources.get(id,{});var spec:Dictionary=TYPES.get(type_of(r),{})
		if not spec.has("ambient_drive") or int(r.building.get("work_at",w.minute))>=w.minute:continue
		var elapsed:=clampi(w.minute-int(r.building.work_at),0,60);r.building.work_at=w.minute
		var p:Vector2i=w.pos(r.cell);var budget:=0
		match spec.get("ambient_drive",""):
			"wind":
				if layer_at(w,p,0).is_empty() and not indoor(w,p):budget=floori(4.0*float(w.Climate.daily(w).wind)*float(elapsed)/60.0)
			"water":
				var site:=Vector2i(-1,-1);var speed:=0.0
				for d in w.DIRS:
					var q:Vector2i=p+d
					if used.has(q):continue
					var rate:float=w.Entities.RiverFlow.velocity(w,q).length()
					if rate>speed:site=q;speed=rate
				budget=floori(speed*float(elapsed)/120.0)
				if budget>0:used[site]=true
		if budget>0:
			var work:=mechanical_run(w,r,budget,float(spec.drive_force))
			w.event("building_environment_work","",{"id":r.id,"source":spec.ambient_drive,"budget":budget,"used":work})
## Intercept the actual liquid precipitation input before the soil is credited.
static func rain_capture(w,p:Vector2i,rain:int)->int:
	if rain<=0 or layer_at(w,p,0).is_empty()==false:return 0
	var r:=layer_at(w,p,2)
	if not TYPES.get(type_of(r),{}).get("rain_collect",false) or int(r.building.work_at)>=w.minute:return 0
	r.building.work_at=w.minute
	var n:=mini(rain,water_capacity(type_of(r))-int(r.building.water))
	if n>0:
		r.building.water+=n
		w.event("building_rain_collected","",{"id":r.id,"amount":n})
	return n
static func sample_counters(w)->void:
	for id in w.resource_kind_index.get("structure",[]):
		var r:Dictionary=w.resources.get(id,{})
		if TYPES.get(type_of(r),{}).get("process","")!="count" or int(r.building.work_at)>=w.minute or not power_active(w,r):continue
		r.building.work_at=w.minute
		var active:=false;var pulse:=false
		for member in connected(w,r,signal_node,signal_relay):
			if member==r.id:continue
			var peer:Dictionary=w.resources[member]
			if TYPES.get(type_of(peer),{}).get("process","")=="count" or not signal_value(w,peer,{},true):continue
			if setting(peer).get("metric","")=="clock":pulse=true
			else:active=true
		if pulse or (active and not r.building.signal_prev):r.building.count=mini(999999,int(r.building.count)+1)
		r.building.signal_prev=active
static func thermal_port(w,p:Vector2i)->String:
	return w.key(p) if w.AmbientTransport.medium(w,p)>0 else w.AmbientTransport.air_key(w,p)
static func transfer_heat(w,source:String,target:String,limit:int)->int:
	if source==target or w.AmbientTransport.node_medium(w,source)==0 or w.AmbientTransport.node_medium(w,target)==0:return 0
	var n:=mini(limit,maxi(0,floori(float(w.AmbientTransport.node_amount(w,source,"heat")-w.AmbientTransport.node_amount(w,target,"heat"))/2.0)))
	if n<=0:return 0
	w.AmbientTransport.add_node(w,source,"heat",-n)
	w.AmbientTransport.add_node(w,target,"heat",n)
	return n
static func process_hourly(w)->void:
	var ids:Array=w.resource_kind_index.get("structure",[]).duplicate();ids.sort()
	var vapor_ready:Dictionary={}
	for id in ids:
		var r:Dictionary=w.resources.get(id,{})
		if r.get("building",{}).has("vapor"):vapor_ready[id]=int(r.building.vapor)
	for id in ids:
		var r:Dictionary=w.resources.get(id,{});var spec:Dictionary=TYPES.get(type_of(r),{})
		var process:String=spec.get("process","")
		if process in ["","count"] or int(r.building.work_at)>=w.minute:continue
		var start:=maxi(int(r.building.work_at),w.minute-60)
		r.building.work_at=w.minute
		if power_role(r)=="load" and not power_active(w,r):continue
		var p:Vector2i=w.pos(r.cell);var b:Dictionary=r.building;var n:=0
		match process:
			"radiate":
				for d in w.DIRS:
					n=transfer_heat(w,thermal_port(w,p+d),w.AmbientTransport.air_key(w,p),4)
					if n>0:break
			"exchange_heat":
				var d:Vector2i=setting(r).direction
				n=transfer_heat(w,thermal_port(w,p-d),thermal_port(w,p+d),4)
			"sieve":
				var dst:=layer_at(w,p+Vector2i.RIGHT,2)
				if storage_move(w,r,dst,str(setting(r).material)):n=1
			"settle":
				for d in w.DIRS:
					var q:Vector2i=p+d
					if not w.Entities.liquid_at(w,q):continue
					n=mini(4,mini(int(spec.sediment_capacity)-int(b.sediment),w.AmbientTransport.amount(w,q,"solute")))
					if n<=0:continue
					w.AmbientTransport.add(w,q,"solute",-n);b.sediment+=n
					w.totals.ambient_solute_sink=int(w.totals.get("ambient_solute_sink",0))+n
					if w.ambient_energy.is_empty():w.ambient_minute=-1
					break
			"evaporate":
				var minutes:=maxi(0,mini(w.minute,int(b.fuel_until))-maxi(start,int(b.fuel_until)-duration(type_of(r))))
				var rate:=floori(4.0*float(minutes)/60.0)
				n=mini(rate,mini(int(b.water),int(spec.vapor_capacity)-int(b.vapor)))
				b.water-=n;b.vapor+=n
			"condense":
				for d in w.DIRS:
					var src:=layer_at(w,p+d,2)
					if not src.get("building",{}).has("vapor"):continue
					n=mini(4,mini(int(vapor_ready.get(src.id,0)),water_capacity(type_of(r))-int(b.water)))
					if n<=0:continue
					src.building.vapor-=n;vapor_ready[src.id]-=n;b.water+=n
					break
		if n>0:w.event("building_processed","",{"id":id,"process":process,"amount":n})
static func facility_hourly(w)->void:
	power_hourly(w)
	ambient_work_hourly(w)
	process_hourly(w)
	# Powered pumps draw from the same finite spring stock as manual wells.
	for id in w.resource_kind_index.get("structure",[]):
		var r:Dictionary=w.resources.get(id,{})
		if not TYPES.get(type_of(r),{}).get("pump",false) or not power_active(w,r) or not claim_work(r,w.minute):continue
		pump_water(w,r,12)
	var belts:Array=[];var ready:Dictionary={}
	for id in w.resource_kind_index.get("structure",[]):
		var r:Dictionary=w.resources.get(id,{})
		var spec:Dictionary=TYPES.get(type_of(r),{})
		storage_hourly(w,r)
		if spec.get("belt",false):
			if not r.building.storage.is_empty():ready[r.id]=true
			if claim_work(r,w.minute):belts.append(r)
		if spec.get("irrigate",false) and claim_work(r,w.minute):irrigate(w,r,4)
	# Only items present at the start of the transport phase may leave a belt.
	# Independent of orientation, corners, cycles or processing order.
	belts.sort_custom(func(a,b):return str(a.id)<str(b.id))
	for belt in belts:
		if not ready.has(belt.id):continue
		var p:Vector2i=w.pos(belt.cell)
		var spec:Dictionary=TYPES[type_of(belt)]
		var direction:Vector2i=setting(belt).direction
		var side:=Vector2i(-direction.y,direction.x)
		var dirs:Array=[side] if spec.get("turn",false) else [direction,side] if spec.get("split",false) else [direction]
		if spec.get("split",false) and int(w.minute/60)%2==1:dirs.reverse()
		for d:Vector2i in dirs:
			var dst:=layer_at(w,p+d,2)
			if dst.is_empty():continue
			# Start-of-phase occupancy is authoritative: an occupied destination
			# cannot receive from a belt just because it was visited earlier.
			if ready.has(dst.id):continue
			if spec.get("downhill",false) and w.Entities.Heightfield.height(w,p)<=w.Entities.Heightfield.height(w,p+d):continue
			if belt_move(w,belt,dst):break
	for belt in belts:
		var p:Vector2i=w.pos(belt.cell)
		var src:=layer_at(w,p-setting(belt).direction,2)
		if TYPES[type_of(belt)].get("gravity_input",false):
			for d in w.DIRS:
				var high:=upper_at(p+d,w.resources)
				if not high.is_empty() and storage_move(w,high,belt):break
			continue
		if not src.is_empty() and not TYPES[type_of(src)].get("belt",false):belt_move(w,src,belt)
static func operate(w,needs:Dictionary,r:Dictionary,at:Vector2i,action:String,owner:String="trainer:player")->bool:
	if w.biology_pending() or not near(w,r,at) or not same_level(w,r,owner) or needs.hp<=0:return false
	var t:=type_of(r);var b:Dictionary=r.building
	if action.begins_with("configure:"):
		var raw:=action.trim_prefix("configure:")
		if not raw.is_valid_int() or int(raw)<0 or int(raw)>=settings(r).size():return false
		b.setting=int(raw)
		w.event("building_configured","",{"id":r.id,"setting":b.setting,"owner":owner})
		return true
	match action:
		"reset_counter":
			if not b.has("count"):return false
			b.count=0
		"flush_sediment":
			if int(b.get("sediment",0))<=0 or int(w.totals.get("ambient_solute_sink",0))<int(b.sediment):return false
			var flushed:=false
			for d in w.DIRS:
				var q:Vector2i=w.pos(r.cell)+d
				if not w.Entities.liquid_at(w,q):continue
				var n:int=b.sediment
				w.AmbientTransport.add(w,q,"solute",n)
				w.totals.ambient_solute_sink=int(w.totals.get("ambient_solute_sink",0))-n
				w.ambient_minute=w.minute
				b.sediment=0;flushed=true;break
			if not flushed:return false
		"configure":
			var options:=settings(r)
			if options.is_empty():return false
			b.setting=(int(b.get("setting",0))+1)%options.size()
		"capture_energy":
			if capture_ambient(w,r)<=0:return false
		"store_work","release_work":
			var capacity:=work_capacity(t)
			if capacity<=0:return false
			if action=="store_work":
				var amount:=mini(4,capacity-int(b.work))
				if amount<=0 or not S.spend(needs,float(amount)):return false
				stock_delta([r],"work",amount,work_capacity)
			else:
				var spent:=mechanical_run(w,r,mini(4,int(b.work)),stored_force(r),false)
				if spent<=0:return false
				stock_delta([r],"work",-spent,work_capacity)
		"treat":
			if not TYPES[t].get("treatment",false) or not preload("res://runtime/ecology/ecology_player_equipment.gd").use_item(w,needs,"ECO_DRESSING",owner):return false
		"practice":
			var a:=owner_body(w,owner)
			if not TYPES[t].get("training",false) or a.is_empty() or not w.Profiles.mobile(a) or w.duel_of(a.uid)!="" or b.hp<=1 or not S.spend(needs,4.0):return false
			var loss:=mini(int(b.hp)-1,clampi(roundi(sqrt(float(w.Profiles.Size.mass_kg(w,a)))*2.0),1,15))
			b.hp-=loss
			w.Experience.grant(w,a,10,float(loss)*w.Experience.repetition(w,a,"exercise"),"target_practice",true,{"id":r.id,"damage":loss})
			w.event("building_target_practice",a.uid,{"id":r.id,"damage":loss,"energy":4})
		"practice_skill":
			var a:=owner_body(w,owner)
			if not w.Realtime.Program.target_practice(w,a,r):return false
			needs.energy=a.energy
		"team_practice_skill":
			var practiced:=false
			for uid in w.Trainer.team(w,owner):
				var a:Dictionary=w.animals.get(uid,{})
				if a.is_empty() or not w.Trainer.owned(a,owner) or not w.Profiles.mobile(a) or w.Defense.active(a):continue
				if w.Realtime.Program.target_practice(w,a,r):practiced=true;break
			if not practiced:return false
		"crank","team_crank":
			if not mechanical_relay(r):return false
			var helper:Dictionary=worker(w,w.pos(r.cell),at,owner) if action=="team_crank" else {}
			if action=="team_crank" and helper.is_empty():return false
			if not S.spend(needs,4.0 if helper.is_empty() else 0.5):return false
			var force:=2.0 if helper.is_empty() else clampf(sqrt(float(w.Profiles.Size.mass_kg(w,helper)))*0.8,1.0,6.0)
			if not helper.is_empty():pay_worker(w,helper,w.pos(r.cell),"crank",4.0)
			var work:=mechanical_run(w,r,4,force)
			w.event("building_drive_input",helper.get("uid",""),{"id":r.id,"owner":owner,"work":work,"budget":4,"force":force,"human_energy":4.0 if helper.is_empty() else 0.5,"helper_energy":0.0 if helper.is_empty() else 4.0})
		"bathe","toilet":
			var spec:Dictionary=TYPES[t]
			var body:=owner_body(w,owner)
			if body.is_empty() or not body.alive or body.is_egg or body.hp<=0:return false
			var stores:=network_stores(w,r)
			var amount:=5 if action=="bathe" else 2
			if water_total(stores)<amount:return false
			if action=="bathe":
				if not spec.get("bath",false) or body.cleanliness>=100:return false
				network_debit(stores,amount);body.cleanliness=minf(100.0,float(body.cleanliness)+40.0)
			else:
				if not spec.get("toilet",false) or int(body.get("digestive_residue",0))<=0:return false
				var soil:Dictionary={}
				var q:=Vector2i(-1,-1)
				for d in w.DIRS:
					q=w.pos(r.cell)+d
					if w.walkable(q) and w.resource_at(q)=="":soil=w.Entities.soil_at(w,q);break
				if soil.is_empty():return false
				var n:int=body.digestive_residue
				network_debit(stores,amount);soil.waste_units=int(soil.get("waste_units",0))+n;body.erase("digestive_residue")
				w.event("waste_deposited",body.uid,{"units":n,"cell":w.xy(q)})
			w.event("building_hygiene",body.uid,{"id":r.id,"action":action,"water":amount})
		"filter":
			if not TYPES[t].get("filter",false):return false
			var water:=Vector2i(-1,-1);var units:=0
			for d in w.DIRS:
				var p:Vector2i=w.pos(r.cell)+d
				if not w.Entities.liquid_at(w,p):continue
				var n:int=w.AmbientTransport.amount(w,p,"solute")
				if n>units:units=n;water=p
			if units<=0:return false
			var bag=w.Trainer.bag(w,owner)
			if bag==null or not bag.remove("ECO_CHARCOAL",1) or not S.spend(needs,2.0):return false
			var removed:=mini(30,units)
			w.AmbientTransport.add(w,water,"solute",-removed)
			if w.ambient_energy.is_empty():w.ambient_minute=-1
			w.totals.ambient_solute_sink=int(w.totals.get("ambient_solute_sink",0))+removed
			w.trainers[owner].bag=bag.snapshot()
			w.event("building_filtered_water","",{"id":r.id,"cell":w.xy(water),"solute":removed,"charcoal":1})
		"power_toggle":
			if power_role(r)!="switch" or not control(w,r,"switch",not b.enabled,at):return false
		"door":
			if not control(w,r,"gate",not b.open,at):return false
		"fuel":
			if duration(t)<=0 or int(b.fuel_until)>w.minute:return false
			var bag=w.Trainer.bag(w,owner)
			if bag==null or not bag.remove(str(TYPES[t].get("fuel_item","ECO_WOOD")),int(TYPES[t].fuel)):return false
			w.trainers[owner].bag=bag.snapshot();b.fuel_until=w.minute+duration(t)
		"extinguish":
			if not lit(w,r):return false
			b.fuel_until=0
		"water_store","water_fill","water_drink":
			if water_capacity(t)<=0:return false
			var stores:=network_stores(w,r);var before:=water_total(stores)
			if action=="water_drink":
				if before<=0 or needs.thirst<=0:return false
				var amount:=mini(before,maxi(1,ceili(float(needs.thirst)/8.0)))
				network_debit(stores,amount);needs.thirst=maxf(0.0,float(needs.thirst)-amount*8.0)
			else:
				var deposit:=action=="water_store"
				if (deposit and network_room(stores)<5) or (not deposit and before<5):return false
				var bag=w.Trainer.bag(w,owner)
				if bag==null or not bag.exchange({"ECO_CANTEEN_FULL" if deposit else "ECO_CANTEEN":1},{"ECO_CANTEEN" if deposit else "ECO_CANTEEN_FULL":1}):return false
				w.trainers[owner].bag=bag.snapshot()
				if deposit:network_credit(stores,5)
				else:network_debit(stores,5)
			w.event("player_barrel_water" if owner==w.Trainer.PLAYER else "human_barrel_water","",{"owner":owner,"id":r.id,"action":action,"before":before,"after":water_total(stores)})
		"water_pump":
			if not TYPES[t].get("well",false):return false
			if pump_water(w,r,10,needs,owner)<=0:return false
		"water_drain":
			if not TYPES[t].get("drain",false):return false
			return water_to_soil(w,r,5,100,false,owner)>0
		"repair":
			if b.hp>=TYPES[t].hp:return false
			var bag=w.Trainer.bag(w,owner)
			if bag==null or not bag.remove(TYPES[t].salvage) or not S.spend(needs,3):return false
			w.trainers[owner].bag=bag.snapshot();b.hp=mini(int(TYPES[t].hp),int(b.hp)+30)
		"pack","demolish","team_demolish":
			if TYPES[t].get("cellar",false):return false
			if TYPES[t].get("axis",false) and TYPES.get(type_of(layer_at(w,w.pos(r.cell),0)),{}).get("mobile_platform",false):return false
			if TYPES[t].get("planter",false) and w.Entities.Berries.is_plant(w.resources.get(w.resource_at(w.pos(r.cell)),{})):return false
			if int(b.get("charge",0))>0 or int(b.get("work",0))>0 or int(b.get("vapor",0))>0 or int(b.get("sediment",0))>0:return false
			if elevated(r) and not upper_at(w.pos(r.cell),w.resources).is_empty():return false
			if not b.storage.is_empty() or int(b.get("water",0))>0 or lit(w,r) or w.pos(r.cell)==at or not w.SpatialMotion.player_clear(w,w.pos(r.cell),w.pos(r.cell)):return false
			if (water_cross(t) or elevated(r)) and (not r.occupants.is_empty() or not body_clear(w,w.pos(r.cell))):return false
			var bag=w.Trainer.bag(w,owner)
			if bag==null:return false
			if action=="pack":
				if b.hp!=TYPES[t].hp or not bag.add(t) or not S.spend(needs,2):return false
			else:
				var helper:Dictionary=worker(w,w.pos(r.cell),at,owner) if action=="team_demolish" else {}
				if action=="team_demolish" and helper.is_empty():return false
				var damage:=30 if helper.is_empty() else clampi(roundi(12.0+sqrt(w.Profiles.Size.mass_kg(w,helper))*3.0),12,60)
				if int(b.hp)<=damage and not bag.can_add(TYPES[t].salvage,1):return false
				if not S.spend(needs,5.0 if helper.is_empty() else 0.5):return false
				if not helper.is_empty():pay_worker(w,helper,w.pos(r.cell),"demolish",8.0)
				if int(b.hp)>damage:
					b.hp-=damage;w.event("player_building_damaged" if owner==w.Trainer.PLAYER else "human_building_damaged","",{"owner":owner,"id":r.id,"hp":b.hp,"helper":helper.get("uid","")});return true
				if not bag.add(TYPES[t].salvage):return false
				b.hp=0
			w.trainers[owner].bag=bag.snapshot()
			if power_role(r)!="":power_invalidate(w,r)
			if TYPES[t].get("portal_gate",false):
				var portal:=portal_link(w,w.pos(r.cell))
				if not portal.is_empty():portal.entry.open=true
			w.resources.erase(r.id)
			collapse_unsupported(w);w._rebuild_geometry()
		_:return false
	w.event("player_building_action" if owner==w.Trainer.PLAYER else "human_building_action","",{"owner":owner,"id":r.id,"type":t,"action":action})
	return true
static func storable(w,id:String,r:Dictionary={})->bool:
	if Equipment.gear(id):return storage_capacity(type_of(r))>0
	if TYPES.get(type_of(r),{}).get("any_item",false):return not w.individual.catalog.get_record("items",id).is_empty()
	return id in STORABLE or id in ["ECO_SHELL","ECO_HONEY","ECO_SOIL"] or w.Entities.Berries.plantable(id)
static func gnaw(w,a:Dictionary,r:Dictionary)->bool:
	if not live(w,r):return false
	if a.get("custody","")!="wild" or not w.Profiles.rodent(a) or not w.Entities.reachable(w,a,r) or a.energy<8 or a.hunger>=65 or a.thirst>=65:return false
	if not TYPES.get(type_of(r),{}).get("gnawable",false) or a.has("underground") or w.distance(w.pos(a.cell),w.pos(r.cell))!=1:return false
	if w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.01:return false
	if a.get("activity")=="rodent_nibble":return false
	var before:int=r.building.hp
	r.building.hp=maxi(0,before-2)
	w.Profiles.Size.pay_energy(a,maxf(0.0,float(a.energy)-0.5))
	a.activity="rodent_nibble"
	w.event("building_gnawed",a.uid,{"id":r.id,"cell":r.cell.duplicate(),"before":before,"after":r.building.hp,"energy":0.5})
	if r.building.hp==0:
		w.resources.erase(r.id);collapse_unsupported(w);w._rebuild_geometry()
	return true
static func transfer(w,r:Dictionary,at:Vector2i,id:String,n:int,deposit:bool,owner:String="trainer:player")->bool:
	if w.biology_pending() or not near(w,r,at) or not same_level(w,r,owner) or storage_capacity(type_of(r))<=0 or n<=0 or not storable(w,id,r):return false
	var player=w.Trainer.bag(w,owner)
	if player==null:return false
	var box=NextGenPokemonBag.new(w.individual.catalog)
	if not box.restore(r.building.storage):return false
	if deposit and TYPES[type_of(r)].get("belt",false) and (n!=1 or not box.counts.is_empty()):return false
	if deposit and not accepts_storage(w,r,id):return false
	var state:Dictionary={}
	var wear:Dictionary=r.building.get("wear",{}).duplicate()
	if Equipment.gear(id):
		var actor:=owner_body(w,owner)
		state=actor.get("human_equipment",{})
		if n!=1 or not Equipment.valid(state,player.counts):return false
		if deposit and (not state.wear.has(id) or wear.has(id)):return false
		if not deposit and (not wear.has(id) or state.wear.has(id)):return false
	var src=player if deposit else box;var dst=box if deposit else player
	if not src.transfer_to(dst,id,n,storage_capacity(type_of(r)) if deposit else -1):return false
	if Equipment.gear(id):
		if deposit:
			wear[id]=state.wear[id];state.wear.erase(id)
			if state.slots.get(Equipment.GOODS[id].slot)==id:state.slots.erase(Equipment.GOODS[id].slot)
		else:state.wear[id]=wear[id];wear.erase(id)
		if wear.is_empty():r.building.erase("wear")
		else:r.building.wear=wear
	r.building.storage=box.snapshot();w.trainers[owner].bag=player.snapshot()
	w.event("player_storage_transfer" if owner==w.Trainer.PLAYER else "human_storage_transfer","",{"owner":owner,"id":r.id,"item":id,"amount":n,"deposit":deposit})
	return true
static func valid(w,r:Dictionary,now:int)->bool:
	if not is_building(r) or r.has("environment") or r.stock!=1 or r.capacity!=1 or r.occupants.size()>(1 if elevated(r) else 0) or r.get("pollinated",-1)!=0:return false
	var base:=id_at(w.pos(r.cell));var l:=layer(type_of(r))
	if upper(r):
		if r.id!=base+":upper" or not upper_allowed(type_of(r)):return false
	else:
		if l==0 and r.id!=base+":roof" and not (TYPES[type_of(r)].get("furniture_support",false) and r.id in [base,base+":object"]):return false
		if l==1 and r.id not in [base,base+":floor"]:return false
		if l==2 and r.id not in [base,base+":object"]:return false
	var role:=power_role(r)
	var fields:=6 if water_capacity(type_of(r))>0 else 5
	if work_capacity(type_of(r))>0:fields+=1
	if role!="":fields+=1+int(role in ["battery","switch","load"])
	if not r.building is Dictionary or r.building.size()!=fields+int(r.building.has("food_decay_at"))+int(r.building.has("setting"))+int(r.building.has("wear"))+int(r.building.has("work_at"))+process_fields(type_of(r)).size():return false
	var b:Dictionary=r.building;var t:=type_of(r)
	if b.has("work_at") and (not (hourly_state(t) or periodic_production(t) or scheduled_facility(t)) or not w.Combat.integral(b.work_at) or b.work_at<0 or b.work_at>now):return false
	if hourly_state(t) and not b.has("work_at"):return false
	for f in process_fields(t):
		if f=="signal_prev":
			if not b.get(f) is bool:return false
		elif not w.Combat.integral(b.get(f)) or int(b[f])<0 or int(b[f])>int(TYPES[t].get(f+"_capacity",999999)):return false
	if work_capacity(t)>0 and (not w.Combat.integral(b.get("work")) or b.work<0 or b.work>work_capacity(t)):return false
	if b.has("setting") and (not w.Combat.integral(b.setting) or int(b.setting)<0 or int(b.setting)>=settings(r).size()):return false
	if role!="":
		if not w.Combat.integral(b.get("power_at")) or b.power_at<0 or b.power_at>now:return false
		if role=="battery" and (not w.Combat.integral(b.get("charge")) or b.charge<0 or b.charge>TYPES[t].charge_capacity):return false
		if role=="switch" and not b.get("enabled") is bool:return false
		if role=="load" and (not w.Combat.integral(b.get("powered_until")) or b.powered_until<0 or (b.powered_until!=0 and b.powered_until!=b.power_at+60)):return false
	if not w.Combat.integral(b.get("hp")) or b.hp<=0 or b.hp>TYPES[t].hp or not b.get("open") is bool or (b.open and not gate(t)):return false
	if not w.Combat.integral(b.get("fuel_until")) or b.fuel_until<0 or b.fuel_until>now+duration(t) or (b.fuel_until!=0 and duration(t)==0):return false
	if not b.get("storage") is Dictionary or b.storage.size()>storage_capacity(t):return false
	if not Equipment.valid({"slots":{},"wear":b.get("wear",{})},b.storage):return false
	if TYPES[t].get("belt",false) and not b.storage.is_empty() and (b.storage.size()!=1 or int(b.storage.values()[0])!=1):return false
	if b.has("food_decay_at") and (storage_capacity(t)<=0 or not w.Combat.integral(b.food_decay_at) or b.food_decay_at<0 or b.food_decay_at>now or int(b.food_decay_at)%1440!=0):return false
	if not b.storage.keys().all(func(id):return accepts_storage(w,r,id)):return false
	if water_capacity(t)>0 and (not w.Combat.integral(b.get("water")) or b.water<0 or b.water>water_capacity(t)):return false
	var bag=NextGenPokemonBag.new(w.individual.catalog)
	return bag.restore(b.storage) and b.storage.keys().all(func(id):return storable(w,id,r))
