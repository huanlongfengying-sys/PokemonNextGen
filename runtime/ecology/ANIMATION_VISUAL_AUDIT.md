# VISUAL-004 · 逐定义画面核对与剩余门禁

2026-12-03 23:19 MST。依据 `tools/qa_ecology_animation_audit.gd` 实际GPU运行生成的 `animation_audit_index.json`、`animation_audit_00.png` 至 `animation_audit_17.png` 五帧时序组，以及另行运行的真实任务与正式切磋时序图。不是盲测，不是全部物种/角度/音频实时录像验收。逐组读取实际帧；动作名字已知，因此不将主观推测算作无字辨识通过。每组顺序对应原索引的五行。近景审计关闭粒子和声音，正式活动专项另开效果。90定义、89有姿态变化、1个静态尸体，不等同79项语义合格。

| 图组 | 动作逐项核对 | 待关闭的问题 |
|---|---|---|
| 00 | rest：呼吸微动；crawl：体节伸缩；fly：翼拍与影子；climb：上树主体；land：高度转换 | 休息微动不应夸成独立娱乐；爬行/攀树/着陆需确认正式路径完整连续反馈 |
| 01 | takeoff：展翼升高；eat_leaf：树旁口部动作；nectar：花边翼拍；drink：水岸身体与涟漪；sleep：身体安静及睡眠符号 | 食叶和采蜜须同时看到实际食物扣除；睡眠与静止区分仍依赖符号 |
| 02 | wake：伸展；groom：蜷身自洁；spin：吐丝；pupa：固定蛹态；emerge：羽化 | 自洁已有尘屑及闪光专项；吐丝/裂壳的完整前后状态须结合真实进化时序，而非单姿态循环 |
| 03 | hatch：孵化；dance：节奏旋身；hop：跃起；roll：翻转；sunbathe：舒展低伏 | 孵化依赖实际蛋壳变化；晒太阳与休息需要时间/日照语义，不凭一个近似姿势计数 |
| 04 | sniff：花旁转身；observe：转头；aerial_show：倾斜展翅；watch：轻微姿态；chat：抬头微动 | 观察/观看/聊天很近似，必须由真实对象、观众和应答补足；花香不可凭粒子冒充 |
| 05 | chase：快速蠕动；play_crawl：蜷身；play_flight：翼拍；seek_play：寻伴步态；play_leaf：树旁翻转 | 前四项在独体画面不易与普通移动区分；真实追逐尚缺自然完赛。玩叶必须有实际实体移动 |
| 06 | startle：惊动；sad：低伏；tired：疲倦；happy：抬身；hurt：退缩 | 情绪符号已缩小上移，部分主体动作仍相似；真实情绪条件和完整反应需补，不按5项盲测通过 |
| 07 | knockdown：侧倒；dead：躺倒；lunge：前冲；slash：弧形攻击；fatal_hit：致命演出 | 受击/KO/死亡已接真实状态；slash及fatal_hit本家族正式非致命切磋未调用，不因预览计为正式动作 |
| 08 | courtship：侧翼舞；hide：草丛遮挡；play_water：水边跃动；bathe：低伏水波；companion：安静微动 | 求偶/陪伴须看双主体；玩水与洗澡动作仍近似，真实水面/清洁变化才成立 |
| 09 | pupa_sense：微转；pupa_rest：固定休息；pupa_react：轻摆；egg：摇动；stretch：收缩伸展 | 蛹前三项很相似但不应强行移动蛹；需要环境刺激与可辨反应。蛋摇动不是实际孵化 |
| 10 | greet：招呼微摆；flinch：轻缩；shake：抖动；game_ready：伏身；game_search：转向搜索 | 游戏准备和惊动相似，独体不能证明迎接/搜索对象。shake需水、尘或真实附着状态反馈 |
| 11 | game_found：跃起庆祝；race_run：快节奏蠕动；race_fly：快翼拍；nest_build：侧身展翼；bite：前冲 | 竞速要实际赛道与终点；巢材对象必须可见；虫咬与撞击仍需差异化接触反馈 |
| 12 | gust：翼拍；guard：收身；silk_cast：甩身；corpse：静态；leaf_push：前伏 | 起风/吐丝需真正命中目标的独立轨迹，静尸不算运动动画；推叶必须看物体位移 |
| 13 | leaf_toss：昂身；leaf_pick：头部抬起；leaf_balance：顶身；leaf_carry：蠕动；nest_deposit：伏身 | 纯姿态不足，真实任务有落叶唯一所有权/移动/入巢；需提高近景物体识读，不可把这组姿态当五个完整交互 |
| 14 | flower_watch：朝花；pond_watch：朝水；branch_rest：低伏；dawn_watch：转身；call：抬头与声波 | 观赏/休息靠场地；声波已有、但鸣叫应答的实际音色未独立听验 |
| 15 | answer：抬身与声波；listen：轻伏；scent_check：抬头；branch_step：背向步态；shore_step：侧向步态 | 应答与倾听必须看参与双方；后两项需真实枝位/水岸路径，不能只看循环 |
| 16 | glide：翼展；dive：斜身下沉；pull_up：斜身升高；obstacle_step：伸缩；mirror_bow：俯身 | 滑翔/俯冲/拉升已有不同高度和姿态，需正常速度连续运动复验；绕障/模仿要真实障碍或对手 |
| 17 | mirror_twist：转身；formation_fly：翼拍；leaf_pass：前伸；leaf_receive：收身；splash：涟漪 | 真实多人专项已看到翼间距、叶片交接与水面；高度拥挤仍叠翼，叶片颜色接近地面。不能计为全部无字语义通过 |

正式动态实证：`formal_combat_timed_frames.png`为真实B邀约后回合、撞击和目标反馈；`task_visual_*`为真实活动五项的连续时序截取。`flight_height_actual.png`六翼间隔专项通过；40个体压力帧 `formal_density_actual.png` 仍有翼缘重叠及纵向队列，未关闭美术门禁。各动作真实调度覆盖另见对应版本长测 `NATURAL_COVERAGE`，不要与渲染器过渡动作或隔离演出混算。

下一门禁：在实际适用身体、对象、环境与速度条件下逐个完整动态观看并进行无字辨识；恢复声音与粒子，检测实际发声与限流。改善高密度地面落脚与共享空域的避让、细小动作主体和锚点，未满足身体能力的通用动作保持阻断。不扩其他物种以凑数。

## VISUAL-005 实机补验

真实地面与飞行追逐回合的无字画面 `game_gallery_chase_0_*.png`、`game_gallery_chase_2_*.png` 可见身体方向与实际位移，早期取样仍像并行移动，故增加真实回合派生的跑者和追者姿态。最终仍需完整回合的语义盲测。五组实际鉴赏室游戏20/20不等于动作语义合格。伤病四帧 `injury_005_actual.png` 和正式切磋六帧可见接触、退缩和收尾；旧受击重复播放已改为一次回执，轻伤痕迹微小，仍需改善中近景辨识。新落叶实际物体统一16px，并非替换或缩小精灵。

原鸣叫/应答同步执行阶段、两种音高和声波；实际AudioEffectCapture非零混音，命中独立声音通道，节点池停止两通道，11/11。无实际人耳监听能力，不计全部音色/同步审美验收。候选48只 `spatial_005_density.png` 的规则站位动态采样无新三维实体重叠，但仍存在投影遮挡、树冠穿叠和非自然站位；空域候选未发布。90定义及79项独立无字语义门禁维持原口径。

## VISUAL-006（2026-12-04 00:41，本机 -06:00）
- formal_spatial_006.png：实际主场景隔离48个体60生态分钟六帧，读取画面；翼缘清楚分离、同高度插值修复，初始整齐阵列及树冠遮挡仍不够自然。检测三类冲突0仅为当前压力场景与包围框阈值证据，不发布全空域。
- feeding_006_eat_leaf.png / feeding_006_nectar.png / feeding_006_drink.png：真实资源扣除回执、六个时序采样，18/18技术专项。采蜜有口部接近花朵及翼部动作，饮水有岸边口部与波纹，食叶实体叶片有变化但原比例下太细小、树枝移动阶段遮挡明显；后者仍需优化，前两项也未完成正式场景盲看与声音整段验收，不增加79项完成计数。
- caterpie_gallery_hatch.png / caterpie_gallery_emerge.png：实际壳体分离可见；本轮修正旧形态锚点、一次性过渡和池化初始化。单帧不足以宣布完整阶段视觉通过。其他动作继承既有定义、真实接线及测试；尚未重新逐项无字完整动态检查全部90项。
- 当前仅有三种真实身体适配；八类通用契约仍不等于八类视觉合格。完整79项已验收数量尚未建立，不以日志中出现的动作名替代。

## VISUAL-007/008（2026-12-04）
- 正式自然触发采集与主场景动态播放索引 formal_natural_007_index.json、formal_natural_007r2_index.json：81种真实触发证据，首轮78种完整技术播放，次轮补齐happy；技术动态接线累计79种，绝非79项无字审美通过。实际逐组阅读五帧时序，部分动作仍近似，个别镜头错过主体，传叶与幼虫正常比例细小。真实食叶加入攀附过程、口部咬食及局部冠叶形变，正式画面可见主体但仍需全段和多角度辨识。旧动画定义不因此计入视觉合格。
- 64只隔离正式压力画面 formal_spatial_007_64.png（008重跑），实际六帧可见翼缘分离及个体运动，初始阵列规则、植被较稀疏，不能据此断言自然群飞美术完成。008 P95 12.777ms，三类碰撞指标0，16/16技术测试。枝位离场姿态由物理方向驱动，落叶纹理共享及传叶对象池9/9，真实任务15/15、觅食18/18、节点池11/11、正式入口31/31，仍保留完整语义、声音及自然长期画面审计门禁。
- formal_branch_008.png：原自然卡枝的双个体从真实同树左右枝位同步离场，正式主场景连续实时间采样六帧，中间轨迹插值与提交端点12/12；可见两只主体分开起飞，仍非全家族无字动作盲测。009重新通过64只正式专项，真实口渴反例的009恢复目前为模型专项，未完成该反例的完整音画实机评价。

## VISUAL-010（2026-12-04）
同一正式场景和鉴赏室共用 `runtime/presentation/ecology_scene.gd` 及可读性增强渲染器，继承原动作状态机。食叶、饮水、采蜜、自洁加强实际身体姿态与对象接触；饮水岸位由真实邻接水格边缘计算，口部接触线与水面波纹不脱离实际消费回执；叶片阴影及池复用，鸣叫/应答声波差异，尘屑按原纹理大小限制。社会准备反馈回归已修复；GPU动作16、鉴赏室29、饮水12、音频11、觅食18、切磋21、正式入口31、发布保护16均通过；最终岸边饮水12/12（`nextgen_010_shore_qa_formal_water_recovery.log`）。80个体压力16/16为技术碰撞门禁，不替代自然群体语义审美。已读食叶/饮水/采蜜抽帧，不能声称已实际完整观看或听验79种；正式技术接线既有79，动作定义90，完整逐项无字动态视觉合格数尚未建立，仍不得发布整体完成结论。
- 010连续录像已实际生成：`formal_review_010.avi`（工程根目录，30FPS，1090帧，36秒10帧）及`formal_review_010_index.json`。9种真实自然触发正式重放，均捕获三阶段与姿态差异，非强制动作；未完成独立语义/听觉审美盲测，不能替代79项视觉门禁。80体及最终饮水抽帧已观察，个体比例保持，幼虫口部仍较细小，枝叶遮挡与正常镜头辨识需继续修正。
## VISUAL-012（2026-12-04 06:36）
- 实际GPU竞技20/20及正式主世界战斗29/29：两只精灵可区分，追逐曲线尾迹与竞速直线气流来自实际位移，停步停止；正式绿毛虫真实攻击及受击画面可见。竞技样本24/27/21帧轮廓超50%遮挡为0。证据 competition_012_chase_actual.png、competition_012_race_actual.png、formal_combat_012_spatial_timed_frames.png；最终日志 nextgen_012_final_competition_visual_retry.log、nextgen_012_formal_spatial_combat.log。
- 不把技术通过当作全动作审美完成：追逐和竞速主体姿态仍相似，本轮没有逐个完整无字视听验收；自然竞速频率与无QA性能尚未闭合。

### VISUAL-023
取消固定轴传播正弦波与worm地面全身弹跳，采用原始方向图、距离相位和轻微局部形变。具体证据和限制见CATERPIE_PROGRESS.md；技术专项并不替代连续播放审美验收。新增Web五档速度、鉴赏室朝向。

### VISUAL-024
90个clip迁移至十类共享原语、头部定向局部俯仰、物理锚点保持、原始四方向与翼拍帧。GPU五帧90/90、参数14304、遮挡7152样本最大5.3118%；真实觅食、音频、任务、孵化、主地图及即时战斗回归通过。87种抽样有变化，蛹休息和尸体静态，shake存在等间隔混叠。完整自然无字动态审美、部分物体接触和跳跃真实物理仍未通过，不声称79项审美合格。详见CATERPIE_PROGRESS.md。

### MOTION-025
真实局部跳跃/翻滚与饮水岸位，专项103项，最终三日自然bad0 severe0，具体参数和限制见CATERPIE_PROGRESS.md。尚未完成所有动作自然完整无字辨识；不增加79项审美完成计数。

## 2026-12-06 unified battle VFX visual delivery
- Scope is presentation only; the closed NG-06 framework is not reopened. Shared ecology_battle_vfx.gd consumes actual carrier shape, element composition, direction, phase and receipts; actor, body, coalesced, detached and world-field views reuse it. Eight phase modes; layered core/aura/accent and three particle streams. Actual hit white flash, wind-up, release, elongated directional wake, impact, guard, status, material/field pulse and fusion cues. Existing original atlas retained; rainbow NORMAL sheet remapped to original neutral flash cells. Eight locally sourced primitive entries added to skill_atlas/manifest.json with original source and SHA256 (Light1, 030-Explosion01, PRAS Explosions/Smokescreen/Fire/Aura Sphere/Slash); no self-drawn assets.
- Particle budget: up to 32 active enhanced effects, each 3 streams capped at 55 particles, culling by existing visibility; visual size in world pixels, no authoritative body/energy/HP movement changes. No extra game ledger. Actual receipt anchors self-clean, including scene teardown. This is not a full-world FPS stress benchmark.
- Fixed final QA: 6 suites/97 passed, exit 0/no errors. 144 visual component combinations (18 types x 8 stages; all 7 tested carrier geometries), textures/emitters/geometry/cap/cleanup. Actual default formal entry GPU (384x288 current 296 founders before isolated in-memory duel), mixed FIRE/FLYING native release/impact, unchanged snapshot after render-only updates. Separate GPU world-field fire/water steam fusion and pulse test, native replay. Body bind/status/guard and cave combat regression are headless, not individually GPU reviewed. Screenshots: .motion-unification/vfx-20261206/formal-charge.png, formal-flight.png, formal-impact.png, world-fusion.png. Early screenshot and stale founder test failures and teardown error retained in logs, corrected and rerun. Existing raw image-loading export warnings remain; no export, 296-actor combat FPS stress or all-species bespoke visuals certified. No formal save writes or Git publication.

## VISUAL-AUDIO-20261206 — body/action matrix and actual mixer corpus
- Production shared animator and capability-derived applicability: 115 actions × nine bodies, 542 applicable pairs and 493 excluded pairs. Active 146 profiles only; five retired excluded. One representative per applicable body/action, seven actual GPU frames per pair (115 sheets, 3,794 sampled actor frames). Initial matrix: three failures (waste contact, aquatic drink contact, quadruped carry static), two donor files incorrectly named OGG (CRACKER-S-ASS-HOLE header, not Vorbis). Corrected using original local Swallow WAV and RB_jump OGG, generic WAV/OGG loader, aquatic intake ripple rather than shore tether, waste soil-cell anchor rather than exact mouth coordinate, and real rodent collection/movement fixture. Final `matrix2/index.json`, `matrix2.engine.log`: 542/542, exit 0; no engine ERROR in final matrix. Fingerprints before/after recorded. Original model and motor SHA256 unchanged.
- Applicability is a presentation audit classification, not a new action permission system. Coverage is body/action, not every species, variant, direction or size. 26 paid food fixture cases, 190/199 required sound routes triggered. The nine unproven action/audio receipt paths: floating absorb_fruit; bird/quadruped/biped/serpent eat_meat; quadruped/serpent eat_seed; bird feed_chick; serpent drink. Absence of a receipt in a controlled fixture is not proof of a broken natural route, and no fake receipt was inserted.
- Actual audio playback through production router, one source at a time via AudioStreamPlayer2D and AudioEffectCapture. 165/165 (146 active cries, 19 common effects), 48 kHz default device, 158.45 seconds source duration, peak range 0.0304–0.2167, nonzero PCM, zero detected clipping; individual recorded WAVs and machine-readable `audio/index.json`; `audio.engine.log` exit 0. Four replacement donor files documented with source/hash in `data/AV_SOUND_SOURCE.json`; source local, redistribution rights not established. No claim of subjective ear audition (no listening capability).
- Additional regression: audio 11/11, skill visual semantics 1,632/1,632 (180 compiled recipes), registry live GPU 32/32. Registry test first mistakenly run headless and blocked awaiting frame_post_draw; only the owned instance stopped, correct GPU rerun exit 0. All logs retained.
- Human-readable image inspection: first matrix overview `review1/page-00.png`, final focused seven-row `review-fixed.png` actually reviewed. Real rodent carry shows seed and movement. Several isolated poses remain hard to identify without target/context at normal world scale. 326 of 542 classified context-dependent, not a closed full semantic gate. Seven phase samples are not complete continuous blind viewing. All 542 visual semantic identifications and subjective sound suitability are NOT certified; remaining nine real receipt-route tests and context-aware dynamic replays stay open. No formal save writes, new synthetic art, or Git publication.
- Evidence root: `.motion-unification/visual-audio-dec06/`; reproduction: `tools/qa_ecology_full_av_matrix.gd`, `tools/qa_ecology_sound_corpus.gd`, set KANTO_CAPTURE_DIR to a fresh directory, run non-headless with Godot 4.7.2. No external network dependency.