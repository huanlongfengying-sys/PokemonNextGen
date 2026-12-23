# 关都世界地理规划 v1

规划层与生态存档分离；原 Atlas WIDTH=8、HEIGHT=6、ANCHOR=3,3 的 UID 命名空间保持冻结。现有世界仍可无限扩展。24×20 是首期规划窗口（x=-10..13，y=-4..15），关都占 x=0..8、y=0..9，共90格。规划不强制人口上限，不生成或迁移现有建筑、人口、资源、地形。

## 城市与地标占地

| 规划点 | 类型 | 坐标 | 功能片区 |
|---|---|---|---|
| 石英高原 | facility | 0,0 / 0,1 | 联盟、补给、训练 |
| 西北高地 | wilderness | 1,0 / 1,1 | 自然地理 |
| 尼比市 | settlement | 2,0 / 3,0 / 2,1 / 3,1 | 住宅、商业、医疗、道馆、矿业、郊区 |
| 月见山 | cave | 4,0 / 5,0 / 4,1 / 5,1 | 洞穴、矿脉 |
| 华蓝市 | settlement | 6,0 / 7,0 / 6,1 / 7,1 | 住宅、商业、医疗、道馆、河港、郊区 |
| 华蓝角 | facility | 8,0 | 研究所、北桥、海角 |
| 9号路 | route | 8,1 | 自然地理 |
| 冠军之路 | dungeon | 0,2 / 1,2 / 0,3 / 1,3 | 洞穴、高地 |
| 2号路 | route | 2,2 / 3,2 | 自然地理 |
| 4号路 | route | 4,2 / 5,2 | 自然地理 |
| 5号路 | route | 6,2 | 自然地理 |
| 发电厂 | facility | 7,2 | 发电、河道 |
| 岩山隧道 | cave | 8,2 | 自然地理 |
| 常磐森林 | wilderness | 2,3 / 3,3 / 2,4 / 3,4 | 自然地理 |
| 7号路 | route | 4,3 / 4,4 | 自然地理 |
| 金黄市 | settlement | 5,3 / 6,3 / 7,3 / 5,4 / 6,4 / 7,4 / 5,5 / 6,5 / 7,5 | 住宅、商业、医疗、道馆、西尔佛、交通、工业、郊区、扩张 |
| 紫苑镇 | settlement | 8,3 / 8,4 | 住宅、医疗、纪念塔、郊区 |
| 22号路 | route | 0,4 / 1,4 | 自然地理 |
| 常磐市 | settlement | 0,5 / 1,5 / 0,6 / 1,6 | 住宅、商业、医疗、道馆、郊区 |
| 玉虹市 | settlement | 2,5 / 3,5 / 4,5 / 2,6 / 3,6 / 4,6 | 住宅、商业、医疗、道馆、商场、娱乐、郊区 |
| 12号路 | route | 8,5 | 自然地理 |
| 枯叶市 | settlement | 5,6 / 6,6 / 5,7 / 6,7 | 住宅、商业、医疗、道馆、港口、工业、郊区 |
| 11号路 | route | 7,6 / 8,6 | 自然地理 |
| 1号路 | route | 0,7 / 1,7 | 自然地理 |
| 自行车道 | route | 2,7 / 2,8 | 自然地理 |
| 狩猎地带 | wilderness | 3,7 / 4,7 / 3,8 / 4,8 | 草原、湿地 |
| 东南湿地 | wilderness | 7,7 | 自然地理 |
| 13号路 | route | 8,7 | 自然地理 |
| 真新镇 | settlement | 0,8 | 住宅、研究所、农田、扩张 |
| 21号水路 | water | 1,8 | 自然地理 |
| 浅红市 | settlement | 5,8 / 6,8 / 5,9 / 6,9 | 住宅、商业、医疗、道馆、郊区 |
| 15号路 | route | 7,8 | 自然地理 |
| 14号路 | route | 8,8 | 自然地理 |
| 红莲镇 | settlement | 0,9 / 1,9 | 研究所、港口、住宅、道馆、医疗 |
| 双子岛 | cave | 2,9 / 3,9 | 冰洞、海岸 |
| 南部海域 | water | 4,9 / 7,9 / 8,9 | 自然地理 |

## 1-25号路线预留（相邻格序列）

- 1号路：0,6 → 0,7 → 0,8
- 2号路：1,5 → 1,4 → 2,4 → 2,3 → 2,2 → 2,1
- 3号路：3,1 → 4,1
- 4号路：5,1 → 6,1
- 5号路：6,1 → 6,2 → 6,3
- 6号路：6,5 → 6,6
- 7号路：4,5 → 5,5
- 8号路：7,4 → 8,4
- 9号路：7,1 → 8,1 → 8,2
- 10号路：8,2 → 8,3
- 11号路：6,6 → 7,6 → 8,6
- 12号路：8,4 → 8,5 → 8,6
- 13号路：8,6 → 8,7
- 14号路：8,7 → 8,8
- 15号路：8,8 → 7,8 → 6,8
- 16号路：2,6 → 2,7
- 17号路：2,7 → 2,8
- 18号路：2,8 → 3,8 → 4,8 → 5,8
- 19号路：5,9 → 4,9
- 20号路：4,9 → 3,9 → 2,9 → 1,9
- 21号路：1,9 → 1,8 → 0,8
- 22号路：0,5 → 0,4
- 23号路：0,4 → 0,3 → 0,2 → 0,1
- 24号路：7,1 → 7,0
- 25号路：7,0 → 8,0

## 扩展接口

- 城都预留：[-10, 0, 10, 10]；0,1 → -1,1（land）
- 七岛预留：[0, 10, 6, 6]；1,9 → 1,10（sea）
- 橘子群岛预留：[6, 10, 8, 6]；8,9 → 8,10（sea）
- 北方高地预留：[-10, -4, 24, 4]；1,0 → 1,-1（land）
- 东部扩展预留：[9, 0, 5, 10]；8,2 → 9,2（land）
- 西南海域预留：[-10, 10, 10, 6]；仅预留范围

## 旧地图参考

已检查 imported/map_index.json（11686条索引）。下列ID为已存在的候选地图，不等于已经迁入；名称不明确的地点不强行绑定。

- 大木研究所：0,8；旧图候选 待核对
- 常磐森林：3,3；旧图候选 待核对
- 月见山：4,0；旧图候选 67286, 67287, 67288, 67289, 67290, 67291, 67292
- 华蓝洞窟：6,0；旧图候选 61077, 61078, 61079
- 正辉研究所：8,0；旧图候选 待核对
- 发电厂：7,2；旧图候选 67141, 67146
- 岩山隧道：8,2；旧图候选 待核对
- 宝可梦塔：8,3；旧图候选 待核对
- 西尔佛公司：6,4；旧图候选 待核对
- 玉虹百货：3,5；旧图候选 61001, 61002, 61003, 61004
- 地鼠洞穴：6,6；旧图候选 61041, 61042, 61043
- 圣安奴号：5,7；旧图候选 61009, 61014, 61017, 61018
- 狩猎地带：4,8；旧图候选 61068, 61069, 61070, 61071, 61072, 61073, 61074, 61075, 61076
- 红莲研究所：0,9；旧图候选 待核对
- 双子岛冰洞：2,9；旧图候选 61088, 61089, 61090, 61091, 61092
- 冠军之路：0,2；旧图候选 61044, 61045, 61046
- 石英高原联盟：0,0；旧图候选 67213, 67204, 67214

## 下阶段

先使用同一规划数据实施新地图地形与连续道路；需要建立版本化地形迁移才能安全改造既有地区。随后按地标与城市功能片区生成真实建筑；暂不投放人类NPC或剧情。

## 全世界大区预留 v2

原24×20窗口只是关都周边规划，不是世界边界。下表采用原生无限坐标，所有矩形互不重叠。洗翠是神奥历史时期，不重复占地；铠岛、冠之雪原隶属伽勒尔。远洋线路仅为规划，不等于已实现交通。

| 大区 | 左上坐标 | 宽×高 | 分区 |
|---|---|---|---|
| 关都 | 0,0 | 9×10 | 东部本土 |
| 城都 | -10,0 | 10×10 | 东部本土 |
| 丰缘 | -24,12 | 14×14 | 南部海域 |
| 神奥 | -2,-20 | 14×15 | 北部本土 |
| 合众 | 48,0 | 18×18 | 远东大陆 |
| 卡洛斯 | -52,-7 | 16×16 | 西部大陆 |
| 阿罗拉 | 28,23 | 16×16 | 远洋群岛 |
| 伽勒尔 | -52,-28 | 16×18 | 西北大陆 |
| 帕底亚 | -52,12 | 18×18 | 西南大陆 |
| 北上乡 | 16,-16 | 10×10 | 东部本土 |
| 蓝莓学园 | 66,12 | 6×6 | 合众外海 |
| 七岛 | 0,10 | 6×6 | 关都南海 |
| 橘子群岛 | 6,10 | 8×6 | 关都南海 |
| 欧雷 | 76,0 | 14×14 | 外传大陆 |
| 菲蕾 | -29,-20 | 10×10 | 外传地区 |
| 阿尔米亚 | -29,-34 | 10×12 | 外传地区 |
| 奥卜利比亚 | -30,31 | 12×10 | 外传群岛 |
| 乱世地区 | 16,-35 | 14×14 | 外传地区 |
| 菲鲁姆 | 34,-24 | 12×12 | 外传地区 |
| 帕希欧 | 22,12 | 6×6 | 外传群岛 |
| 蓝蒂尔 | 48,28 | 12×10 | 外传群岛 |

主系列九大地区全部预留，另留扩展地区及部分外传地区；未列名的未来地区可继续在同一无限坐标体系扩张。


## 地理实体化 v1（2026-12-13 16:25）

- 地理控制场：ecology_kanto_geography.gd；由规划坐标驱动连续有符号海拔、两条主水系和两条支流、地面道路走廊。
- 新生关都区域使用 kanto_planned_geography_v1；旧 v3 或旧起始区域 3,3 保持原始地貌和 UID。存档标志决定复原所用地形版本，不覆盖已探索地图。
- 同一世界坐标进行高度、海岸及河道采样。道路纹理复用已存在的 road.png，不新增图像或实体所有者。
- 河道仍由原生 water_cells / Basins 统一拥有；跨区水生迁徙使用新版河口坐标，旧地图保持旧版河口规则。
- 城镇、山地、湿地、森林和海岸按规划生物群系选用现有资源、气候及承载量生成器。远方低频模型按快照版本重建气候。
- 本阶段不是城市施工：实际水域中的桥梁、地标专属内部、城市建筑与扩张用地细化尚未完成。旧新版本交界保留原生合法落点检查，不承诺全边界地形逐格相同。

验收：
- qa_reports/kanto_geography_native_dec13_d.log：310/310（157条新版边界采样一致；5个代表区原生生成、水体守恒、个体、原始v3快照重载；14处实际瀑布单元、980处原生道路贴图单元）。
- qa_reports/kanto_geography_cross_final_dec13.log：9/9（实际鲤鱼王AI游泳、原子跨区迁移、唯一身份、双地区完整目录重载）。
- qa_reports/kanto_geography_cross_gpu_dec13_b.log：三处正式场景渲染，12项视觉/地图加载检查通过；同次测试的一项跨区单独快照重载未传身份目录而失败，已由上述最终测试修正并通过。
- QA截图：qa_reports/kanto_geo_gpu_7_4_dec13.png、kanto_geo_gpu_5_0_dec13.png、kanto_geo_gpu_0_8_dec13.png。
- 未对玩家正式存档做写入或执行全关都100天长期模拟；89个新版区域共用生成器，不预先实体化全部区域。


## 陆路与桥梁实体化（2026-12-13 16:49）

- ecology_kanto_transport.gd：原生 GroundGrid 按真实地形、水体和坡度规划道路；共用区内主干、跨区端点、同一城市/景区连接和桥梁生成。
- 首次生成时把实际道路索引记入 kanto_transport_v1，重载保留，不覆盖已生成地图。新增公共桥梁使用原生 structure 及 bridge.png；不填水、不增加独立模拟循环。跨水段有24格连续长度上限，海域不铺桥。
- 后续自然资源补充、传播、洞穴入口和遗迹箱选址避开预留道路。不是删除已存在的资源或永久禁止玩家施工。
- 最终全区：89/89生成、通行、道路连通及重载；80个区域组成单一陆路网络，101对双向道路边界坐标一致；48,965道路格（含197桥面格，分布于13个区域），0格生成障碍。原先27格阻塞全部消除。qa_reports/kanto_transport_all_dec13.json。
- 19/20/21号水路：六对实际液态海水边界均有共同可用单元（144、144、48、45、117、89）；qa_reports/kanto_water_routes_dec13.log。该测试证明水域衔接，不代表客船航运已实现。
- RTX 5060正式场景：华蓝市原生玩家从干岸逐步横跨10格桥面抵达对岸，实际体力消耗、原生身体位置、水量守恒、存档重载通过31/31；qa_reports/kanto_bridge_gpu_dec13.log、kanto_bridge_gpu_dec13.png。
- 本轮只生成隔离验收世界，没有写正式存档。旧起始区3,3和已经生成的旧地图仍需单独安全升级；未执行全关都100天长期生态及十倍速验收。


## 城镇基础建筑与地标实体化（2026-12-13 17:09）

- ecology_kanto_urban.gd：同一原生建筑初始化器供玩家建造与首次城市生成复用。根据已验收地块生成墙、地板、屋顶、门、窗、家具、电力与设施；不用独立城市模拟器。
- 310预留地块中258座基础建筑已生成；剩余52块不等于全是空地，其中包括农田/郊区/扩张等非建筑用途。各设施物品、耗电及碰撞保持原有机制。
- 九处建筑地标（大木研究所、正辉研究所、发电厂、宝可梦塔、西尔佛、玉虹百货、圣安奴号码头服务房、红莲研究所、联盟）为第一阶段基础模块，不是完整原版地标复刻。六处洞穴地标关联真实原生洞穴及入口；地鼠洞穴另一端尚未连接，双子岛使用旧素材冰面及低温生理。
- 49个城镇/地标区全部生成与重载；258/258封闭房间、12,642地板、64套连通供电设施、47治疗机、62电脑。qa_reports/kanto_urban_all_dec13.json。
- GPU实际华蓝市医院：21/21，包括真实开门碰撞、进入室内、走到机器、太阳能供电、拥有伙伴治疗和重复限制、原生重载；双子岛冰洞实际低温、旧素材和截图及重载。qa_reports/kanto_urban_gpu_dec13_b.log；kanto_urban_exterior_dec13.png、kanto_urban_interior_dec13.png、kanto_seafoam_ice_dec13.png。
- 现阶段仅生成新区域；不改玩家现有存档，不投放人类。未完成大型地标专属建筑群、内部多层空间、原版地图剧情迁移、店铺库存经营、道馆挑战、渡船航运、完整100天真实十倍速。

- 原有材料科技制造回归在红莲岛真实海岸完成 338/338（含三个化石、PC、治疗、孵化、材料及组件）。旧高地和淡水测试选址失败系环境约束，最终使用真实海水栖息地而非解除原生限制。qa_reports/kanto_urban_material_island_dec13.log。


## 城镇美化与地标大厅（2026-12-13 18:54）

- ecology_kanto_style.gd 声明城市/功能/地标的原版屋瓦与窗户组合。12张图片均来自本地旧超世代 FA_Outside.png 的实际裁切，具体坐标见 build_assets/ATTRIBUTION.md。保留原生材质、耐久、碰撞和电力，finish/roof_rise 是经验证的公共建筑表现字段。
- 普通住宅保留紧凑布局；公共房屋扩大，入口广场、对称门窗、通道、座位和道馆训练靶共用原生实体。立体坡屋顶共享角点高度，平屋顶适用于现代商业/工业，屋檐覆盖墙线。坡屋面仅表现，屋顶仍不可作为楼层通行。
- 九处地标优先选用20x16、18x14、16x12的合法干燥临路地块，自动降级适应地形；不削山填水。八处大厅为17x13（221格），石英高原为15x11（165格）；原先均49格。原生承重柱保证大跨度屋顶支撑，电路按空间增加太阳能板；非完整原版多层建筑。大地块替代部分普通建设位置，基础建筑数由258变254。
- 最终原生专项49/49区，254座封闭建筑、17,298地板/屋顶、11,777坡屋面、54承重柱、84训练靶、63连通电路；屋面接缝、屋顶支撑、真实素材、存档重载均通过。qa_reports/kanto_landmark_style_all_dec13.json。
- RTX5060实操最终28/28：实际坡屋顶网格、华蓝医疗设施开门进出和供电治疗、金黄西尔佛大地标正式场景、冰洞及原生重载。qa_reports/kanto_landmark_gpu_final_dec13.log；kanto_landmark_hospital_orbit_dec13.png、kanto_landmark_hospital_interior_dec13.png、kanto_landmark_silph_dec13.png。已实际查看坡屋顶和西尔佛图像。
- 仅新生成区域，不改旧地貌/正式存档，不投放人类。多层大楼、完整塔楼及船体、专属剧情、装饰细化与100天十倍速性能尚未验收；本轮没有声称这些已经完成。


## 多层地标（2026-12-13 19:12）

- ecology_kanto_floors.gd：九处地标共37层（28处新增上层空间），西尔佛11层、百货6层、宝可梦塔7层、联盟3层，其余五处2层。楼层数量为当前施工蓝图选择；圣安奴号仅码头设施，不代表船体。
- 上层复用原生室内空间图、移动、角色UID、地图切换、存档与气候机制；明确标记interior，不作为野生洞穴选址，不执行地质风化。真实楼梯相邻层连接，站在楼梯处按Z；上层无法直接跳回室外。地面承重建筑与原版素材外立面显示层数，进入一楼触发屋顶/高层外墙切除。室内家具目前是有碰撞的布置，未实现上层独立物品和设备操作、商业/剧情或电梯。
- 9处原生专项101/101（地图、楼层可达、素材、外部高度、原生重载）；qa_reports/kanto_towers_native_dec13.log。
- RTX5060正式场景最终59/59，从街道走到西尔佛入口、开门进入一楼、楼梯逐层走到十一楼，验证完整世界快照并实际重载正式场景，逐层下降回一楼，唯一身份、体力与最终重载通过；qa_reports/kanto_towers_gpu_walk_dec13.log。截图：qa_reports/kanto_towers_silph_exterior_dec13.png、kanto_towers_silph_1f_dec13.png、kanto_towers_silph_2f_dec13.png、kanto_towers_silph_6f_dec13.png、kanto_towers_silph_11f_dec13.png。
- 仅新生成区域，正式旧存档未修改。上层建筑耐久、玩家自行叠建任意高度、完整原版剧情和多楼层生态/十倍速长期性能尚未验收。


## 紧凑小型社会蓝图（2026-12-13 19:25）

- 后续新生成按功能和当前小型社会需求选尺寸，而非地标知名度：住宅、商业49格，医疗、研究、西尔佛、联盟63格，道馆81格，小型港口、补给、交通等35格。地块选址不再优先占用20x16大地块；保持原生地形、入口、路网和原有美术。
- 西尔佛、宝可梦塔、联盟各2层，其余六处1层；地标合计12层。保留原有多层通用执行机制和历史层数存档读取。正式旧存档不强制拆除，不创建人类NPC。这里的尺寸是初期功能蓝图，不是已模拟得出的员工/顾客容量；未实行全市实际供需和企业人口驱动的建设。
- 49/49区域，257座建筑、14301地面格、64套连通电路，验证所需设备数量、通道连通、每件设备可达、屋顶/素材/存档。qa_reports/kanto_compact_all_dec13.json。
- 40/40原生楼层专项（包括构造的旧11层图结构兼容快照），22/22 RTX5060实际进入西尔佛、两层往返、完整区域存档及正式场景重载。qa_reports/kanto_compact_towers_dec13.log；qa_reports/kanto_compact_gpu_dec13.log。
- 普通建设地块数量尚按此前地区规则，不代表未来必须有257家运营机构。待引入小型社会时以真实需求合并服务、控制运营设施数量及扩建，不把预留用地视作人口指标。未验证真实运营容量或100天十倍速。


## 小型社会公共服务整合（2026-12-13 19:42）

- ecology_kanto_services.gd 按城镇而不是地图格生成初始机构，地标优先，公共服务集中，住宅初始2至4座；不投放居民，不模拟虚假经营或人口。玉虹百货兼商店，联盟内置治疗及训练靶，其他专业设施各自按需保留。
- 仅首次生成占用所需地块；无建设任务的地区保持自然。现有正式存档不拆除。区域地图悬停显示当前实际建筑或明确标为新版规划的设施。
- 最终49/49区域，68座建筑（29住宅、39非住宅），3700格建筑地面、15套电路、0道路阻塞。每座建筑的设备、房间、道路到跨区出口连通及重载通过。qa_reports/kanto_service_all_dec13.json。
- RTX5060实操20/20：华蓝市医院开门、入内、供电、实际伙伴治疗、重复限制、存档重载和区域地图设施提示。qa_reports/kanto_service_gpu_dec13.log。
- 未验证未来真实NPC人口供需、商业库存及收费、道馆挑战、渡船、地鼠洞穴跨端连接及100天十倍速。后续仍由真实需求驱动扩建。


## 城市景观与真实夜景（2026-12-13 19:55）

- ecology_kanto_landscape.gd：仅在已预留且已建设的地块空地放置原生设施；每个已建设区域最多一套独立太阳能街景电路。原版街灯、长椅、花坛、纪念雕像、喷泉裁切与喷泉动画见 build_assets/ATTRIBUTION.md。
- 49区原生布局和存档验收通过，0道路阻塞；实际58街灯（31暖/27冷）、68花坛、39长椅、1纪念雕像、3喷泉、39太阳能板与蓄电池。qa_reports/kanto_landscape_all_dec13.json。此全量报告采样在最终喷泉补 soil_at 与四帧动画之前；最终源针对华蓝市实测26/26通过。
- 统一原生小时电力结算：街灯低自然光阈值0.30启动，每灯每小时1电量，先保障既有设备；喷泉有实际有限雨水且日间有余电才启动，每小时2电量，夜间停泵；循环水库存不凭空增加，当前未单独模拟蒸发。初始蓄电池/喷泉水箱均为空。GPU灯光共用径向贴图，按实际视野开关；喷泉仅可见时播放旧素材四帧。
- RTX5060最终26/26：原生太阳能充电、昼夜开关、每小时电量扣除、断电熄灭、有限雨水收集、防重复、喷泉流动帧、原生存档重载。雨水量以隔离夹具输入现有收集器，不代表实际长期雨水充足。qa_reports/kanto_landscape_gpu_final_dec13.log；day/night/orbit/blackout截图。
- 仅首次生成地区，不改已有正式存档；未建立跨地区电网，不保证连续阴天整夜照明，未测全关都100天或真实10x。尚无独立门灯/商业橱窗发光、港口导航灯；当前夜景由临街暖/冷灯承担。


## 立面照明与有限电力专项（2026-12-13 20:07）

- 入口灯、商业照明橱窗、港区安全标灯复用原版图像；窗户保留承重、碰撞、透光和原 finish。原生非阻挡地下电缆通过有限距离寻路连接已有电路，不填水、不额外造独立发电站。无合法连接时跳过灯具；仅新生成地区。
- 49/49区全量原生通过：23门灯、4橱窗、2港区标灯、73电缆、59街灯；既有39套街景太阳能与蓄电池保留，0阻路。qa_reports/kanto_facade_all_dec13.json。不是每座商业设施均有橱窗灯，不能称全覆盖。
- GPU实际玉虹市、枯叶港区22/22：昼夜纹理和灯光、真实电力、负荷优先级、断电、重载，截图 qa_reports/kanto_facade_day/night/orbit/blackout_dec13.png；原街景喷泉回归26/26，qa_reports/kanto_facade_landscape_regression_dec13.log。实际查看画面。
- 五地区7日原生电力时钟专项（非全生态模拟），168小时/区，真实种子天气，空蓄电池起步，未人为补充电量：街灯/安全标灯849/907=93.6%，门灯及橱窗654/703=93.0%，原有功能负载1013/2184=46.4%，库存与重载无错误。qa_reports/kanto_power_week_dec13.log。原有功能设备常态按小时全额消耗，供电不足仍需按需调度及可靠电源。未实现跨区电网、航行导航系统、长期100天真实十倍速；不改正式存档。

## 2026-12-13 regional ecology / resource / atlas pass

- Source: PokeAPI FireRed/LeafGreen encounter CSV, retained source hashes in data/kanto_regional_encounters.json. Natural walk, fishing, surf and rock-smash only; 69 source locations, 59 evolutionary families. Local weighting is an ecological adaptation, not exact cartridge encounter percentages.
- New planned-region generation uses ecology_kanto_biomes.gd: compatible local/neighbor habitats, native food capacity, aquatic media, finite regional ore types, berry/apricorn pools, terrain-derived soil, shoreline vegetation and deposits. Existing region snapshots and anchor 3,3 remain untouched. No human NPCs or new farming/fishing economy.
- Accepted final generation: 89/89, 1740 initial animals / 40 species, 87 berry/apricorn varieties, 28 waterfall cells; zero generation, road, water-conservation or reload errors. Farm eligibility sampled every four cells; 50264 eligible sample points, not cultivated plots.
- Native GPU acceptance 11/11: actual limestone mining to bag, Lum Berry growth and harvest, both snapshots reload, formal forest scene, 90-cell atlas, fit at 960x640, capture. Native fish movement/transfer 9/9. 3-day isolated region 6,4: 28 initial, 21 births, 9 deaths, 8 severe-need observations of 2405, restored, no road obstruction; not 100-day or 10x certification.
- Evidence: qa_reports/kanto_biomes_all_dec13.json; kanto_biomes_accepted_b[0-3]_dec13.log; kanto_biomes_gpu_final_dec13.log; kanto_biomes_cross_dec13.log; kanto_biomes_soak_dec13.log; kanto_biomes_atlas_dec13.png; kanto_biomes_forest_dec13.png.
- Limitations: unsupported special food sources, non-admitted encounter families, actual cultivation/harvest labor, long-duration predator/prey and population balance, previously generated save regions. No claim of full original encounter completeness.


## 2026-12-13 20:45 regional capacity / production follow-up

- Regional virgin founders now share native land-food masks and finite 14-day stock + renewable food budget; aquatic founders admit against a per-basin 4-channel ledger, with reserved consumption and 2:1 trophic loss. No extra runtime inventory or tick loop. Cache immutable encounter weights. Existing regions remain unchanged.
- Open suitable soil in geography-enabled maps can host independent crop shrubs, including root-free fields; original source validator already supports them. Road cells reject planting. Shore aquatic plant fibers debit native aquatic stock and feed existing inventory/compost recipe; basin drinking/filling remain available from aquatic resource context. No fishing rod/industrial fisheries or humans added.
- 89/89 final founder generation/reload, 1874 founders / 44 actual species / 88 aquatic-food consumers (prior 1740 / 40 / 46). Six newly admitted families, two formerly admitted freshwater families no longer pass the corrected basin budget; no blanket generation bypass. 15 source encounter families still not admitted, including special diets and Sevii-only source locations. 
- Trophic hourly conversion filters local real donors before native targeted BFS, preserving first reachable donor, finite 2:1 debit. No-donor microbenchmark: 200 queries old full BFS 119073 us vs filtered 24407 us (local operation, not whole-game FPS). 24/24 native tests including crop planting/growth/harvest, aquatic stock and bag conservation, actual trophic conversion and reload. 3-day 6,4 soak: 28 founders, 21 births, 9 deaths, 8/2405 severe observations, no road obstruction or restore error, wall 47935ms; not a 100-day/10x or FPS certificate. Formal script parse passed; water resource menu visual/manual path not independently GPU-accepted this turn.
- Evidence: qa_reports/kanto_capacity_all_dec13.json, kanto_capacity_b[0-3]_dec13.log, kanto_capacity_trophic_dec13.log, kanto_capacity_soak_dec13.log.

