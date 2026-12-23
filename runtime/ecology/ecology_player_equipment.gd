extends RefCounted
## Native bag owns every item count. The actor's ledger owns wear and slots.
## Recipes describe conversions and work; no per-item execution branches.
const Survival=preload("res://runtime/ecology/ecology_player_survival.gd")
const SLOTS=["hand","offhand","body","feet","camp"]
const SLOT_NAMES={"hand":"主手","offhand":"副手","body":"身体","feet":"足部","camp":"露营"}
const MaterialCatalog=preload("res://runtime/ecology/ecology_material_catalog.gd")
const BASE_GOODS={
	"ECO_BUILD_BALL_PRESS":{"name":"精灵球装配机","icon":"press","asset":"res://runtime/ecology/data/build_assets/press.png","description":"通电每小时执行一次原有球果配方，真实仓储供料和产物入库。"},
	"ECO_BUILD_RESEARCH_LAB":{"name":"能量实验靶","icon":"training_target","asset":"res://runtime/ecology/data/build_assets/training_target.png","description":"通电后允许原有招式实测，结算实际能量、命中与耐久。"},
	"ECO_BUILD_RADIO":{"name":"生态通信台","icon":"radio_terminal","asset":"res://runtime/ecology/data/build_assets/radio_terminal.png","description":"读取48格内在线通信台和传感器的真实环境信息。"},
	"ECO_BUILD_TELEPORTER":{"name":"短距传送台","icon":"teleport_pad","asset":"res://runtime/ecology/data/build_assets/teleport_pad.png","description":"两个同归属通电设备之间，每个供电周期可传送一次，目标须有安全落点。"},
	"ECO_TM_BLANK":{"name":"空白招式记录芯片","icon":"sensor","asset":"res://runtime/ecology/data/build_assets/sensor.png","material":true,"description":"通电写入伙伴已经掌握的兼容原版招式。"},
	"ECO_BUILD_TM_WRITER":{"name":"招式学习机写入台","icon":"tm_writer","asset":"res://runtime/ecology/data/build_assets/tm_writer.png","description":"每个供电周期消耗一枚空白芯片，将附近伙伴已掌握的招式记录到原版学习机。"},
	"ECO_BRICK":{"name":"烧制砖","icon":"brick_wall","description":"黏土烧结的建筑材料。","asset":"res://runtime/ecology/data/build_assets/brick_wall.png","material":true},
	"ECO_GLASS":{"name":"玻璃板","icon":"glass_floor","description":"石英经高温熔制。","asset":"res://runtime/ecology/data/build_assets/glass_floor.png","material":true},
	"ECO_STEEL":{"name":"钢锭","icon":"refined_metal","description":"精炼金属与碳经高温处理。","asset":"res://runtime/ecology/data/build_assets/refined_metal.png","material":true},
	"ECO_METAL_PLATE":{"name":"金属板","icon":"steel_floor","description":"钢锭锻压形成的机械外壳。","asset":"res://runtime/ecology/data/build_assets/steel_floor.png","material":true},
	"ECO_WIRE":{"name":"导线","icon":"pipe","description":"金属拉制的导体。","asset":"res://runtime/ecology/data/build_assets/pipe.png","material":true},
	"ECO_GEAR":{"name":"齿轮","icon":"shaft","description":"机械传动组件。","asset":"res://runtime/ecology/data/build_assets/shaft.png","material":true},
	"ECO_BEARING":{"name":"轴承","icon":"pulley","description":"旋转支承组件。","asset":"res://runtime/ecology/data/build_assets/pulley.png","material":true},
	"ECO_MOTOR":{"name":"电机","icon":"generator","description":"线圈与转轴组成的驱动组件。","asset":"res://runtime/ecology/data/build_assets/generator.png","material":true},
	"ECO_INSULATOR":{"name":"绝缘件","icon":"glass_wall","description":"玻璃与纤维制成的绝缘组件。","asset":"res://runtime/ecology/data/build_assets/glass_wall.png","material":true},
	"ECO_CIRCUIT":{"name":"电路板","icon":"sensor","description":"导线与绝缘基板组成的电路。","asset":"res://runtime/ecology/data/build_assets/sensor.png","material":true},
	"ECO_CHIP":{"name":"逻辑芯片","icon":"switch","description":"经精密加工的逻辑组件。","asset":"res://runtime/ecology/data/build_assets/switch.png","material":true},
	"ECO_DISPLAY":{"name":"显示模块","icon":"pokemon_pc","description":"玻璃及控制电路组成的显示模块。","asset":"res://runtime/ecology/data/build_assets/pokemon_pc.png","material":true},
	"ECO_BATTERY_CELL":{"name":"电池单元","icon":"battery","description":"可用于装配储能装置。","asset":"res://runtime/ecology/data/build_assets/battery.png","material":true},
	"ECO_BUILD_ELECTRONICS":{"name":"电子工作台","icon":"bench","description":"精密电子零件装配，依赖真实供电。","asset":"res://runtime/ecology/data/build_assets/bench.png"},
	"ECO_BUILD_HEAL_MACHINE":{"name":"宝可梦治疗机器","icon":"pokemon_healer","description":"每个供电周期可恢复一次生命与体力，也能使用真实药物。","asset":"res://runtime/ecology/data/build_assets/pokemon_healer.png","material":false},
	"ECO_BUILD_PC":{"name":"宝可梦电脑","icon":"pokemon_pc","description":"通电后存入或取出精灵球内的伙伴，保留唯一身份。","asset":"res://runtime/ecology/data/build_assets/pokemon_pc.png","material":false},
	"ECO_BUILD_INCUBATOR":{"name":"恒温孵化机","icon":"pokemon_incubator","description":"通电监测蛋，每个供电周期可辅助孵化或消耗真实化石与精灵球复原。","asset":"res://runtime/ecology/data/build_assets/pokemon_incubator.png","material":false},
	"ECO_BUILD_PONTOON":{"name":"浮筒","icon":"bridge","description":"沿岸浮力支撑。","asset":"res://runtime/ecology/data/build_assets/bridge.png"},
	"ECO_BUILD_BUFFER":{"name":"缓冲器","icon":"shaft","description":"有限机械功缓冲。","asset":"res://runtime/ecology/data/build_assets/shaft.png"},
	"ECO_BUILD_RADIATOR":{"name":"散热器","icon":"pipe","description":"将邻近热量转移到空气。","asset":"res://runtime/ecology/data/build_assets/pipe.png"},
	"ECO_BUILD_HEAT_EXCHANGER":{"name":"换热器","icon":"pipe","description":"沿设定方向转移有限热量。","asset":"res://runtime/ecology/data/build_assets/pipe.png"},
	"ECO_BUILD_COMPRESSOR":{"name":"压缩机","icon":"press","description":"有限压力功蓄能。","asset":"res://runtime/ecology/data/build_assets/press.png"},
	"ECO_BUILD_SIEVE":{"name":"筛分器","icon":"table","description":"筛分指定库存材料。","asset":"res://runtime/ecology/data/build_assets/table.png"},
	"ECO_BUILD_MOLD":{"name":"模具","icon":"press","description":"以材料制成地基。","asset":"res://runtime/ecology/data/build_assets/press.png"},
	"ECO_BUILD_SETTLING_TANK":{"name":"沉淀池","icon":"tank","description":"储存邻近水体沉淀。","asset":"res://runtime/ecology/data/build_assets/tank.png"},
	"ECO_BUILD_EVAPORATOR":{"name":"蒸发器","icon":"tank","description":"燃料驱动水相转换。","asset":"res://runtime/ecology/data/build_assets/tank.png"},
	"ECO_BUILD_CONDENSER":{"name":"冷凝器","icon":"tank","description":"将邻近蒸气转回水。","asset":"res://runtime/ecology/data/build_assets/tank.png"},
	"ECO_BUILD_COUNTER":{"name":"计数器","icon":"sensor","description":"累计真实输入上升沿。","asset":"res://runtime/ecology/data/build_assets/sensor.png"},
	"ECO_BUILD_ALARM":{"name":"警报器","icon":"lamp","description":"接收信号触发警报事件。","asset":"res://runtime/ecology/data/build_assets/lamp.png"},
	"ECO_BUILD_REGULATOR":{"name":"调节器","icon":"switch","description":"根据环境阈值控制阀门。","asset":"res://runtime/ecology/data/build_assets/switch.png"},
	"ECO_BUILD_COUPLING_PLATE":{"name":"连接板","icon":"shaft","description":"连接相邻支撑路径。","asset":"res://runtime/ecology/data/build_assets/shaft.png"},
	"ECO_BUILD_SUPPORT_FRAME":{"name":"支撑架","icon":"column","description":"支撑相邻屋顶，复用原有承重路径。","asset":"res://runtime/ecology/data/build_assets/column.png"},
	"ECO_BUILD_CANTILEVER":{"name":"悬臂","icon":"shaft","description":"从现有支撑向外延伸屋顶路径。","asset":"res://runtime/ecology/data/build_assets/shaft.png"},
	"ECO_BUILD_UNIVERSAL_JOINT":{"name":"万向节","icon":"GOLDENGEAR","description":"允许不同轴向的相邻机械连接，传递有限功。"},
	"ECO_BUILD_RAIL_TURNOUT":{"name":"轨道岔口","icon":"guide_rail_h","description":"配置转弯出口，沿连接的轨道搬运。","asset":"res://runtime/ecology/data/build_assets/guide_rail_h.png"},
	"ECO_BUILD_HAND_CRANK":{"name":"手摇曲柄","icon":"shaft","description":"生物付出体力输入机械功。","asset":"res://runtime/ecology/data/build_assets/shaft.png"},
	"ECO_BUILD_FLYWHEEL":{"name":"飞轮","icon":"GOLDENGEAR","description":"有限储存与释放机械功。"},
	"ECO_BUILD_CLUTCH":{"name":"离合器","icon":"valve_off","description":"接合或断开机械传动。","asset":"res://runtime/ecology/data/build_assets/valve_off.png"},
	"ECO_BUILD_BRAKE":{"name":"制动器","icon":"press","description":"接合时吸收通过的机械功。","asset":"res://runtime/ecology/data/build_assets/press.png"},
	"ECO_BUILD_GEARBOX":{"name":"变速箱","icon":"GOLDENGEAR","description":"可配置力矩比，功率不凭空增加。"},
	"ECO_BUILD_WIND_ROTOR":{"name":"风轮","icon":"wind_rotor","description":"露天风力转化为有限机械功。","asset":"res://runtime/ecology/data/build_assets/wind_rotor.png"},
	"ECO_BUILD_WATER_WHEEL":{"name":"水轮","icon":"GOLDENGEAR","description":"相邻实际流动液体提供有限机械功。"},
	"ECO_BUILD_SOLAR_PANEL":{"name":"太阳能板","icon":"solar_panel","description":"环境日光转化为电力，不消耗燃料。","asset":"res://runtime/ecology/data/build_assets/solar_panel.png"},
	"ECO_BUILD_SOLAR_COLLECTOR":{"name":"集热板","icon":"solar_panel","description":"根据露天光照向附近环境传热。","asset":"res://runtime/ecology/data/build_assets/solar_panel.png"},
	"ECO_BUILD_RAIN_COLLECTOR":{"name":"集水器","icon":"tank","description":"将真实降雨后的地表水收集到有限储水。","asset":"res://runtime/ecology/data/build_assets/tank.png"},
	"ECO_BUILD_PRESSURE_PLATE":{"name":"压力板","icon":"pressure_plate","description":"根据实际地面实体重量输出条件。","asset":"res://runtime/ecology/data/build_assets/pressure_plate.png"},
	"ECO_BUILD_FLOAT_SWITCH":{"name":"浮球","icon":"sensor","description":"感知相邻容器的本地液位。","asset":"res://runtime/ecology/data/build_assets/sensor.png"},
	"ECO_BUILD_LEVER":{"name":"拉杆","icon":"valve_off","description":"手动接通电路与控制信号。","asset":"res://runtime/ecology/data/build_assets/valve_off.png"},
	"ECO_BUILD_RELAY":{"name":"继电器","icon":"switch","description":"将现有传感信号转为相邻执行动作。","asset":"res://runtime/ecology/data/build_assets/switch.png"},
	"ECO_BUILD_LOGIC_GATE":{"name":"逻辑门","icon":"sensor","description":"组合直接相邻传感器的与、或、非条件。","asset":"res://runtime/ecology/data/build_assets/sensor.png"},
	"ECO_BUILD_LIMIT_SWITCH":{"name":"限位器","icon":"sensor","description":"感知相邻移动平台抵达位置。","asset":"res://runtime/ecology/data/build_assets/sensor.png"},
	"ECO_BUILD_SIGNAL_LAMP":{"name":"信号灯","icon":"lamp","description":"接收控制信号后向实际环境发光。","asset":"res://runtime/ecology/data/build_assets/lamp.png"},
	"ECO_BUILD_NOZZLE":{"name":"喷嘴","icon":"drain","description":"沿既有灌溉路径输出有限水量。","asset":"res://runtime/ecology/data/build_assets/drain.png"},
	"ECO_BUILD_GRINDING_ROLLER":{"name":"研磨辊","icon":"mill","description":"使用原有磨坊的有限物质转换。","asset":"res://runtime/ecology/data/build_assets/mill.png"},
	"ECO_BUILD_CUTTER_MOUNT":{"name":"刀具架","icon":"table","description":"使用现有切割配方与材料扣除。","asset":"res://runtime/ecology/data/build_assets/table.png"},
	"ECO_BUILD_REACTION_VAT":{"name":"反应槽","icon":"barrel","description":"使用现有发酵配方的有限反应。","asset":"res://runtime/ecology/data/build_assets/barrel.png"},
	"ECO_BUILD_BEAM":{"name":"横梁","icon":"shaft","asset":"res://runtime/ecology/data/build_assets/shaft.png","description":"连接支柱并延长屋顶支撑路径。"},
	"ECO_BUILD_BRACE":{"name":"斜撑","icon":"column","asset":"res://runtime/ecology/data/build_assets/column.png","description":"为相邻屋顶提供支撑。"},
	"ECO_BUILD_HINGE":{"name":"铰链","icon":"GOLDENGEAR","description":"接收机械功，驱动相邻开闭机构或推动可移动设施。"},
	"ECO_BUILD_GUIDE_RAIL":{"name":"滑轨","icon":"guide_rail_h","asset":"res://runtime/ecology/data/build_assets/guide_rail_h.png","description":"沿配置轴线连接传动，阻断垂直方向的机械连接。"},
	"ECO_BUILD_MOBILE_PLATFORM":{"name":"移动平台","icon":"mobile_carrier","asset":"res://runtime/ecology/data/build_assets/mobile_carrier.png","description":"安装在滑轨上，消耗机械功沿轨搬运乘员和库存。"},
	"ECO_BUILD_ANCHOR":{"name":"锚点","icon":"column","asset":"res://runtime/ecology/data/build_assets/column.png","description":"固定机械传动连接并提供结构支撑。"},
	"ECO_BUILD_LINK_ROPE":{"name":"连接绳","icon":"env17_rope","asset":"res://runtime/ecology/data/env17_rope.png","description":"连接相邻机械组件并传递有限机械功。"},
	"ECO_BUILD_COUNTERWEIGHT":{"name":"配重块","icon":"anvil","asset":"res://runtime/ecology/data/build_assets/anvil.png","description":"储存有限机械功，可重新释放到连接网络。"},
	"ECO_BUILD_CURTAIN":{"name":"帘子","icon":"tent","asset":"res://runtime/ecology/data/build_assets/tent.png","description":"开闭切换遮光与通行。"},
	"ECO_BUILD_MAT":{"name":"垫子","icon":"mat","asset":"res://runtime/ecology/data/build_assets/mat.png","description":"使用原生休息与睡眠恢复。"},
	"ECO_BUILD_WASHSTAND":{"name":"洗涤台","icon":"sink","asset":"res://runtime/ecology/data/build_assets/sink.png","description":"消耗水网实际水量清洁身体。"},
	"ECO_BUILD_CONTAINER":{"name":"容器","icon":"barrel","asset":"res://runtime/ecology/data/build_assets/barrel.png","description":"储存物品与液体，清空后可以收起搬运。"},
	"ECO_BUILD_DISPLAY_STAND":{"name":"展示台","icon":"table","asset":"res://runtime/ecology/data/build_assets/table.png","description":"陈列实际物品，使用原有库存操作。"},
	"ECO_BUILD_HOOK":{"name":"挂钩","icon":"pulley","asset":"res://runtime/ecology/data/build_assets/pulley.png","description":"收纳一类物品或一件装备，保留实际耐久。"},
	"ECO_BUILD_MEDICAL_TABLE":{"name":"医疗台","icon":"bed","asset":"res://runtime/ecology/data/build_assets/bed.png","description":"消耗急救包扎，复用原生治疗事务。"},
	"ECO_BUILD_TRAINING_TARGET":{"name":"训练靶","icon":"training_target","asset":"res://runtime/ecology/data/build_assets/training_target.png","description":"使用身体打击或当前已配置的简单物理招式，命中消耗靶体耐久并积累对应熟练度。"},
	"ECO_BUILD_HOPPER":{"name":"漏斗","icon":"drain","asset":"res://runtime/ecology/data/build_assets/drain.png","description":"从高架储物设施接收实际物品，进入物流线路。"},
	"ECO_BUILD_CHUTE":{"name":"滑槽","icon":"ramp","asset":"res://runtime/ecology/data/build_assets/ramp.png","description":"按配置方向在真实高差下滑送物品。"},
	"ECO_BUILD_SPLITTER":{"name":"分流器","icon":"conveyor","asset":"res://runtime/ecology/data/build_assets/conveyor.png","description":"在两条有效物流线路之间分配实际货物。"},
	"ECO_BUILD_VALVE":{"name":"阀门","icon":"valve_off","asset":"res://runtime/ecology/data/build_assets/valve_off.png","description":"打开或关闭真实液体网络。"},
	"ECO_BUILD_PISTON":{"name":"活塞","icon":"press","asset":"res://runtime/ecology/data/build_assets/press.png","description":"把有限机械功用于邻接通路开闭和实体定向推动。"},
	"ECO_BUILD_SPRING":{"name":"弹簧","icon":"shaft","asset":"res://runtime/ecology/data/build_assets/shaft.png","description":"储存机械功并按有限预算释放。"},
	"ECO_BUILD_TURNTABLE":{"name":"转盘","icon":"platform","asset":"res://runtime/ecology/data/build_assets/platform.png","description":"将物品物流方向转过直角。"},
	"ECO_BUILD_TIMER":{"name":"计时器","icon":"sensor","asset":"res://runtime/ecology/data/build_assets/sensor.png","description":"按真实生态时钟周期输出控制信号。"},
	"ECO_BUILD_RAILING":{"name":"扶手","icon":"fence","asset":"res://runtime/ecology/data/build_assets/fence.png","description":"低矮实体栏杆，可在高架层安装。"},
	"ECO_BUILD_HATCH":{"name":"活板门","icon":"door_closed","asset":"res://runtime/ecology/data/build_assets/door_closed.png","description":"控制现有多出口洞穴的入口；不会关闭最后一个出口。"},
	"ECO_BUILD_CELLAR":{"name":"地窖入口","icon":"stairs","asset":"res://runtime/ecology/data/build_assets/stairs.png","description":"在空地建造实际地下储藏空间，通过原生洞穴入口进入。"},
	"ECO_BUILD_DRAWBRIDGE":{"name":"吊桥","icon":"bridge","asset":"res://runtime/ecology/data/build_assets/bridge.png","description":"放下后支撑浅水通行，升起后恢复水面阻隔。"},
	"ECO_BUILD_RETAINING_WALL":{"name":"挡土墙","icon":"wall","asset":"res://runtime/ecology/data/build_assets/wall.png","description":"支撑屋顶、阻挡身体，并加快相邻受扰土壤稳定。"},
	"ECO_BUILD_SLUICE":{"name":"闸门","icon":"door_closed","asset":"res://runtime/ecology/data/build_assets/door_closed.png","description":"开闸连接水路，闭闸切断实际储水网络。"},
	"ECO_BUILD_AWNING":{"name":"遮阳棚","icon":"roof","asset":"res://runtime/ecology/data/build_assets/roof.png","description":"减少直射日光，不形成密闭房间。"},
	"ECO_BUILD_VENT":{"name":"通风口","icon":"window","asset":"res://runtime/ecology/data/build_assets/window.png","description":"保持墙体边界并增强室内外温度交换。"},
	"ECO_BUILD_CHIMNEY":{"name":"烟囱","icon":"column","asset":"res://runtime/ecology/data/build_assets/column.png","description":"有支撑的屋顶组件，增加热交换。"},
	"ECO_BUILD_BATH":{"name":"浴缸","icon":"sink","asset":"res://runtime/ecology/data/build_assets/sink.png","description":"消耗连接水网的实际水量，清洗身体。"},
	"ECO_BUILD_TOILET":{"name":"厕所","icon":"sink","asset":"res://runtime/ecology/data/build_assets/sink.png","description":"消耗水并把真实消化残留物转移至邻近土壤。"},
	"ECO_BUILD_CLOTH_RACK":{"name":"衣架","icon":"shelf","asset":"res://runtime/ecology/data/build_assets/shelf.png","description":"有限容量的纺织品储架。"},
	"ECO_BUILD_TRASH_BIN":{"name":"垃圾桶","icon":"barrel","asset":"res://runtime/ecology/data/build_assets/barrel.png","description":"收集可堆肥的植物材料；实际原料转换为有机肥。"},
	"ECO_BUILD_FRIDGE":{"name":"冰箱","icon":"cooler","asset":"res://runtime/ecology/data/build_assets/cooler.png","description":"供电后冷藏实际食物库存，减缓容器中易腐物损耗。"},
	"ECO_BUILD_PLANTER":{"name":"种植槽","icon":"planter","asset":"res://runtime/ecology/data/build_assets/planter.png","description":"允许在种植槽上使用原有树果种植、生长及采收机制。"},
	"ECO_BUILD_ANIMAL_SHED":{"name":"窝棚","icon":"tent","asset":"res://runtime/ecology/data/build_assets/tent.png","description":"真实可通行的休息处，生物自主寻路并恢复体力。"},
	"ECO_BUILD_NEST_BOX":{"name":"巢箱","icon":"cabinet","asset":"res://runtime/ecology/data/build_assets/cabinet.png","description":"给邻近真实树木的巢提供付费筑巢材料。"},
	"ECO_BUILD_PERCH":{"name":"栖木","icon":"platform","asset":"res://runtime/ecology/data/build_assets/platform.png","description":"允许适用身体登上真实高架支点并休息。"},
	"ECO_BUILD_CLIMB_FRAME":{"name":"攀爬架","icon":"ladder","asset":"res://runtime/ecology/data/build_assets/ladder.png","description":"复用原生攀爬动作、身体能力及高架通路。"},
	"ECO_BUILD_HIVE_BOX":{"name":"蜂箱","icon":"chest","asset":"res://runtime/ecology/data/build_assets/chest.png","description":"从邻近花朵消耗真实花蜜，有限生产蜂蜜。"},
	"ECO_BUILD_FERMENTER":{"name":"发酵桶","icon":"barrel","asset":"res://runtime/ecology/data/build_assets/barrel.png","description":"消耗树果进行有时间成本的发酵食品加工。"},
	"ECO_BUILD_FILTER":{"name":"过滤器","icon":"pipe","asset":"res://runtime/ecology/data/build_assets/pipe.png","description":"消耗木炭去除相邻实际水域中的溶质污染。"},
	"ECO_FERMENTED_FRUIT":{"name":"发酵树果","icon":"BERRYCAKE","use":{"hunger":28.0,"thirst":4.0},"description":"利用树果发酵的食品。"},
	"ECO_BUILD_CUTTING_TABLE":{"name":"切割台","icon":"table","asset":"res://runtime/ecology/data/build_assets/table.png","description":"切割木材加工木板，减少体力消耗。"},
	"ECO_BUILD_LOOM":{"name":"织布机","icon":"bench","asset":"res://runtime/ecology/data/build_assets/bench.png","description":"用植物纤维织布，降低耗时和体力。"},
	"ECO_BUILD_PUMP":{"name":"电动水泵","icon":"generator","asset":"res://runtime/ecology/data/build_assets/generator.png","description":"邻近泉眼建造，通电后按小时抽取有限泉水。"},
	"ECO_BUILD_GENERATOR":{"name":"发电机","icon":"generator","asset":"res://runtime/ecology/data/build_assets/generator.png","description":"燃烧木炭，按实际燃烧时长每小时产生最多24单位电能。"},
	"ECO_BUILD_BATTERY":{"name":"蓄电池","icon":"battery","asset":"res://runtime/ecology/data/build_assets/battery.png","description":"存储最多120单位电能，可回收附近已有环境残余电能。"},
	"ECO_BUILD_WIRE":{"name":"电线","icon":"pipe","asset":"res://runtime/ecology/data/build_assets/pipe.png","description":"连接相邻电气设施。"},
	"ECO_BUILD_SWITCH":{"name":"开关","icon":"switch","asset":"res://runtime/ecology/data/build_assets/switch.png","description":"控制电网导通；关断立即停用负载。"},
	"ECO_BUILD_SENSOR":{"name":"传感器","icon":"sensor","asset":"res://runtime/ecology/data/build_assets/sensor.png","description":"有电时按配置检测光照、温度或土壤湿度；通过邻接或电线发送信号。"},
	"ECO_BUILD_ACTUATOR":{"name":"执行器","icon":"switch","asset":"res://runtime/ecology/data/build_assets/switch.png","description":"有电且收到传感信号时，执行已配置的开关指令。"},
	"ECO_BUILD_MOTOR":{"name":"电动机","icon":"mill","asset":"res://runtime/ecology/data/build_assets/mill.png","description":"将每小时实际消耗的4单位电能转换为有限机械功，通过传动组件驱动设施。"},
	"ECO_BUILD_SHAFT":{"name":"传动轴","icon":"shaft","asset":"res://runtime/ecology/data/build_assets/shaft.png","description":"连接邻接机械组件，可手动输入机械功；传动比1:1。"},
	"ECO_BUILD_GEAR":{"name":"齿轮","icon":"GOLDENGEAR","description":"传动比2:1，以行程换取力矩；有传动损耗。"},
	"ECO_BUILD_PULLEY":{"name":"滑轮","icon":"pulley","asset":"res://runtime/ecology/data/build_assets/pulley.png","description":"传递机械功，可牵引相邻通路开闭，或在相邻地面与高架储物设施之间提升、降下货物。"},
	"ECO_BUILD_HEATER":{"name":"加热器","icon":"heater","asset":"res://runtime/ecology/data/build_assets/heater.png","description":"供电后提高邻近房间温度。"},
	"ECO_BUILD_COOLER":{"name":"冷却器","icon":"cooler","asset":"res://runtime/ecology/data/build_assets/cooler.png","description":"供电后降低邻近房间温度。"},
	"ECO_BUILD_FAN":{"name":"风扇","icon":"mixer","asset":"res://runtime/ecology/data/build_assets/mixer.png","description":"供电后产生局部空气流动与高温体感降温。"},
	"ECO_BUILD_MILL":{"name":"磨坊","icon":"mill","asset":"res://runtime/ecology/data/build_assets/mill.png","description":"研磨原石，消耗原料，降低加工体力。"},
	"ECO_BUILD_PRESS":{"name":"压榨机","icon":"press","asset":"res://runtime/ecology/data/build_assets/press.png","description":"使用实有树果与水壶制作饮料。"},
	"ECO_BUILD_MIXER":{"name":"搅拌机","icon":"mixer","asset":"res://runtime/ecology/data/build_assets/mixer.png","description":"用真实树果混合制作食物。"},
	"ECO_BUILD_KILN":{"name":"窑炉","icon":"kiln","asset":"res://runtime/ecology/data/build_assets/kiln.png","description":"消耗燃料，供木材炭化加工。"},
	"ECO_BUILD_DRY_RACK":{"name":"晾晒架","icon":"shelf","asset":"res://runtime/ecology/data/build_assets/shelf.png","description":"在白天干燥天气中晾晒树果。"},
	"ECO_BUILD_CONVEYOR":{"name":"传送带","icon":"conveyor","asset":"res://runtime/ecology/data/build_assets/conveyor.png","description":"按配置方向每小时转运一件材料，可连接转弯；有限缓存。"},
	"ECO_BUILD_MIRROR":{"name":"镜子","icon":"mirror","asset":"res://runtime/ecology/data/build_assets/mirror.png","description":"检查身体状态。"},
	"ECO_BUILD_NOTICE_BOARD":{"name":"公告板","icon":"notice_board","asset":"res://runtime/ecology/data/build_assets/notice_board.png","description":"显示附近人类及建筑数量。"},
	"ECO_BUILD_DRINK_TROUGH":{"name":"饮水槽","icon":"sink","asset":"res://runtime/ecology/data/build_assets/sink.png","description":"储存30单位饮水，与相邻水路相通。"},
	"ECO_BUILD_IRRIGATION":{"name":"灌溉渠","icon":"pipe","asset":"res://runtime/ecology/data/build_assets/pipe.png","description":"连接储水网络，并以有限流量灌溉附近土壤。"},
	"ECO_BUILD_SPRINKLER":{"name":"喷灌器","icon":"drain","asset":"res://runtime/ecology/data/build_assets/drain.png","description":"每小时从连接水箱取水给相邻土壤补水。"},
	"ECO_BUILD_FEED_TROUGH":{"name":"饲料槽","icon":"barrel","asset":"res://runtime/ecology/data/build_assets/barrel.png","description":"储存可食用树果，供相邻生物进食。"},
	"ECO_BUILD_WINDOW":{"name":"窗户","icon":"window","asset":"res://runtime/ecology/data/build_assets/window.png","description":"作为房间边界并支撑屋顶。"},
	"ECO_BUILD_COLUMN":{"name":"柱子","icon":"column","asset":"res://runtime/ecology/data/build_assets/column.png","description":"支撑连续屋顶，不形成密闭边界。"},
	"ECO_BUILD_FENCE_GATE":{"name":"栅栏门","icon":"door_closed","asset":"res://runtime/ecology/data/build_assets/door_closed.png","description":"低矮开关式通行设施。"},
	"ECO_BUILD_FOUNDATION":{"name":"地基","icon":"foundation","asset":"res://runtime/ecology/data/build_assets/foundation.png","description":"与家具、墙及屋顶分层共存。"},
	"ECO_BUILD_ROAD":{"name":"路面","icon":"road","asset":"res://runtime/ecology/data/build_assets/road.png","description":"降低实际步行耗能。"},
	"ECO_BUILD_SHELF":{"name":"货架","icon":"shelf","asset":"res://runtime/ecology/data/build_assets/shelf.png","description":"储存40类物品。"},
	"ECO_BUILD_STOVE":{"name":"炉灶","icon":"stove","asset":"res://runtime/ecology/data/build_assets/stove.png","description":"消耗木材2，燃烧150分钟，供烹饪和取暖。"},
	"ECO_BUILD_SINK":{"name":"水槽","icon":"sink","asset":"res://runtime/ecology/data/build_assets/sink.png","description":"通过相邻管道从有限水箱存取水。"},
	"ECO_BUILD_TANK":{"name":"水箱","icon":"tank","asset":"res://runtime/ecology/data/build_assets/tank.png","description":"储存160单位水。"},
	"ECO_BUILD_PIPE":{"name":"管道","icon":"pipe","asset":"res://runtime/ecology/data/build_assets/pipe.png","description":"连通储水设施，按需输水。"},
	"ECO_BUILD_DRAIN":{"name":"排水口","icon":"drain","asset":"res://runtime/ecology/data/build_assets/drain.png","description":"将有限水量排入邻近土壤。"},
	"ECO_BUILD_WELL":{"name":"水井","icon":"well","asset":"res://runtime/ecology/data/build_assets/well.png","description":"在实际泉眼旁建造并抽取有限泉水。"},
	"ECO_BUILD_SIGN":{"name":"路标","icon":"sign","asset":"res://runtime/ecology/data/build_assets/sign.png","description":"右键查看位置坐标。"},
	"ECO_BUILD_STAIRS":{"name":"楼梯","icon":"stairs","asset":"res://runtime/ecology/data/build_assets/stairs.png","description":"可登上相邻高架通路，沿实际高度运动。"},
	"ECO_BUILD_LADDER":{"name":"梯子","icon":"ladder","asset":"res://runtime/ecology/data/build_assets/ladder.png","description":"需要攀爬能力或手足，供垂直通行。"},
	"ECO_BUILD_RAMP":{"name":"坡道","icon":"ramp","asset":"res://runtime/ecology/data/build_assets/ramp.png","description":"斜向进入高架通路。"},
	"ECO_BUILD_PLATFORM":{"name":"高架平台","icon":"platform","asset":"res://runtime/ecology/data/build_assets/platform.png","description":"连接相邻楼梯、梯子、坡道，提供高架通行面。"},
	"ECO_PLANK":{"name":"木板","icon":"WOODPLANK","description":"加工木材，制作装备与未来的建筑材料。"},
	"ECO_STONE_BLADE":{"name":"石制砍刀","icon":"OBSIDIANBLADE","slot":"hand","durability":60,"work":"wood","work_damage":1.8,"work_cost":0.7,"attack":1.35,"reach":12.0,"repair":{"ECO_STONE":2},"description":"砍伐效率提高80%，耗费体力减少30%；可挥砍。"},
	"ECO_STONE_HAMMER":{"name":"石锤","icon":"HAMMER","slot":"hand","durability":72,"work":"stone","work_damage":2.0,"work_cost":0.65,"attack":1.25,"reach":8.0,"repair":{"ECO_STONE":2},"description":"开采效率翻倍，耗费体力减少35%；可挥击。"},
	"ECO_METAL_BLADE":{"name":"金属砍刀","icon":"SILVERSWORD","slot":"hand","durability":120,"work":"wood","work_damage":2.4,"work_cost":0.55,"attack":1.65,"reach":16.0,"repair":{"ECO_RAW_METAL":3},"description":"高效砍伐与近战；原料金属来自世界中的真实库存。"},
	"ECO_STONE_SHIELD":{"name":"石片盾","icon":"ROCKY_SHIELD","slot":"offhand","durability":80,"protection":0.22,"repair":{"ECO_STONE":2},"description":"减免22%受到的攻击伤害，每次挡击损耗耐久。"},
	"ECO_FIELD_ARMOR":{"name":"简易护甲","icon":"BATTLEVEST","slot":"body","durability":100,"protection":0.18,"repair":{"ECO_PLANK":1,"ECO_RAW_METAL":2},"description":"减免18%受到的攻击伤害，可与盾牌叠乘。"},
	"ECO_FIBER":{"name":"纤维","icon":"BALLOFYARN","description":"从草丛或蛛网采集的可编织纤维，沿用同一材料库存。"},
	"ECO_SLEEPING_BAG":{"name":"编织睡袋","icon":"sleeping_bag","asset":"res://runtime/ecology/data/camp_assets/sleeping_bag.png","slot":"camp","durability":240,"sleep_bonus":1.5,"repair":{"ECO_FIBER":6},"description":"装备后睡觉自动铺开；睡眠恢复提升50%。每5游戏分钟磨损1点。"},
	"ECO_TORCH":{"name":"火把","icon":"Torch_1","asset":"res://runtime/ecology/data/camp_assets/Torch_1.png","slot":"offhand","durability":24,"light":true,"repair":{"ECO_WOOD":2,"ECO_FIBER":2},"description":"黑暗中自动点亮，睡觉熄灭；每点燃5游戏分钟消耗1燃料，可重新填充。"},
	"ECO_CORD":{"name":"纤维绳","icon":"rope","asset":"res://runtime/ecology/data/env17_rope.png","description":"编织材料，用于绑扎装备及搭建绳索设施。"},
	"ECO_BUILD_ROPE":{"name":"绳索障碍","icon":"rope","asset":"res://runtime/ecology/data/env17_rope.png","description":"可部署和收起的低矮绳索障碍，降低地面通过速度。"},
	"ECO_BUILD_TRAP":{"name":"捕兽陷阱","icon":"trap","asset":"res://runtime/ecology/data/env17_trap.png","description":"地面接触触发一次伤害，消耗耐久；修理后可再次使用。"},
	"ECO_HONEY":{"name":"蜂蜜","icon":"honey","asset":"res://runtime/ecology/data/env17_honey.png","use":{"hunger":16.0,"thirst":0.0},"description":"从有限蜂巢库存采集，可直接食用。"},
	"ECO_SOIL":{"name":"松土","icon":"mound","asset":"res://runtime/ecology/data/env17_mound.png","description":"采自天然松土堆的有限地表材料，可用于堆肥。"},
	"ECO_CLOTH":{"name":"粗布","icon":"DESCENDANTCLOTH","description":"植物纤维织成的布，用于包扎和防具。"},
	"ECO_DRESSING":{"name":"急救包扎","icon":"MIRAGECLOTH","use":{"hp":12.0},"description":"使用一份恢复12点生命；满血或倒下时不可使用。"},
	"ECO_RATION":{"name":"树果干粮","icon":"BERRYCAKE","use":{"hunger":34.0,"thirst":5.0},"description":"便携食物，恢复34饱食、5水分；由实际树果加工。"},
	"ECO_CANTEEN":{"name":"空水壶","icon":"DAYBREAKFLASK","description":"在可饮用水源旁右键灌装，装满5单位水。"},
	"ECO_CANTEEN_FULL":{"name":"满水壶","icon":"HOLYWATER","use":{"thirst":40.0},"returns":"ECO_CANTEEN","description":"喝下40水分，饮用后返还空壶，可再次灌装。"},
	"ECO_FRUIT_DRINK":{"name":"树果饮料","icon":"BERRYDRINK","use":{"hunger":18.0,"thirst":44.0},"returns":"ECO_CANTEEN","description":"用满水壶和树果调配；恢复18饱食、44水分，返还空壶。"},
	"ECO_METAL_HAMMER":{"name":"金属重锤","icon":"PERFECTHAMMER","slot":"hand","durability":144,"work":"stone","work_damage":3.0,"work_cost":0.45,"attack":1.6,"reach":12.0,"repair":{"ECO_RAW_METAL":3},"description":"采矿伤害75，消耗体力4.5；可用作近战武器。"},
	"ECO_WOVEN_VEST":{"name":"编织护衣","icon":"WINTER_CLOTHES","slot":"body","durability":65,"protection":0.10,"repair":{"ECO_CLOTH":1},"description":"低成本防护，减免10%伤害。"},
	"ECO_METAL_SHIELD":{"name":"金属包边盾","icon":"TITAN_SHIELD","slot":"offhand","durability":150,"protection":0.30,"repair":{"ECO_RAW_METAL":3},"description":"减免30%伤害，耐久高于石片盾。"},
	"ECO_HIKING_BOOTS":{"name":"轻便徒步靴","icon":"IN_HIKINGBOOTS","slot":"feet","durability":480,"move_cost":0.50,"repair":{"ECO_CLOTH":1,"ECO_CORD":1},"description":"步行体力消耗减半，每实际移动一格损耗1耐久。"},
	"ECO_LANTERN":{"name":"防风提灯","icon":"HARVESTLAMP","slot":"offhand","durability":60,"light":true,"light_scale":1.85,"repair":{"ECO_WOOD":4,"ECO_CORD":1},"description":"黑暗照明300游戏分钟，照明范围比火把更大；补充燃料后继续使用。"},
	"ECO_BUILD_FLOOR":{"name":"地板","icon":"floor","asset":"res://runtime/ecology/data/build_assets/floor.png","description":"可放置的木质地面，允许通行。"},
	"ECO_BUILD_BRIDGE":{"name":"浅水栈桥","icon":"bridge","asset":"res://runtime/ecology/data/build_assets/bridge.png","description":"在有陆岸支撑的浅水格搭建，允许陆生角色通行，不会排干水体。"},
	"ECO_BUILD_WALL":{"name":"墙壁","icon":"wall","asset":"res://runtime/ecology/data/build_assets/wall.png","description":"阻挡地面移动与近地攻击的墙体。"},
	"ECO_BUILD_FENCE":{"name":"围栏","icon":"fence","asset":"res://runtime/ecology/data/build_assets/fence.png","description":"低矮金属围栏，阻挡地面移动；不充当屋顶支柱或密闭墙体。可拆除回收。"},
	"ECO_BUILD_DOOR":{"name":"门","icon":"door_closed","asset":"res://runtime/ecology/data/build_assets/door_closed.png","description":"右键开关，关闭后阻挡通行。"},
	"ECO_BUILD_BENCH":{"name":"工作台","icon":"bench","asset":"res://runtime/ecology/data/build_assets/bench.png","description":"相邻制作所需时间减少30%。"},
	"ECO_BUILD_FIRE":{"name":"篝火","icon":"fire_on","asset":"res://runtime/ecology/data/build_assets/fire_on.png","description":"消耗木材2，燃烧120游戏分钟；提供光照与烹饪条件。"},
	"ECO_BUILD_CHEST":{"name":"储物箱","icon":"chest","asset":"res://runtime/ecology/data/build_assets/chest.png","description":"可存放24类材料、食物和生活用品。"},
	"ECO_BUILD_TENT":{"name":"帐篷","icon":"tent","asset":"res://runtime/ecology/data/build_assets/tent.png","description":"可在帐篷位置睡眠；恢复效率提高25%。"},
	"ECO_COOKED_FRUIT":{"name":"烤树果","icon":"BERRYCAKE","use":{"hunger":42.0,"thirst":4.0},"description":"在燃烧的篝火旁加工，恢复42饱食、4水分。"},
	"ECO_BUILD_ROOF":{"name":"屋顶","icon":"roof","asset":"res://runtime/ecology/data/build_assets/roof.png","description":"覆盖在地板、家具或空地上方；连续屋顶和封闭墙门构成室内。"},
	"ECO_BUILD_BED":{"name":"床","icon":"bed","asset":"res://runtime/ecology/data/build_assets/bed.png","description":"在床所在格睡眠，恢复效率提高75%，不磨损睡袋。"},
	"ECO_BUILD_CHAIR":{"name":"椅子","icon":"chair","asset":"res://runtime/ecology/data/build_assets/chair.png","description":"在椅子所在格休息，体力及生命恢复提高35%。"},
	"ECO_BUILD_TABLE":{"name":"桌子","icon":"table","asset":"res://runtime/ecology/data/build_assets/table.png","description":"用于树果冷食加工，不消耗火源。"},
	"ECO_BUILD_LAMP":{"name":"灯","icon":"lamp","asset":"res://runtime/ecology/data/build_assets/lamp.png","description":"消耗木材1，照明180游戏分钟，可提前熄灭。"},
	"ECO_BUILD_BARREL":{"name":"储水桶","icon":"barrel","asset":"res://runtime/ecology/data/build_assets/barrel.png","description":"最多储存40单位饮用水；通过水壶存入、取出，也可直接饮用。"},
	"ECO_BUILD_CABINET":{"name":"柜子","icon":"cabinet","asset":"res://runtime/ecology/data/build_assets/cabinet.png","description":"储存32类材料及生活用品，使用现有储物界面。"},
	"ECO_FRUIT_SALAD":{"name":"树果拼盘","icon":"BERRYCAKE","use":{"hunger":38.0,"thirst":12.0},"description":"在圆桌旁加工树果，恢复38饱食和12水分。"},
	"ECO_BUILD_SMELTER":{"name":"熔炉","icon":"smelter","asset":"res://runtime/ecology/data/build_assets/smelter.png","description":"木炭×2维持120分钟炉火；冶炼矿物需要实际炉火。"},
	"ECO_BUILD_ANVIL":{"name":"铁砧","icon":"anvil","asset":"res://runtime/ecology/data/build_assets/anvil.png","description":"用于锻造精炼金属装备；不替代熔炉。"},
	"ECO_BUILD_COMPOST":{"name":"堆肥槽","icon":"compost_bin","asset":"res://runtime/ecology/data/build_assets/compost_bin.png","description":"利用树果和植物纤维加工有机肥。"},
	"ECO_CHARCOAL":{"name":"木炭","icon":"charcoal","asset":"res://runtime/ecology/data/build_assets/charcoal.png","description":"用篝火加工木材获得的熔炉燃料。"},
	"ECO_REFINED_METAL":{"name":"精炼金属锭","icon":"refined_metal","asset":"res://runtime/ecology/data/build_assets/refined_metal.png","description":"原料金属经熔炉冶炼，可用于高阶装备。"},
	"ECO_COMPOST":{"name":"有机肥","icon":"MULCHBOX","description":"给树果植株施用，增加最多12点土壤肥力；不直接推进生长。"},
	"ECO_DRIED_FRUIT":{"name":"树果干","icon":"BERRYBOX","use":{"hunger":22.0,"thirst":0.0},"description":"低水分便携食物；三颗树果烘干为两份。"},
	"ECO_FORGED_BLADE":{"name":"锻造砍刀","icon":"SILVERSWORD","slot":"hand","durability":180,"work":"wood","work_damage":3.0,"work_cost":0.42,"attack":1.8,"reach":16.0,"repair":{"ECO_REFINED_METAL":2},"description":"砍伐效率为空手3倍，体力消耗42%，可用于近战。"},
	"ECO_FORGED_HAMMER":{"name":"锻造矿锤","icon":"PERFECTHAMMER","slot":"hand","durability":200,"work":"stone","work_damage":3.6,"work_cost":0.38,"attack":1.8,"reach":12.0,"repair":{"ECO_REFINED_METAL":2},"description":"采矿效率为空手3.6倍，体力消耗38%，可用于近战。"}
}
static var GOODS:Dictionary=MaterialCatalog.goods(BASE_GOODS)
const BASE_RECIPES={
	"build_ball_press":{"out":"ECO_BUILD_BALL_PRESS","quantity":1,"in":{"ECO_METAL_PLATE":4,"ECO_MOTOR":1,"ECO_GEAR":2,"ECO_CIRCUIT":2,"ECO_CHIP":1},"minutes":45,"energy":10,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_research_lab":{"out":"ECO_BUILD_RESEARCH_LAB","quantity":1,"in":{"ECO_METAL_PLATE":4,"ECO_GLASS":2,"ECO_CIRCUIT":2,"ECO_CHIP":1,"ECO_DISPLAY":1},"minutes":40,"energy":8,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_radio":{"out":"ECO_BUILD_RADIO","quantity":1,"in":{"ECO_METAL_PLATE":2,"ECO_WIRE":4,"ECO_CIRCUIT":2,"ECO_CHIP":1,"ECO_DISPLAY":1},"minutes":35,"energy":7,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_teleporter":{"out":"ECO_BUILD_TELEPORTER","quantity":1,"in":{"ECO_METAL_PLATE":6,"ECO_QUARTZ":4,"ECO_WIRE":6,"ECO_CIRCUIT":3,"ECO_CHIP":2},"minutes":60,"energy":12,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"tm_blank":{"out":"ECO_TM_BLANK","quantity":1,"in":{"ECO_CHIP":1,"ECO_CIRCUIT":1,"ECO_GLASS":1},"minutes":15,"energy":4,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_tm_writer":{"out":"ECO_BUILD_TM_WRITER","quantity":1,"in":{"ECO_METAL_PLATE":3,"ECO_WIRE":4,"ECO_CIRCUIT":2,"ECO_CHIP":1,"ECO_DISPLAY":1},"minutes":40,"energy":8,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_generator_components":{"name":"发电机（零件组装）","out":"ECO_BUILD_GENERATOR","quantity":1,"in":{"ECO_MOTOR":1,"ECO_WIRE":4,"ECO_BEARING":2,"ECO_METAL_PLATE":4},"minutes":35,"energy":8,"station":"ECO_BUILD_BENCH"},
	"build_pump_components":{"name":"水泵（零件组装）","out":"ECO_BUILD_PUMP","quantity":1,"in":{"ECO_MOTOR":1,"ECO_METAL_PLATE":3,"ECO_WIRE":2,"ECO_GEAR":1},"minutes":30,"energy":7,"station":"ECO_BUILD_BENCH"},
	"build_sensor_components":{"name":"传感器（电子装配）","out":"ECO_BUILD_SENSOR","quantity":1,"in":{"ECO_CIRCUIT":1,"ECO_CHIP":1,"ECO_GLASS":1},"minutes":15,"energy":4,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_actuator_components":{"name":"执行器（电子装配）","out":"ECO_BUILD_ACTUATOR","quantity":1,"in":{"ECO_MOTOR":1,"ECO_CIRCUIT":1,"ECO_WIRE":2},"minutes":20,"energy":5,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_fan_components":{"name":"风扇（零件组装）","out":"ECO_BUILD_FAN","quantity":1,"in":{"ECO_MOTOR":1,"ECO_METAL_PLATE":2,"ECO_WIRE":1},"minutes":20,"energy":5,"station":"ECO_BUILD_BENCH"},
	"brick":{"out":"ECO_BRICK","quantity":2,"in":{"ECO_CLAY":3},"minutes":20,"energy":4,"station":"ECO_BUILD_KILN","hot":true},
	"glass":{"out":"ECO_GLASS","quantity":2,"in":{"ECO_QUARTZ":3},"minutes":30,"energy":5,"station":"ECO_BUILD_SMELTER","hot":true},
	"steel":{"out":"ECO_STEEL","quantity":2,"in":{"ECO_REFINED_METAL":2,"ECO_CHARCOAL":1},"minutes":35,"energy":6,"station":"ECO_BUILD_SMELTER","hot":true},
	"metal_plate":{"out":"ECO_METAL_PLATE","quantity":2,"in":{"ECO_STEEL":2},"minutes":15,"energy":4,"station":"ECO_BUILD_ANVIL"},
	"wire":{"out":"ECO_WIRE","quantity":4,"in":{"ECO_REFINED_METAL":1},"minutes":10,"energy":3,"station":"ECO_BUILD_ANVIL"},
	"gear_component":{"out":"ECO_GEAR","quantity":2,"in":{"ECO_STEEL":1},"minutes":15,"energy":4,"station":"ECO_BUILD_ANVIL"},
	"bearing":{"out":"ECO_BEARING","quantity":2,"in":{"ECO_STEEL":1,"ECO_REFINED_METAL":1},"minutes":15,"energy":4,"station":"ECO_BUILD_ANVIL"},
	"motor":{"out":"ECO_MOTOR","quantity":1,"in":{"ECO_WIRE":4,"ECO_GEAR":1,"ECO_BEARING":2,"ECO_METAL_PLATE":1},"minutes":25,"energy":6,"station":"ECO_BUILD_BENCH"},
	"insulator":{"out":"ECO_INSULATOR","quantity":2,"in":{"ECO_GLASS":1,"ECO_CLOTH":1},"minutes":10,"energy":3,"station":"ECO_BUILD_BENCH"},
	"battery_cell":{"out":"ECO_BATTERY_CELL","quantity":1,"in":{"ECO_METAL_PLATE":1,"ECO_CHARCOAL":2,"ECO_WIRE":2,"ECO_INSULATOR":1},"minutes":25,"energy":5,"station":"ECO_BUILD_BENCH"},
	"build_electronics":{"out":"ECO_BUILD_ELECTRONICS","quantity":1,"in":{"ECO_METAL_PLATE":4,"ECO_WIRE":6,"ECO_INSULATOR":3,"ECO_GLASS":2},"minutes":40,"energy":10,"station":"ECO_BUILD_BENCH"},
	"circuit":{"out":"ECO_CIRCUIT","quantity":2,"in":{"ECO_WIRE":2,"ECO_INSULATOR":1,"ECO_METAL_PLATE":1},"minutes":20,"energy":5,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"logic_chip":{"out":"ECO_CHIP","quantity":1,"in":{"ECO_CIRCUIT":1,"ECO_QUARTZ":2},"minutes":30,"energy":6,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"display":{"out":"ECO_DISPLAY","quantity":1,"in":{"ECO_GLASS":2,"ECO_CIRCUIT":1,"ECO_CHIP":1},"minutes":25,"energy":5,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_heal_machine":{"out":"ECO_BUILD_HEAL_MACHINE","quantity":1,"in":{"ECO_METAL_PLATE":6,"ECO_WIRE":4,"ECO_MOTOR":1,"ECO_CIRCUIT":2,"ECO_CHIP":1,"ECO_DISPLAY":1},"minutes":60,"energy":12,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_pc":{"out":"ECO_BUILD_PC","quantity":1,"in":{"ECO_METAL_PLATE":3,"ECO_WIRE":4,"ECO_CHIP":2,"ECO_DISPLAY":1,"ECO_CIRCUIT":2},"minutes":40,"energy":8,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	"build_incubator":{"out":"ECO_BUILD_INCUBATOR","quantity":1,"in":{"ECO_GLASS":4,"ECO_METAL_PLATE":4,"ECO_CIRCUIT":2,"ECO_CHIP":1,"ECO_DISPLAY":1},"minutes":45,"energy":9,"station":"ECO_BUILD_ELECTRONICS","powered":true},
	# Nine withered-fruit fertilizer uses the existing compost work path.
	"legacy_apriplum_compost":{"out":"APRIPLUM_COMPOST","quantity":1,"in":{"WITHERED_APRIPLUM":2,"ECO_SOIL":1},"minutes":15,"energy":2.0,"name":"球果肥料"},
	"legacy_apriplum_soil":{"out":"ECO_COMPOST","quantity":1,"in":{"APRIPLUM_COMPOST":1},"minutes":5,"energy":1.0,"name":"球果肥料还田"},
	# Original LifeIndustries medicine ingredient ratios, using the
	# ecology hive's actual harvested honey stock instead of a second hive.
	"legacy_potion":{"out":"POTION","quantity":1,"in":{"ORANBERRY":3,"ECO_HONEY":1},"minutes":15,"energy":4.0,"station":"ECO_BUILD_BENCH","name":"伤药"},
	"legacy_antidote":{"out":"ANTIDOTE","quantity":1,"in":{"PECHABERRY":3,"ECO_HONEY":1},"minutes":15,"energy":4.0,"station":"ECO_BUILD_BENCH","name":"解毒药"},
	# Standard ball access uses the same apricorn and metal crafting owner.
	"legacy_pokeball":{"out":"POKEBALL","quantity":1,"in":{"REDAPRICORN":1,"ECO_RAW_METAL":1},"minutes":10,"energy":3.0,"station":"ECO_BUILD_BENCH","name":"精灵球"},
	"legacy_greatball":{"out":"GREATBALL","quantity":1,"in":{"BLUEAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":15,"energy":4.0,"station":"ECO_BUILD_BENCH","name":"超级球"},
	"legacy_ultraball":{"out":"ULTRABALL","quantity":1,"in":{"BLACKAPRICORN":1,"ECO_REFINED_METAL":2},"minutes":25,"energy":6.0,"station":"ECO_BUILD_BENCH","name":"高级球"},
	"legacy_honey":{"out":"HONEY","quantity":1,"in":{"ECO_HONEY":1},"minutes":5,"energy":1.0,"name":"甜甜蜜"},
	"build_pontoon":{"out":"ECO_BUILD_PONTOON","quantity":1,"in":{"ECO_PLANK":4},"minutes":20,"energy":5},
	"build_buffer":{"out":"ECO_BUILD_BUFFER","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_radiator":{"out":"ECO_BUILD_RADIATOR","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_heat_exchanger":{"out":"ECO_BUILD_HEAT_EXCHANGER","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_compressor":{"out":"ECO_BUILD_COMPRESSOR","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_sieve":{"out":"ECO_BUILD_SIEVE","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_mold":{"out":"ECO_BUILD_MOLD","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_settling_tank":{"out":"ECO_BUILD_SETTLING_TANK","quantity":1,"in":{"ECO_PLANK":4},"minutes":20,"energy":5},
	"build_evaporator":{"out":"ECO_BUILD_EVAPORATOR","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_condenser":{"out":"ECO_BUILD_CONDENSER","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_counter":{"out":"ECO_BUILD_COUNTER","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_alarm":{"out":"ECO_BUILD_ALARM","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_regulator":{"out":"ECO_BUILD_REGULATOR","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"mold_foundation":{"out":"ECO_BUILD_FOUNDATION","quantity":1,"in":{"ECO_STONE":3,"ECO_CLAY":1},"minutes":15,"energy":4,"station":"ECO_BUILD_MOLD"},
	"build_coupling_plate":{"out":"ECO_BUILD_COUPLING_PLATE","quantity":1,"in":{"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_support_frame":{"out":"ECO_BUILD_SUPPORT_FRAME","quantity":1,"in":{"ECO_PLANK":5,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_cantilever":{"out":"ECO_BUILD_CANTILEVER","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_universal_joint":{"out":"ECO_BUILD_UNIVERSAL_JOINT","quantity":1,"in":{"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_rail_turnout":{"out":"ECO_BUILD_RAIL_TURNOUT","quantity":1,"in":{"ECO_RAW_METAL":5},"minutes":20,"energy":5},
	"build_hand_crank":{"out":"ECO_BUILD_HAND_CRANK","quantity":1,"in":{"ECO_RAW_METAL":2,"ECO_PLANK":1},"minutes":20,"energy":5},
	"build_flywheel":{"out":"ECO_BUILD_FLYWHEEL","quantity":1,"in":{"ECO_RAW_METAL":6},"minutes":20,"energy":5},
	"build_clutch":{"out":"ECO_BUILD_CLUTCH","quantity":1,"in":{"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_brake":{"out":"ECO_BUILD_BRAKE","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_gearbox":{"out":"ECO_BUILD_GEARBOX","quantity":1,"in":{"ECO_RAW_METAL":5},"minutes":20,"energy":5},
	"build_wind_rotor":{"out":"ECO_BUILD_WIND_ROTOR","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":3,"ECO_CLOTH":2},"minutes":20,"energy":5},
	"build_water_wheel":{"out":"ECO_BUILD_WATER_WHEEL","quantity":1,"in":{"ECO_PLANK":5,"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_solar_panel":{"out":"ECO_BUILD_SOLAR_PANEL","quantity":1,"in":{"ECO_RAW_METAL":4,"ECO_QUARTZ":3},"minutes":20,"energy":5},
	"build_solar_collector":{"out":"ECO_BUILD_SOLAR_COLLECTOR","quantity":1,"in":{"ECO_RAW_METAL":4,"ECO_QUARTZ":2},"minutes":20,"energy":5},
	"build_rain_collector":{"out":"ECO_BUILD_RAIN_COLLECTOR","quantity":1,"in":{"ECO_PLANK":4,"ECO_CLOTH":3},"minutes":20,"energy":5},
	"build_pressure_plate":{"out":"ECO_BUILD_PRESSURE_PLATE","quantity":1,"in":{"ECO_RAW_METAL":2,"ECO_PLANK":2},"minutes":20,"energy":5},
	"build_float_switch":{"out":"ECO_BUILD_FLOAT_SWITCH","quantity":1,"in":{"ECO_RAW_METAL":2,"ECO_CORD":1},"minutes":20,"energy":5},
	"build_lever":{"out":"ECO_BUILD_LEVER","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_relay":{"out":"ECO_BUILD_RELAY","quantity":1,"in":{"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_logic_gate":{"out":"ECO_BUILD_LOGIC_GATE","quantity":1,"in":{"ECO_RAW_METAL":3,"ECO_QUARTZ":1},"minutes":20,"energy":5},
	"build_limit_switch":{"out":"ECO_BUILD_LIMIT_SWITCH","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_signal_lamp":{"out":"ECO_BUILD_SIGNAL_LAMP","quantity":1,"in":{"ECO_RAW_METAL":2,"ECO_QUARTZ":1},"minutes":20,"energy":5},
	"build_nozzle":{"out":"ECO_BUILD_NOZZLE","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_grinding_roller":{"out":"ECO_BUILD_GRINDING_ROLLER","quantity":1,"in":{"ECO_STONE":4,"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_cutter_mount":{"out":"ECO_BUILD_CUTTER_MOUNT","quantity":1,"in":{"ECO_PLANK":3,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_reaction_vat":{"out":"ECO_BUILD_REACTION_VAT","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_beam":{"out":"ECO_BUILD_BEAM","quantity":1,"in":{"ECO_PLANK":4,"ECO_CORD":1},"minutes":20,"energy":5},
	"build_brace":{"out":"ECO_BUILD_BRACE","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":1},"minutes":20,"energy":5},
	"build_hinge":{"out":"ECO_BUILD_HINGE","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_guide_rail":{"out":"ECO_BUILD_GUIDE_RAIL","quantity":1,"in":{"ECO_RAW_METAL":4},"minutes":20,"energy":5},
	"build_mobile_platform":{"out":"ECO_BUILD_MOBILE_PLATFORM","quantity":1,"in":{"ECO_PLANK":6,"ECO_RAW_METAL":4},"minutes":30,"energy":8},
	"build_anchor":{"out":"ECO_BUILD_ANCHOR","quantity":1,"in":{"ECO_STONE":4,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_link_rope":{"out":"ECO_BUILD_LINK_ROPE","quantity":1,"in":{"ECO_CORD":3},"minutes":20,"energy":5},
	"build_counterweight":{"out":"ECO_BUILD_COUNTERWEIGHT","quantity":1,"in":{"ECO_STONE":6,"ECO_CORD":2},"minutes":20,"energy":5},
	"build_curtain":{"out":"ECO_BUILD_CURTAIN","quantity":1,"in":{"ECO_CLOTH":3,"ECO_CORD":2},"minutes":20,"energy":5},
	"build_mat":{"out":"ECO_BUILD_MAT","quantity":1,"in":{"ECO_CLOTH":3,"ECO_FIBER":4},"minutes":20,"energy":5},
	"build_washstand":{"out":"ECO_BUILD_WASHSTAND","quantity":1,"in":{"ECO_PLANK":3,"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_container":{"out":"ECO_BUILD_CONTAINER","quantity":1,"in":{"ECO_PLANK":4,"ECO_CORD":2},"minutes":20,"energy":5},
	"build_display_stand":{"out":"ECO_BUILD_DISPLAY_STAND","quantity":1,"in":{"ECO_PLANK":4,"ECO_CLOTH":1},"minutes":20,"energy":5},
	"build_hook":{"out":"ECO_BUILD_HOOK","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_medical_table":{"out":"ECO_BUILD_MEDICAL_TABLE","quantity":1,"in":{"ECO_PLANK":5,"ECO_CLOTH":3},"minutes":20,"energy":5},
	"build_training_target":{"out":"ECO_BUILD_TRAINING_TARGET","quantity":1,"in":{"ECO_PLANK":5,"ECO_CLOTH":2},"minutes":20,"energy":5},
	"build_hopper":{"out":"ECO_BUILD_HOPPER","quantity":1,"in":{"ECO_RAW_METAL":3,"ECO_PLANK":1},"minutes":20,"energy":5},
	"build_chute":{"out":"ECO_BUILD_CHUTE","quantity":1,"in":{"ECO_PLANK":4},"minutes":20,"energy":5},
	"build_splitter":{"out":"ECO_BUILD_SPLITTER","quantity":1,"in":{"ECO_RAW_METAL":4,"ECO_PLANK":2},"minutes":20,"energy":5},
	"build_valve":{"out":"ECO_BUILD_VALVE","quantity":1,"in":{"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_piston":{"out":"ECO_BUILD_PISTON","quantity":1,"in":{"ECO_REFINED_METAL":3,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_spring":{"out":"ECO_BUILD_SPRING","quantity":1,"in":{"ECO_REFINED_METAL":2},"minutes":20,"energy":5},
	"build_turntable":{"out":"ECO_BUILD_TURNTABLE","quantity":1,"in":{"ECO_PLANK":3,"ECO_RAW_METAL":3},"minutes":20,"energy":5},
	"build_timer":{"out":"ECO_BUILD_TIMER","quantity":1,"in":{"ECO_RAW_METAL":2,"ECO_QUARTZ":1},"minutes":20,"energy":5},
	"build_railing":{"out":"ECO_BUILD_RAILING","quantity":1,"in":{"ECO_RAW_METAL":2,"ECO_PLANK":1},"minutes":25,"energy":6},
	"build_hatch":{"out":"ECO_BUILD_HATCH","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":2},"minutes":25,"energy":6},
	"build_cellar":{"out":"ECO_BUILD_CELLAR","quantity":1,"in":{"ECO_STONE":30,"ECO_PLANK":10,"ECO_CORD":4},"minutes":240,"energy":25},
	"build_drawbridge":{"out":"ECO_BUILD_DRAWBRIDGE","quantity":1,"in":{"ECO_PLANK":8,"ECO_CORD":4,"ECO_RAW_METAL":2},"minutes":25,"energy":6},
	"build_retaining_wall":{"out":"ECO_BUILD_RETAINING_WALL","quantity":1,"in":{"ECO_STONE":8},"minutes":25,"energy":6},
	"build_sluice":{"out":"ECO_BUILD_SLUICE","quantity":1,"in":{"ECO_RAW_METAL":5,"ECO_STONE":4},"minutes":25,"energy":6},
	"build_awning":{"out":"ECO_BUILD_AWNING","quantity":1,"in":{"ECO_CLOTH":4,"ECO_PLANK":2},"minutes":25,"energy":6},
	"build_vent":{"out":"ECO_BUILD_VENT","quantity":1,"in":{"ECO_RAW_METAL":3,"ECO_STONE":2},"minutes":25,"energy":6},
	"build_chimney":{"out":"ECO_BUILD_CHIMNEY","quantity":1,"in":{"ECO_STONE":6},"minutes":25,"energy":6},
	"build_bath":{"out":"ECO_BUILD_BATH","quantity":1,"in":{"ECO_RAW_METAL":6,"ECO_STONE":3},"minutes":25,"energy":6},
	"build_toilet":{"out":"ECO_BUILD_TOILET","quantity":1,"in":{"ECO_CLAY":6,"ECO_RAW_METAL":2},"minutes":25,"energy":6},
	"build_cloth_rack":{"out":"ECO_BUILD_CLOTH_RACK","quantity":1,"in":{"ECO_PLANK":3,"ECO_CORD":1},"minutes":25,"energy":6},
	"build_trash_bin":{"out":"ECO_BUILD_TRASH_BIN","quantity":1,"in":{"ECO_PLANK":3,"ECO_CORD":1},"minutes":25,"energy":6},
	"build_fridge":{"out":"ECO_BUILD_FRIDGE","quantity":1,"in":{"ECO_REFINED_METAL":6,"ECO_QUARTZ":2,"ECO_RAW_METAL":5},"minutes":25,"energy":6},
	"build_planter":{"out":"ECO_BUILD_PLANTER","quantity":1,"in":{"ECO_PLANK":4,"ECO_SOIL":3},"minutes":25,"energy":6},
	"build_animal_shed":{"out":"ECO_BUILD_ANIMAL_SHED","quantity":1,"in":{"ECO_PLANK":6,"ECO_CLOTH":3,"ECO_CORD":2},"minutes":25,"energy":6},
	"build_nest_box":{"out":"ECO_BUILD_NEST_BOX","quantity":1,"in":{"ECO_PLANK":4,"ECO_FIBER":6},"minutes":25,"energy":6},
	"build_perch":{"out":"ECO_BUILD_PERCH","quantity":1,"in":{"ECO_PLANK":3,"ECO_CORD":1},"minutes":25,"energy":6},
	"build_climb_frame":{"out":"ECO_BUILD_CLIMB_FRAME","quantity":1,"in":{"ECO_PLANK":6,"ECO_CORD":4},"minutes":25,"energy":6},
	"build_hive_box":{"out":"ECO_BUILD_HIVE_BOX","quantity":1,"in":{"ECO_PLANK":5,"ECO_CORD":2},"minutes":25,"energy":6},
	"build_fermenter":{"out":"ECO_BUILD_FERMENTER","quantity":1,"in":{"ECO_PLANK":5,"ECO_CORD":2,"ECO_RAW_METAL":1},"minutes":25,"energy":6},
	"build_filter":{"out":"ECO_BUILD_FILTER","quantity":1,"in":{"ECO_RAW_METAL":3,"ECO_CLOTH":2,"ECO_STONE":2},"minutes":25,"energy":6},
	"ferment_fruit":{"out":"ECO_FERMENTED_FRUIT","quantity":2,"in":{"ORANBERRY":2,"PECHABERRY":2},"minutes":240,"energy":4,"station":"ECO_BUILD_FERMENTER","name":"发酵树果"},
	"build_cutting_table":{"out":"ECO_BUILD_CUTTING_TABLE","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_loom":{"out":"ECO_BUILD_LOOM","quantity":1,"in":{"ECO_PLANK":4,"ECO_CORD":3},"minutes":25,"energy":6},
	"build_pump":{"out":"ECO_BUILD_PUMP","quantity":1,"in":{"ECO_REFINED_METAL":3,"ECO_RAW_METAL":6,"ECO_CORD":2},"minutes":30,"energy":7},
	"cut_plank":{"out":"ECO_PLANK","quantity":1,"in":{"ECO_WOOD":1},"minutes":5,"energy":1,"station":"ECO_BUILD_CUTTING_TABLE","name":"切割木板"},
	"loom_cloth":{"out":"ECO_CLOTH","quantity":1,"in":{"ECO_FIBER":6},"minutes":8,"energy":2,"station":"ECO_BUILD_LOOM","name":"织布"},
	"build_generator":{"out":"ECO_BUILD_GENERATOR","quantity":1,"in":{"ECO_REFINED_METAL":6,"ECO_RAW_METAL":8,"ECO_PLANK":2},"minutes":30,"energy":7},
	"build_battery_components":{"name":"蓄电池（电池单元组装）","out":"ECO_BUILD_BATTERY","quantity":1,"in":{"ECO_BATTERY_CELL":4,"ECO_METAL_PLATE":2,"ECO_WIRE":2},"minutes":25,"energy":6,"station":"ECO_BUILD_BENCH"},
	"build_motor_components":{"name":"驱动电机（零件组装）","out":"ECO_BUILD_MOTOR","quantity":1,"in":{"ECO_MOTOR":1,"ECO_METAL_PLATE":2,"ECO_WIRE":2},"minutes":20,"energy":5,"station":"ECO_BUILD_BENCH"},
	"build_wire_components":{"name":"绝缘电缆（零件组装）","out":"ECO_BUILD_WIRE","quantity":2,"in":{"ECO_WIRE":2,"ECO_INSULATOR":1},"minutes":10,"energy":3,"station":"ECO_BUILD_BENCH"},
	"build_battery":{"out":"ECO_BUILD_BATTERY","quantity":1,"in":{"ECO_REFINED_METAL":5,"ECO_RAW_METAL":6,"ECO_QUARTZ":2},"minutes":30,"energy":7},
	"build_wire":{"out":"ECO_BUILD_WIRE","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":10,"energy":3},
	"build_switch":{"out":"ECO_BUILD_SWITCH","quantity":1,"in":{"ECO_RAW_METAL":3,"ECO_QUARTZ":1},"minutes":30,"energy":7},
	"build_sensor":{"out":"ECO_BUILD_SENSOR","quantity":1,"in":{"ECO_REFINED_METAL":2,"ECO_QUARTZ":2},"minutes":30,"energy":7},
	"build_actuator":{"out":"ECO_BUILD_ACTUATOR","quantity":1,"in":{"ECO_REFINED_METAL":3,"ECO_CORD":1},"minutes":30,"energy":7},
	"build_motor":{"out":"ECO_BUILD_MOTOR","quantity":1,"in":{"ECO_REFINED_METAL":4,"ECO_RAW_METAL":4},"minutes":30,"energy":7},
	"build_shaft":{"out":"ECO_BUILD_SHAFT","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":10,"energy":3},
	"build_gear":{"out":"ECO_BUILD_GEAR","quantity":1,"in":{"ECO_REFINED_METAL":2},"minutes":15,"energy":4},
	"build_pulley":{"out":"ECO_BUILD_PULLEY","quantity":1,"in":{"ECO_RAW_METAL":1,"ECO_CORD":2},"minutes":15,"energy":4},
	"build_heater":{"out":"ECO_BUILD_HEATER","quantity":1,"in":{"ECO_REFINED_METAL":3,"ECO_STONE":4},"minutes":30,"energy":7},
	"build_cooler":{"out":"ECO_BUILD_COOLER","quantity":1,"in":{"ECO_REFINED_METAL":4,"ECO_QUARTZ":2},"minutes":30,"energy":7},
	"build_fan":{"out":"ECO_BUILD_FAN","quantity":1,"in":{"ECO_REFINED_METAL":2,"ECO_RAW_METAL":3},"minutes":30,"energy":7},
	"build_mill":{"out":"ECO_BUILD_MILL","quantity":1,"in":{"ECO_STONE":8,"ECO_PLANK":4,"ECO_RAW_METAL":3},"minutes":35,"energy":9},
	"build_press":{"out":"ECO_BUILD_PRESS","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":8},"minutes":40,"energy":10},
	"build_mixer":{"out":"ECO_BUILD_MIXER","quantity":1,"in":{"ECO_RAW_METAL":6,"ECO_PLANK":3},"minutes":35,"energy":9},
	"build_kiln":{"out":"ECO_BUILD_KILN","quantity":1,"in":{"ECO_STONE":12,"ECO_CLAY":6,"ECO_PLANK":2},"minutes":45,"energy":12},
	"build_dry_rack":{"out":"ECO_BUILD_DRY_RACK","quantity":1,"in":{"ECO_PLANK":4,"ECO_CORD":3},"minutes":25,"energy":5},
	"build_conveyor":{"out":"ECO_BUILD_CONVEYOR","quantity":1,"in":{"ECO_RAW_METAL":4,"ECO_PLANK":2},"minutes":25,"energy":6},
	"build_mirror":{"out":"ECO_BUILD_MIRROR","quantity":1,"in":{"ECO_QUARTZ":3,"ECO_PLANK":2},"minutes":20,"energy":4},
	"build_notice_board":{"out":"ECO_BUILD_NOTICE_BOARD","quantity":1,"in":{"ECO_PLANK":4,"ECO_CORD":1},"minutes":20,"energy":4},
	"build_drink_trough":{"out":"ECO_BUILD_DRINK_TROUGH","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":2},"minutes":20,"energy":5},
	"build_irrigation":{"out":"ECO_BUILD_IRRIGATION","quantity":1,"in":{"ECO_STONE":4},"minutes":15,"energy":4},
	"build_sprinkler":{"out":"ECO_BUILD_SPRINKLER","quantity":1,"in":{"ECO_RAW_METAL":4,"ECO_CORD":1},"minutes":20,"energy":5},
	"build_feed_trough":{"out":"ECO_BUILD_FEED_TROUGH","quantity":1,"in":{"ECO_PLANK":5,"ECO_CORD":2},"minutes":20,"energy":5},
	"mill_stone":{"out":"ECO_STONE","quantity":2,"in":{"ECO_RAW_STONE":3},"minutes":10,"energy":1,"station":"ECO_BUILD_MILL","name":"研磨原石"},
	"press_juice":{"out":"ECO_FRUIT_DRINK","quantity":1,"in":{"ECO_CANTEEN_FULL":1,"SITRUSBERRY":1},"minutes":5,"energy":1,"station":"ECO_BUILD_PRESS","name":"压榨树果"},
	"mix_salad":{"out":"ECO_FRUIT_SALAD","quantity":1,"in":{"ORANBERRY":1,"PECHABERRY":1,"SITRUSBERRY":1},"minutes":5,"energy":1,"station":"ECO_BUILD_MIXER","name":"混合树果"},
	"kiln_charcoal":{"out":"ECO_CHARCOAL","quantity":2,"in":{"ECO_WOOD":4},"minutes":20,"energy":3,"station":"ECO_BUILD_KILN","name":"窑炉炭化","hot":true},
	"rack_dry":{"out":"ECO_DRIED_FRUIT","quantity":2,"in":{"ORANBERRY":2,"PECHABERRY":1},"minutes":120,"energy":2,"station":"ECO_BUILD_DRY_RACK","name":"自然晾晒树果","dry_weather":true},
	"plank":{"out":"ECO_PLANK","quantity":1,"in":{"ECO_WOOD":1},"minutes":10,"energy":3.0},
	"build_window":{"out":"ECO_BUILD_WINDOW","quantity":1,"in":{"ECO_PLANK":2,"ECO_QUARTZ":1},"minutes":20,"energy":6.0},
	"build_column":{"out":"ECO_BUILD_COLUMN","quantity":1,"in":{"ECO_STONE":5,"ECO_PLANK":1},"minutes":20,"energy":6.0},
	"build_fence_gate":{"out":"ECO_BUILD_FENCE_GATE","quantity":1,"in":{"ECO_PLANK":2,"ECO_RAW_METAL":2},"minutes":15,"energy":5.0},
	"build_foundation":{"out":"ECO_BUILD_FOUNDATION","quantity":1,"in":{"ECO_STONE":4},"minutes":15,"energy":5.0},
	"build_road":{"out":"ECO_BUILD_ROAD","quantity":1,"in":{"ECO_STONE":2},"minutes":10,"energy":3.0},
	"build_shelf":{"out":"ECO_BUILD_SHELF","quantity":1,"in":{"ECO_PLANK":5,"ECO_CORD":1},"minutes":20,"energy":6.0},
	"build_stove":{"out":"ECO_BUILD_STOVE","quantity":1,"in":{"ECO_STONE":8,"ECO_RAW_METAL":4},"minutes":30,"energy":9.0},
	"build_sink":{"out":"ECO_BUILD_SINK","quantity":1,"in":{"ECO_PLANK":3,"ECO_RAW_METAL":4},"minutes":25,"energy":7.0},
	"build_tank":{"out":"ECO_BUILD_TANK","quantity":1,"in":{"ECO_RAW_METAL":10,"ECO_STONE":3},"minutes":35,"energy":10.0},
	"build_pipe":{"out":"ECO_BUILD_PIPE","quantity":1,"in":{"ECO_RAW_METAL":2},"minutes":10,"energy":3.0},
	"build_drain":{"out":"ECO_BUILD_DRAIN","quantity":1,"in":{"ECO_RAW_METAL":2,"ECO_STONE":2},"minutes":15,"energy":4.0},
	"build_well":{"out":"ECO_BUILD_WELL","quantity":1,"in":{"ECO_STONE":10,"ECO_PLANK":2,"ECO_CORD":2},"minutes":40,"energy":10.0},
	"build_sign":{"out":"ECO_BUILD_SIGN","quantity":1,"in":{"ECO_PLANK":2},"minutes":10,"energy":3.0},
	"build_stairs":{"out":"ECO_BUILD_STAIRS","quantity":1,"in":{"ECO_PLANK":5,"ECO_CORD":1},"minutes":25,"energy":7.0},
	"build_ladder":{"out":"ECO_BUILD_LADDER","quantity":1,"in":{"ECO_PLANK":3,"ECO_CORD":2},"minutes":20,"energy":5.0},
	"build_ramp":{"out":"ECO_BUILD_RAMP","quantity":1,"in":{"ECO_STONE":5,"ECO_PLANK":2},"minutes":25,"energy":7.0},
	"build_platform":{"out":"ECO_BUILD_PLATFORM","quantity":1,"in":{"ECO_PLANK":6,"ECO_STONE":2},"minutes":30,"energy":8.0},
	"stone":{"out":"ECO_STONE","quantity":2,"in":{"ECO_RAW_STONE":3},"minutes":10,"energy":3.0},
	"limestone_stone":{"out":"ECO_STONE","quantity":2,"in":{"ECO_LIMESTONE":3},"minutes":10,"energy":3.0,"name":"加工石灰岩"},
	"basalt_stone":{"out":"ECO_STONE","quantity":2,"in":{"ECO_BASALT":3},"minutes":10,"energy":3.0,"name":"加工玄武岩"},
	"blade":{"out":"ECO_STONE_BLADE","quantity":1,"in":{"ECO_WOOD":2,"ECO_STONE":4},"minutes":20,"energy":9.0},
	"hammer":{"out":"ECO_STONE_HAMMER","quantity":1,"in":{"ECO_WOOD":3,"ECO_STONE":5},"minutes":20,"energy":10.0},
	"metal_blade":{"out":"ECO_METAL_BLADE","quantity":1,"in":{"ECO_PLANK":2,"ECO_RAW_METAL":12,"ECO_STONE":2},"minutes":40,"energy":16.0},
	"shield":{"out":"ECO_STONE_SHIELD","quantity":1,"in":{"ECO_PLANK":4,"ECO_STONE":4},"minutes":30,"energy":12.0},
	"armor":{"out":"ECO_FIELD_ARMOR","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":8},"minutes":40,"energy":14.0},
	"sleeping_bag":{"out":"ECO_SLEEPING_BAG","quantity":1,"in":{"ECO_FIBER":12,"ECO_WOOD":1},"minutes":30,"energy":10.0},
	"torch":{"out":"ECO_TORCH","quantity":1,"in":{"ECO_WOOD":2,"ECO_FIBER":2,"ECO_STONE":1},"minutes":10,"energy":4.0},
	"cord":{"out":"ECO_CORD","quantity":1,"in":{"ECO_FIBER":4},"minutes":5,"energy":2.0},
	"cloth":{"out":"ECO_CLOTH","quantity":1,"in":{"ECO_FIBER":6},"minutes":15,"energy":4.0},
	"dressing":{"out":"ECO_DRESSING","quantity":2,"in":{"ECO_CLOTH":1,"ECO_FIBER":2},"minutes":10,"energy":3.0},
	"ration":{"out":"ECO_RATION","quantity":1,"in":{"PECHABERRY":2,"ORANBERRY":1},"minutes":10,"energy":3.0},
	"canteen":{"out":"ECO_CANTEEN","quantity":1,"in":{"ECO_RAW_METAL":3,"ECO_CORD":1},"minutes":20,"energy":6.0},
	"fruit_drink":{"out":"ECO_FRUIT_DRINK","quantity":1,"in":{"ECO_CANTEEN_FULL":1,"SITRUSBERRY":1},"minutes":5,"energy":2.0},
	"metal_hammer":{"out":"ECO_METAL_HAMMER","quantity":1,"in":{"ECO_PLANK":2,"ECO_RAW_METAL":10,"ECO_STONE":2},"minutes":40,"energy":15.0},
	"woven_vest":{"out":"ECO_WOVEN_VEST","quantity":1,"in":{"ECO_CLOTH":3,"ECO_CORD":2},"minutes":25,"energy":8.0},
	"metal_shield":{"out":"ECO_METAL_SHIELD","quantity":1,"in":{"ECO_PLANK":4,"ECO_RAW_METAL":10,"ECO_CORD":1},"minutes":40,"energy":14.0},
	"hiking_boots":{"out":"ECO_HIKING_BOOTS","quantity":1,"in":{"ECO_CLOTH":2,"ECO_CORD":2,"ECO_FIBER":4},"minutes":30,"energy":10.0},
	"lantern":{"out":"ECO_LANTERN","quantity":1,"in":{"ECO_RAW_METAL":5,"ECO_WOOD":3,"ECO_CORD":1},"minutes":25,"energy":8.0},
	"build_floor":{"out":"ECO_BUILD_FLOOR","quantity":2,"in":{"ECO_PLANK":2},"minutes":10,"energy":3.0},
	"build_bridge":{"out":"ECO_BUILD_BRIDGE","quantity":1,"in":{"ECO_STONE":4,"ECO_PLANK":2},"minutes":25,"energy":6.0},
	"build_wall":{"out":"ECO_BUILD_WALL","quantity":1,"in":{"ECO_PLANK":3,"ECO_CORD":1},"minutes":15,"energy":5.0},
	"build_fence":{"out":"ECO_BUILD_FENCE","quantity":1,"in":{"ECO_RAW_METAL":3},"minutes":15,"energy":4.0},
	"build_rope":{"out":"ECO_BUILD_ROPE","quantity":1,"in":{"ECO_CORD":1,"ECO_WOOD":1},"minutes":5,"energy":2.0},
	"build_trap":{"out":"ECO_BUILD_TRAP","quantity":1,"in":{"ECO_CORD":2,"ECO_PLANK":2,"ECO_RAW_METAL":1},"minutes":20,"energy":5.0},
	"build_door":{"out":"ECO_BUILD_DOOR","quantity":1,"in":{"ECO_PLANK":3,"ECO_RAW_METAL":1},"minutes":20,"energy":6.0},
	"build_bench":{"out":"ECO_BUILD_BENCH","quantity":1,"in":{"ECO_PLANK":5,"ECO_STONE":2},"minutes":25,"energy":8.0},
	"build_fire":{"out":"ECO_BUILD_FIRE","quantity":1,"in":{"ECO_STONE":4,"ECO_WOOD":2},"minutes":15,"energy":5.0},
	"build_chest":{"out":"ECO_BUILD_CHEST","quantity":1,"in":{"ECO_PLANK":5,"ECO_CORD":2},"minutes":25,"energy":7.0},
	"build_tent":{"out":"ECO_BUILD_TENT","quantity":1,"in":{"ECO_CLOTH":4,"ECO_CORD":2,"ECO_WOOD":3},"minutes":35,"energy":10.0},
	"cooked_fruit":{"out":"ECO_COOKED_FRUIT","quantity":1,"in":{"ORANBERRY":2,"PECHABERRY":1},"minutes":10,"energy":3.0,"station":"ECO_BUILD_FIRE","hot":true},
	"build_roof":{"out":"ECO_BUILD_ROOF","quantity":1,"in":{"ECO_PLANK":2,"ECO_CORD":1},"minutes":15,"energy":5.0},
	"build_bed":{"out":"ECO_BUILD_BED","quantity":1,"in":{"ECO_PLANK":6,"ECO_CLOTH":4,"ECO_CORD":2},"minutes":35,"energy":10.0},
	"build_chair":{"out":"ECO_BUILD_CHAIR","quantity":1,"in":{"ECO_PLANK":3,"ECO_CORD":1},"minutes":15,"energy":4.0},
	"build_table":{"out":"ECO_BUILD_TABLE","quantity":1,"in":{"ECO_PLANK":5,"ECO_CORD":1},"minutes":25,"energy":7.0},
	"build_lamp":{"out":"ECO_BUILD_LAMP","quantity":1,"in":{"ECO_RAW_METAL":4,"ECO_WOOD":2,"ECO_CLOTH":1},"minutes":25,"energy":7.0},
	"build_barrel":{"out":"ECO_BUILD_BARREL","quantity":1,"in":{"ECO_PLANK":5,"ECO_RAW_METAL":2,"ECO_CORD":2},"minutes":25,"energy":7.0},
	"build_cabinet":{"out":"ECO_BUILD_CABINET","quantity":1,"in":{"ECO_PLANK":8,"ECO_RAW_METAL":2},"minutes":35,"energy":9.0},
	"fruit_salad":{"out":"ECO_FRUIT_SALAD","quantity":1,"in":{"ORANBERRY":1,"PECHABERRY":1,"SITRUSBERRY":1},"minutes":10,"energy":3.0,"station":"ECO_BUILD_TABLE"},
	"build_smelter":{"out":"ECO_BUILD_SMELTER","quantity":1,"in":{"ECO_STONE":16,"ECO_RAW_METAL":4,"ECO_RAW_STONE":3},"minutes":50,"energy":14.0},
	"build_smelter_masonry":{"out":"ECO_BUILD_SMELTER","quantity":1,"in":{"ECO_STONE":19,"ECO_RAW_METAL":4},"minutes":50,"energy":14.0,"name":"石砌熔炉"},
	"build_anvil":{"out":"ECO_BUILD_ANVIL","quantity":1,"in":{"ECO_REFINED_METAL":8,"ECO_PLANK":3},"minutes":40,"energy":12.0},
	"build_compost":{"out":"ECO_BUILD_COMPOST","quantity":1,"in":{"ECO_PLANK":4,"ECO_CORD":2},"minutes":20,"energy":6.0},
	"charcoal":{"out":"ECO_CHARCOAL","quantity":2,"in":{"ECO_WOOD":4},"minutes":30,"energy":5.0,"station":"ECO_BUILD_FIRE","hot":true},
	"smelt":{"out":"ECO_REFINED_METAL","quantity":2,"in":{"ECO_RAW_METAL":3},"minutes":25,"energy":6.0,"station":"ECO_BUILD_SMELTER","hot":true},
	"compost":{"out":"ECO_COMPOST","quantity":2,"in":{"ECO_FIBER":6,"PECHABERRY":2},"minutes":120,"energy":4.0,"station":"ECO_BUILD_COMPOST"},
	"soil_compost":{"out":"ECO_COMPOST","quantity":2,"in":{"ECO_SOIL":3,"ECO_FIBER":3,"PECHABERRY":2},"minutes":120,"energy":4.0,"station":"ECO_BUILD_COMPOST"},
	"dried_fruit":{"out":"ECO_DRIED_FRUIT","quantity":2,"in":{"ORANBERRY":2,"PECHABERRY":1},"minutes":25,"energy":4.0,"station":"ECO_BUILD_FIRE","hot":true},
	"forge_blade":{"out":"ECO_FORGED_BLADE","quantity":1,"in":{"ECO_REFINED_METAL":7,"ECO_PLANK":2},"minutes":45,"energy":14.0,"station":"ECO_BUILD_ANVIL"},
	"forge_hammer":{"out":"ECO_FORGED_HAMMER","quantity":1,"in":{"ECO_REFINED_METAL":8,"ECO_PLANK":2},"minutes":45,"energy":15.0,"station":"ECO_BUILD_ANVIL"},
	"apricorn_red":{"out":"LEVELBALL","quantity":1,"in":{"REDAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":20,"energy":5.0,"station":"ECO_BUILD_BENCH","name":"等级球"},
	"apricorn_blue":{"out":"LUREBALL","quantity":1,"in":{"BLUEAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":20,"energy":5.0,"station":"ECO_BUILD_BENCH","name":"诱饵球"},
	"apricorn_yellow":{"out":"MOONBALL","quantity":1,"in":{"YELLOWAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":20,"energy":5.0,"station":"ECO_BUILD_BENCH","name":"月亮球"},
	"apricorn_green":{"out":"FRIENDBALL","quantity":1,"in":{"GREENAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":20,"energy":5.0,"station":"ECO_BUILD_BENCH","name":"友友球"},
	"apricorn_pink":{"out":"LOVEBALL","quantity":1,"in":{"PINKAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":20,"energy":5.0,"station":"ECO_BUILD_BENCH","name":"甜蜜球"},
	"apricorn_white":{"out":"FASTBALL","quantity":1,"in":{"WHITEAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":20,"energy":5.0,"station":"ECO_BUILD_BENCH","name":"速度球"},
	"apricorn_black":{"out":"HEAVYBALL","quantity":1,"in":{"BLACKAPRICORN":1,"ECO_REFINED_METAL":1},"minutes":20,"energy":5.0,"station":"ECO_BUILD_BENCH","name":"沉重球"},
}
# Local ecology adaptation: assemble the reusable activators and recover
# resonance stones from mined quartz + finite cave samples. These are
# NextGen production recipes, not claims about the cartridge item sources.
const SpecialFormRows=preload("res://runtime/ecology/ecology_battle_form_data.gd")
const ZCrystalRows=preload("res://runtime/ecology/ecology_z_data.gd")
const SPECIAL_TYPE_NAMES={"NORMAL":"一般","FIRE":"火","WATER":"水","ELECTRIC":"电","GRASS":"草","ICE":"冰","FIGHTING":"格斗","POISON":"毒","GROUND":"地面","FLYING":"飞行","PSYCHIC":"超能力","BUG":"虫","ROCK":"岩石","GHOST":"幽灵","DRAGON":"龙","DARK":"恶","STEEL":"钢","FAIRY":"妖精"}
const SPECIAL_MEGA_NAMES={"MEWTWO_1":"??X","MEWTWO_2":"??Y","RAICHU_2":"雷丘X","RAICHU_3":"雷丘Y","STARMIE_1":"宝石海星","DRAGONITE_1":"快龙","AERODACTYL_1":"化石翼龙","ALAKAZAM_1":"胡地","BEEDRILL_1":"大针蜂","BLASTOISE_1":"水箭龟","CHARIZARD_1":"喷火龙X","CHARIZARD_2":"喷火龙Y","GENGAR_1":"耿鬼","GYARADOS_1":"暴鲤龙","PIDGEOT_1":"大比鸟","PINSIR_1":"凯罗斯","SLOWBRO_2":"呆壳兽","VENUSAUR_1":"妙蛙花"}
static func production_recipes()->Dictionary:
	var rows:=MaterialCatalog.recipes(BASE_RECIPES)
	rows["special_mega_ring"]={"name":"Mega手环（共鸣装配）","out":"MEGARINGS","unique_group":["MEGARINGS","MEGARING"],"quantity":1,"in":{"ECO_REFINED_METAL":2,"ECO_QUARTZ":3,"ROCKTERASHARD":2},"minutes":25,"energy":8}
	rows["special_z_ring"]={"name":"Z手环（共鸣装配）","out":"ZRING","unique_group":["ZRING","ZRINGS","ZPOWERRING"],"quantity":1,"in":{"ECO_REFINED_METAL":2,"ECO_QUARTZ":3,"ROCKTERASHARD":2},"minutes":25,"energy":8}
	for form in SPECIAL_MEGA_NAMES:
		var row:Dictionary=SpecialFormRows.ROWS.get(form,{})
		if row.get("stone","")=="":continue
		var stone:String=row.stone
		rows["special_stone_"+stone.to_lower()]={"name":SPECIAL_MEGA_NAMES[form]+"进化石（矿物共鸣）","out":stone,"quantity":1,"in":{"ECO_QUARTZ":4,"ROCKTERASHARD":3},"minutes":30,"energy":10}
	for crystal in ZCrystalRows.CRYSTALS:
		var row:Dictionary=ZCrystalRows.CRYSTALS[crystal]
		var dedicated:bool=row.has("users")
		# No recipe promises an unimplemented exclusive attack or a retired
		# species. Existing native Pikachu, Snorlax and Mew variants.
		if dedicated and crystal not in ["PIKANIUMZ","SNORLIUMZ","MEWNIUMZ"]:continue
		var label:String={"MEWNIUMZ":"????","PIKANIUMZ":"皮卡丘专属","SNORLIUMZ":"卡比兽专属"}.get(crystal,SPECIAL_TYPE_NAMES.get(row.type,row.type))
		rows["special_crystal_"+crystal.to_lower()]={"name":label+"Z纯晶（矿物共鸣）","out":crystal,"quantity":1,"in":{"ECO_QUARTZ":3 if not dedicated else 4,"ROCKTERASHARD":2 if not dedicated else 3},"minutes":25,"energy":8}
	return rows
static var RECIPES:Dictionary=production_recipes()
static func fresh()->Dictionary:return {"slots":{},"wear":{}}
static func gear(id:String)->bool:return GOODS.has(id) and GOODS[id].has("slot")
# New native consumables have no imported shop price. Set finite local
# exchange values; imported items keep their original catalog prices.
const FOOD_PRICE={"ECO_DRESSING":100,"ECO_CANTEEN":40,"ECO_CANTEEN_FULL":50,"ECO_FRUIT_DRINK":80,"ECO_COOKED_FRUIT":60,"ECO_FRUIT_SALAD":60,"ECO_DRIED_FRUIT":40,"ECO_BRICK":35,"ECO_GLASS":55,"ECO_STEEL":150,"ECO_METAL_PLATE":90,"ECO_WIRE":30,"ECO_GEAR":80,"ECO_BEARING":80,"ECO_MOTOR":240,"ECO_INSULATOR":45,"ECO_CIRCUIT":150,"ECO_CHIP":250,"ECO_DISPLAY":320,"ECO_BATTERY_CELL":140}
static func item_rows()->Dictionary:
	var out:Dictionary={}
	for id in GOODS:
		var row:Dictionary=GOODS[id]
		out[id]={"id":id,"real_name":row.name,"real_description":row.description,"pocket":6,"flags":[],"consumable":row.has("use"),"price":int(FOOD_PRICE.get(id,0)),"field_use":0,"battle_use":0}
		if gear(id):out[id].stack_limit=1
	return out
static func valid(state:Variant,counts:Variant)->bool:
	if not state is Dictionary or state.size()!=2 or not state.get("slots") is Dictionary or not state.get("wear") is Dictionary or not counts is Dictionary:return false
	for id in state.wear:
		var n:Variant=state.wear[id]
		if not id is String or not gear(id) or not (n is int or n is float) or not is_finite(float(n)) or n!=int(n) or n<1 or n>GOODS[id].durability or counts.get(id,0)!=1:return false
	for id in GOODS:
		if gear(id) and (counts.get(id,0)!=int(state.wear.has(id))):return false
	for slot in state.slots:
		var id:Variant=state.slots[slot]
		if slot not in SLOTS or not id is String or not gear(id) or GOODS[id].slot!=slot or not state.wear.has(id):return false
	return true
static func counts(w,owner:String="trainer:player")->Dictionary:
	return w.trainers.get(owner,{}).get("bag",{})
static func owns_state(w,state:Dictionary,owner:String)->bool:
	var body:Dictionary=w.Entities.Buildings.owner_body(w,owner)
	return body.is_empty() or is_same(body.get("human_equipment",{}),state)
static func equipped(w,state:Dictionary,slot:String,owner:String="trainer:player")->Dictionary:
	var id:String=state.slots.get(slot,"")
	if not gear(id) or not state.wear.has(id) or counts(w,owner).get(id,0)!=1 or int(state.wear[id])<=0:return {}
	return GOODS[id].merged({"id":id,"remaining":int(state.wear[id])})
static func equip(w,state:Dictionary,id:String,owner:String="trainer:player")->bool:
	if w.biology_pending() or not owns_state(w,state,owner) or not gear(id) or not valid(state,counts(w,owner)) or counts(w,owner).get(id,0)!=1:return false
	var slot:String=GOODS[id].slot
	if state.slots.get(slot)==id:state.slots.erase(slot)
	else:state.slots[slot]=id
	w.event("player_equipment_changed" if owner==w.Trainer.PLAYER else "human_equipment_changed","",{"owner":owner,"slot":slot,"item":state.slots.get(slot,"")})
	return true
static func unequip(w,state:Dictionary,slot:String,owner:String="trainer:player")->bool:
	if w.biology_pending() or not state.slots.has(slot):return false
	return equip(w,state,state.slots[slot],owner)
static func recipe(id:String,repair:bool=false)->Dictionary:
	if repair:
		if not gear(id):return {}
		return {"out":id,"quantity":0,"in":GOODS[id].repair,"minutes":15,"energy":5.0}
	return RECIPES.get(id,{})
static func can_work(w,state:Dictionary,needs:Dictionary,id:String,repair:bool=false,owner:String="trainer:player",at:Vector2i=Vector2i(-1,-1),station_uid:String="")->String:
	var r:=recipe(id,repair)
	if not Survival.needs_owner(w,needs,owner) or not owns_state(w,state,owner):return "角色与背包不匹配"
	if r.is_empty():return "未知配方"
	if r.has("station"):
		if at.x<0:
			if owner!=w.Trainer.PLAYER:return "缺少角色位置"
			at=w.player_obstacle
		var B=w.Entities.Buildings
		var station:Dictionary=B.nearby(w,at,str(r.station)) if station_uid=="" else w.resources.get(station_uid,{})
		if not B.station_matches(station,str(r.station)) or B.out_of_service(station) or not B.near(w,station,at) or not B.same_level(w,station,owner):return "需要靠近"+str(w.Entities.Buildings.TYPES[r.station].name)
		if r.get("powered",false) and not B.power_active(w,station):return "需要供电："+str(B.TYPES[r.station].name)
		if r.get("hot",false) and not w.Entities.Buildings.lit(w,station):return "需要点燃"+str(w.Entities.Buildings.TYPES[r.station].name)
		if r.get("dry_weather",false) and (not w.Climate.sunbathe(w) or not w.Entities.Buildings.layer_at(w,w.pos(station.cell),0).is_empty()):return "需要露天、干燥且有日光"
	if needs.hp<=0 or needs.energy<float(r.energy):return "体力或生命不足"
	var inventory:Dictionary=counts(w,owner)
	if not valid(state,inventory):return "装备记录与背包不一致"
	if not repair and r.get("unique_group",[]).any(func(item):return int(inventory.get(item,0))>0):return "已持有同类永久手环"
	if repair and (not state.wear.has(id) or state.wear[id]>=GOODS[id].durability):return "没有损坏的装备"
	var committed:bool=owner.begins_with("trainer:human:") and (needs.get("human_mind",{}).has("procurement") or needs.get("human_mind",{}).has("employment"))
	for item in r["in"]:
		var held:int=w.HumanNPC.Settlement.committed_stock(needs,item,w.minute,"",false) if committed else 0
		if int(inventory.get(item,0))-held<int(r["in"][item]):return "材料不足"
	if not repair:
		var b=w.Trainer.bag(w,owner)
		if b==null or not b.can_add(r.out,r.quantity):return "背包已满或已拥有同类装备"
	return ""
static func complete(w,state:Dictionary,needs:Dictionary,id:String,repair:bool=false,owner:String="trainer:player",at:Vector2i=Vector2i(-1,-1),station_uid:String="")->Dictionary:
	if w.biology_pending():return {"ok":false,"reason":"正在结算"}
	var why:=can_work(w,state,needs,id,repair,owner,at,station_uid)
	if why!="":return {"ok":false,"reason":why}
	var r:=recipe(id,repair);var b=w.Trainer.bag(w,owner)
	if b==null:return {"ok":false,"reason":"没有有效背包"}
	# All mutations below commit only after a complete temporary-bag transaction.
	var outputs:Dictionary={} if repair else {r.out:r.quantity}
	if not b.exchange(r["in"],outputs):return {"ok":false,"reason":"材料不足或背包已满"}
	if not Survival.spend(needs,r.energy):return {"ok":false,"reason":"体力不足"}
	w.trainers[owner].bag=b.snapshot()
	if gear(r.out):state.wear[r.out]=GOODS[r.out].durability
	w.event(("player_repaired" if repair else "player_crafted") if owner==w.Trainer.PLAYER else ("human_repaired" if repair else "human_crafted"),"",{"owner":owner,"item":r.out,"amount":r.quantity,"materials":r["in"].duplicate(),"energy":r.energy,"minutes":r.minutes})
	return {"ok":true,"item":r.out,"amount":r.quantity}
static func station_duration(w,at:Vector2i,r:Dictionary,owner:String="trainer:player")->int:
	var duration:int=r.minutes
	var factor:float=w.Entities.Buildings.craft_factor(w,at,owner)
	if factor<1.0:duration=maxi(5,ceili(float(duration)*factor))
	return duration
static func heat_remaining(w,at:Vector2i,r:Dictionary,owner:String="trainer:player")->bool:
	if not r.has("station") or not r.get("hot",false):return true
	var station:Dictionary=w.Entities.Buildings.nearby(w,at,str(r.station))
	return not station.is_empty() and int(station.building.fuel_until)>w.minute+station_duration(w,at,r,owner)
static func damage(w,state:Dictionary,id:String,amount:int,owner:String="trainer:player")->bool:
	if amount<=0 or not owns_state(w,state,owner) or not gear(id) or not state.wear.has(id) or counts(w,owner).get(id,0)!=1:return false
	var before:int=state.wear[id];var left:=maxi(0,before-amount)
	if left==0:
		var b=w.Trainer.bag(w,owner)
		if b==null or not b.remove(id):return false
		w.trainers[owner].bag=b.snapshot()
		state.wear.erase(id)
		if state.slots.get(GOODS[id].slot)==id:state.slots.erase(GOODS[id].slot)
	else:state.wear[id]=left
	w.event("player_equipment_wear" if owner==w.Trainer.PLAYER else "human_equipment_wear","",{"owner":owner,"item":id,"before":before,"after":left,"broken":left==0})
	return left==0
static func work(w,state:Dictionary,material:String,owner:String="trainer:player")->Dictionary:
	var tool:=equipped(w,state,"hand",owner)
	return tool if tool.get("work","")==material else {}
static func weapon(w,state:Dictionary,owner:String="trainer:player")->Dictionary:
	var row:=equipped(w,state,"hand",owner)
	return row if row.has("attack") else {}
static func usable(id:String)->bool:return GOODS.get(id,{}).has("use")
static func use_item(w,needs:Dictionary,id:String,owner:String="trainer:player")->bool:
	if w.biology_pending() or not Survival.needs_owner(w,needs,owner) or needs.hp<=0 or not usable(id):return false
	var row:Dictionary=GOODS[id];var effects:Dictionary=row.use
	var native:bool=needs.has("species_id") and needs.has("hp_residual")
	var hp_percent:float=w.Vitals.percent(needs) if native else float(needs.hp)
	var useful:=false
	for k in effects:
		if float(effects[k])>0.0 and ((k in ["hunger","thirst"] and needs[k]>0) or (k=="hp" and hp_percent<100)):useful=true
	if not useful:return false
	var b=w.Trainer.bag(w,owner)
	if b==null or not b.remove(id):return false
	if row.has("returns") and not b.add(row.returns,1):return false
	w.trainers[owner].bag=b.snapshot()
	var actual:Dictionary={}
	for k in effects:
		if k=="hp" and native:
			actual[k]=maxf(0.0,w.Vitals.change(needs,float(effects[k])))
			continue
		var before:float=needs[k]
		needs[k]=clampf(before+float(effects[k])*(1.0 if k=="hp" else -1.0),0.0,100.0)
		actual[k]=absf(needs[k]-before)
	w.event("player_used_item" if owner==w.Trainer.PLAYER else "human_used_item","",{"owner":owner,"item":id,"effects":actual,"returned":row.get("returns","")})
	return true
static func fill_canteen(w,at:Vector2i,source:Vector2i,owner:String="trainer:player")->bool:
	if w.biology_pending() or not Survival.surface_owner_at(w,{},owner,at) or not w.inside(at) or not w.inside(source) or w.distance(at,source)>1:return false
	var r:Dictionary=w.resources.get(w.resource_at(source),{})
	if r.get("kind")!="spring":
		if not w.Entities.potable_at(w,source):return false
		r=w.Entities.Basins.at(w,source)
	if r.get("stock",0)<5:return false
	var b=w.Trainer.bag(w,owner)
	if b==null or not b.remove("ECO_CANTEEN") or not b.add("ECO_CANTEEN_FULL"):return false
	r.stock-=5
	# The existing water sink counts water removed from the ecological pool,
	# including carried human water. Drinking the bottle never debits it twice.
	if r.kind=="spring":w.Entities.More.log_flow(w,"spring","used",5)
	else:w.totals.water_drunk=int(w.totals.get("water_drunk",0))+5
	w.totals.player_water_bottled=int(w.totals.get("player_water_bottled",0))+5
	w.trainers[owner].bag=b.snapshot()
	w.event("player_filled_canteen" if owner==w.Trainer.PLAYER else "human_filled_canteen","",{"owner":owner,"resource":r.id,"amount":5,"cell":w.xy(source)})
	return true
static func move_player(w,state:Dictionary,needs:Dictionary,owner:String="trainer:player")->void:
	var boots:=equipped(w,state,"feet",owner)
	Survival.move(needs,float(boots.get("move_cost",1.0))*w.Entities.Buildings.surface_cost(w,w.player_obstacle))
	if not boots.is_empty():damage(w,state,boots.id,1,owner)
static func defend(w,state:Dictionary,incoming:float,owner:String="trainer:player")->float:
	var n:=incoming
	for slot in ["offhand","body"]:
		var row:=equipped(w,state,slot,owner)
		if not row.has("protection") or n<=0:continue
		n*=1.0-float(row.protection)
		damage(w,state,row.id,maxi(1,ceili(incoming/12.0)),owner)
	return clampf(n,minf(1.0,incoming),incoming) if incoming>0 else 0.0
static func dark(w,underground:bool,at:int=-1,cell:Vector2i=Vector2i(-1,-1))->bool:
	if underground:return true
	return w.Entities.Buildings.local_light(w,cell,at)<0.20 if w.inside(cell) else not w.Climate.daylight(w,at)
static func torch_lit(w,state:Dictionary,needs:Dictionary,underground:bool,at:int=-1,owner:String="trainer:player")->bool:
	var body:Dictionary=w.Entities.Buildings.owner_body(w,owner)
	var cell:Vector2i=w.pos(body.cell) if not body.is_empty() else w.player_obstacle
	return needs.hp>0 and needs.activity!="sleep" and dark(w,underground,at,cell) and equipped(w,state,"offhand",owner).get("light",false)
static func tick_camp(w,state:Dictionary,needs:Dictionary,minutes:int,underground:bool,owner:String="trainer:player",at:Vector2i=Vector2i(-1,-1))->void:
	if minutes<=0:return
	# Native biological clock advances five minutes per completed step. Split
	# only at durability exhaustion; no additional player health ledger.
	if at.x<0 and owner==w.Trainer.PLAYER:at=w.player_obstacle
	var bed:=equipped(w,state,"camp",owner)
	var shelter:float=1.0
	var rest_bonus:=1.0
	if not underground and w.inside(at):
		var site:Dictionary=w.resources.get(w.resource_at(at),{})
		shelter=w.Entities.Buildings.sleep_bonus(site)
		rest_bonus=w.Entities.Buildings.rest_bonus(site)
	if not underground and w.inside(at) and w.Entities.Buildings.indoor(w,at):shelter=maxf(shelter,1.15)
	var effective:=0
	if not bed.is_empty() and needs.activity=="sleep" and needs.hp>0 and shelter<float(bed.sleep_bonus):
		effective=mini(minutes,int(bed.remaining)*5)
		Survival.tick(needs,effective,maxf(shelter,float(bed.sleep_bonus)))
		damage(w,state,bed.id,ceili(effective/5.0),owner)
		Survival.tick(needs,minutes-effective,shelter)
	else:Survival.tick(needs,minutes,shelter,rest_bonus)
	if not underground and w.inside(at):
		var temperature:float=w.Entities.Buildings.local_temperature(w,at,w.Climate.air_temperature(w))
		# Existing needs bear the exposure cost; no separate invented vitals.
		var cold:=maxf(0.0,5.0-temperature);var hot:=maxf(0.0,temperature-30.0)
		needs.energy=maxf(0.0,float(needs.energy)-cold*float(minutes)/600.0)
		needs.thirst=minf(100.0,float(needs.thirst)+hot*float(minutes)/300.0)
	var torch:=equipped(w,state,"offhand",owner)
	if not torch.get("light",false) or needs.activity=="sleep" or needs.hp<=0:return
	var burning:=0
	# Count time actually spent in darkness, including dawn/dusk crossings.
	for t in range(w.minute-minutes,w.minute,5):
		if dark(w,underground,t,at):burning+=1
		if burning>=int(torch.remaining):break
	if burning>0:damage(w,state,torch.id,burning,owner)
