# 宝可梦新世代 / Pokémon Next Generation

**GodotMaker 接管入口（2026-12-04）：** [`PLAN.md`](PLAN.md)。先读属性用途与精简候选、即时反应/闪避规则、任务依赖和验收要求，再读原生态总纲及最新进度；禁止新建工程覆盖既有实现。下文早期范围及进度记录是历史基线，不代替最新证据。

**当前工作入口（2026-12-03）：** [`runtime/ecology/CATERPIE_DEVELOPMENT_PLAN.md`](runtime/ecology/CATERPIE_DEVELOPMENT_PLAN.md)，唯一当前目标为绿毛虫家族完整生态；进度与周期验收记录见 [`runtime/ecology/CATERPIE_PROGRESS.md`](runtime/ecology/CATERPIE_PROGRESS.md)。暂停剧情、其他家族、捕食者和大规模道具移植。下面保留早期导入阶段记录，不能代替最新施工状态。

独立 Godot 4.7.2 迁移工程。第 1 阶段：原始数据与素材导入。无剧情运行器、战斗、存档迁移或正式游戏逻辑。旧超世代工程仅作读取来源。

## 文件布局
- `tools/import_rpgxp.rb`：批量导出可信本地 Ruby Marshal 数据。保留地图编号、尺寸、三层原始 uint16 图块、事件页、指令、图块属性及数据库类型。Ruby 事件脚本仅作为文本保存，绝不执行。专用封装无法直接解析则明确阻断；不自动解密、不假造数据。
- `imported/`：首次全量地图与数据库导出，`report.json` 含错误、资源引用及指令统计；`map_index.json` 为原始索引。`assets_manifest.json` 是资产清单而非全量复制。首次报告的 source_files 字段是未使用计数，不作验收指标。
- `imported_database_v2/`：改进后的数据库单独复验结果，为当前数据库导入权威目录。支持 OrderedHash 和原生 PBAnimation 数组派生类型。动画记录保留在原实例字段中，不能以 Ruby 底层空数组长度当作实际动画数量。
- `tools/prepare_native.py`：按地图导入原图块、自动图块和第一事件页行走图，以 SHA-256 验证复制文件；不重新绘图。按需复制，禁止把封装文件作为 PNG。
- `tools/build_native.gd`：原生 Godot TileMapLayer、TileSetAtlasSource、原图块分块与事件节点转换。图块保留 ID、优先级、四向通行掩码与地形标记。保存后重新加载，逐坐标核对原 ID 和图块属性。缺失原始图块的场景不发布。第一帧自动图块预览、首事件页静态角色预览，不等于原引擎完整遮挡、动画或条件页解释。
- `generated/`：已通过 Godot 原生场景往返验收的地图，可用 Godot 编辑器直接打开。
- `quarantine/`：不合格的第一次 Map_33 测试，绝非正式可用场景。
- `tools/verify_import.py`：独立核对全地图文件覆盖、原始/导出哈希、尺寸、事件/页/指令统计及数据库源文件。生成 `verification.json`。

## 复现
在此目录 PowerShell 执行，使用已安装的 Ruby 3.1.6、Python 3.14 和 Godot 4.7.2。

```powershell
$ruby = '..\tools\qa_ruby_portable_316\rubyinstaller-3.1.6-1-x64\bin\ruby.exe'
& $ruby tools/import_rpgxp.rb --maps all --assets manifest --out imported_fresh
& $ruby tools/import_rpgxp.rb --databases-only --out imported_db_fresh
python tools/prepare_native.py 2033 2043 2005 2373 27501 --imported imported
& 'D:\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script tools/build_native.gd -- 2033 2043 2005 2373 27501
python tools/verify_import.py
```

`--assets referenced` 或 `--assets all` 可在新导出目录中逐文件复制资源，执行源/目标 SHA-256 校验；原始专用封装仍是原始封装，不能当作已转换媒体。`--maps 2033,2043` 支持选择地图。全量导入存在阻断地图时返回非零退出码，报告始终明确记录，不把部分导入误报为全通过。不要修改已存在导出目录；使用新目录重新导入。

## 尚未完成
原始专用封装地图和资源需合法可用的未封装源文件；未找到就保留阻断。全量素材目前仅建立清单，尚未全部复制或验证可解码。原生场景转换仅验收五张地图，不代表全地图视觉验收。剧情暂不开发；后续第 2 阶段才实现角色移动、碰撞、交互、队伍、背包、战斗、存档等基础引擎。未触碰旧游戏存档或正式源码。
