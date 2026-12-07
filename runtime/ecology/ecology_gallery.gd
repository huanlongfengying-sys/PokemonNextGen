extends Node2D
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Isolated, interactive presentation inspection. Uses the actual lab and
## shared animator; preview poses never grant gameplay rewards or save.
const Lab=preload("res://runtime/ecology/caterpie_lab.tscn")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Tasks=preload("res://runtime/ecology/ecology_activity_tasks.gd")
const Games=preload("res://runtime/ecology/ecology_games.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
var FAMILY:Array=Profiles.FAMILY.keys()
var NAMES:Array=FAMILY.map(func(id):return Profiles.name_of(id))
const MORE_NAMES={"burrow_dig":"挖掘泥土","rodent_sniff":"嗅闻气味","rodent_nibble":"啃食种子","rodent_carry":"负重搬运","land":"降落","takeoff":"起飞","wake":"苏醒","groom":"自洁","chase":"追逐","play_crawl":"嬉戏","play_flight":"结伴飞舞","seek_play":"寻找玩伴","startle":"惊吓","sad":"悲伤","tired":"疲倦","happy":"开心","hurt":"受击","knockdown":"击倒","lunge":"扑击","slash":"挥击","fatal_hit":"致死演出","stretch":"伸展","greet":"问候","flinch":"退缩","shake":"抖动"}
var lab:Node2D
var controls:CanvasLayer
var species_picker:OptionButton
var action_picker:OptionButton
var target_picker:OptionButton
var number_picker:SpinBox
var speed_picker:OptionButton
var direction_picker:OptionButton
var size_picker:OptionButton
var status:Label
var preview_ids:Array=[]
var playing:=true
var playback:=1.0
var actual:=false
var accumulator:=0.0
var attack_elapsed:=0.0
var attack_pending:=false
var attack_kind:=""
var attack_target:=""
var subject_action:="groom"
var target_id:=""
var elapsed:=0.0
var stage_center:=Vector2i(16,16)

func _ready()->void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	lab=Lab.instantiate(); lab.save_enabled=false; lab.simulation_enabled=false; add_child(lab)
	lab.set_process(false); lab.set_process_unhandled_key_input(false); lab.hud_canvas.hide()
	lab.player.hide()
	lab.animator.sounds_enabled=true
	make_controls(); reset_preview()

func option(parent:Node,title:String,values:Array)->OptionButton:
	var l:=Label.new(); l.text=title; parent.add_child(l)
	var b:=OptionButton.new()
	for value in values: b.add_item(str(value))
	parent.add_child(b); return b
func button(parent:Node,title:String,callback:Callable)->Button:
	var b:=Button.new(); b.text=title; b.pressed.connect(callback); parent.add_child(b); return b
func make_controls()->void:
	controls=CanvasLayer.new(); add_child(controls)
	var panel:=PanelContainer.new(); panel.position=Vector2(12,12); panel.size=Vector2(246,616); controls.add_child(panel)
	var scroll:=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; panel.add_child(scroll)
	var v:=VBoxContainer.new(); v.custom_minimum_size.x=220; v.size_flags_horizontal=Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation",3); scroll.add_child(v)
	var title:=Label.new(); title.text="通用动画鉴赏室"; title.add_theme_font_size_override("font_size",20); v.add_child(title)
	species_picker=option(v,"宝可梦",NAMES); species_picker.item_selected.connect(func(_i): populate_actions(); reset_preview())
	action_picker=option(v,"行为 / 动作",[]); action_picker.item_selected.connect(func(_i): reset_preview())
	target_picker=option(v,"环境对象",["自动匹配","空地","树木","花朵","岸边","落叶","草丛","受击目标"]); target_picker.item_selected.connect(func(_i): reset_preview())
	var label:=Label.new(); label.text="参与数量（隔离样本）"; v.add_child(label)
	number_picker=SpinBox.new(); number_picker.min_value=1; number_picker.max_value=8; number_picker.step=1; number_picker.value=1; v.add_child(number_picker); number_picker.value_changed.connect(func(_n):reset_preview())
	size_picker=option(v,"个体体型（隔离）",["原版名义体型","极小 0.60×","标准 1.00×","极大 1.60×","极小 / 极大交替"]); size_picker.item_selected.connect(func(_i):reset_preview())
	speed_picker=option(v,"播放速度",["0.25×","0.5×","1×","2×","4×"]); speed_picker.select(2); speed_picker.item_selected.connect(func(i):playback=[0.25,0.5,1.0,2.0,4.0][i])
	direction_picker=option(v,"预览朝向",["下","左","右","上"]); direction_picker.select(2); direction_picker.item_selected.connect(func(_i):apply_preview_direction())
	button(v,"播放 / 暂停",func():playing=not playing)
	button(v,"逐帧（暂停）",func():playing=false; advance_visual(1.0/30.0))
	button(v,"重新播放",reset_preview)
	button(v,"中断为休息",interrupt_preview)
	button(v,"真实活动试验",start_actual)
	button(v,"即时撞击 · 真实试验",start_realtime_tackle)
	button(v,"命中试验（仅隔离）",start_hit)
	var fx:=CheckButton.new(); fx.text="粒子特效"; fx.button_pressed=true; fx.toggled.connect(func(b):lab.animator.particles_enabled=b); v.add_child(fx)
	var snd:=CheckButton.new(); snd.text="音效"; snd.button_pressed=true; snd.toggled.connect(func(b):lab.animator.sounds_enabled=b); v.add_child(snd)
	status=Label.new(); status.custom_minimum_size.x=210; status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; status.add_theme_font_size_override("font_size",13); v.add_child(status)
	var keys:=Label.new(); keys.text="H 隐藏界面  空格 暂停\nR 重播  I 中断  Esc 退出"; keys.add_theme_font_size_override("font_size",13); v.add_child(keys)
	populate_actions()

func allowed(species:String,action:String)->bool:
	var bird:bool=Profiles.bird({"species_id":species})
	var rodent:bool=Profiles.rodent({"species_id":species})
	var profile:Dictionary=Profiles.get_profile({"species_id":species})
	var wing:bool=profile.fly
	var larva:bool=profile.life_stage=="larva"
	var pupa:bool=profile.life_stage=="pupa"
	if action=="burrow_dig": return Profiles.digs({"species_id":species})
	if action in ["hover","swim","water_dive","rock_climb"]: return Actions.applicable(species,action)
	if action in Actions.RODENT_ACTIONS: return rodent
	if action in Actions.BIRD_ACTIONS: return bird and (action!="chick_beg" or profile.offspring==species)
	if action in ["eat_seed","feed_chick"]: return profile.diet=="seed" if action=="eat_seed" else bird
	if action in Tasks.MODES:
		if pupa: return false
		if action in Tasks.WORM: return larva
		if action in Tasks.WING: return wing
		return true
	if pupa: return action in ["pupa","pupa_sense","pupa_rest","pupa_react","rest","hurt","knockdown","dead","corpse","guard","flinch","startle","sad"]
	if action=="gust": return profile.body=="winged"
	if action=="silk_cast": return larva
	if action in ["pupa","pupa_sense","pupa_rest","pupa_react"]: return false
	if action in ["race_fly","glide","dive","pull_up","formation_fly","nest_build"]: return wing
	if action in ["race_run","hide_seek","game_search","leaf_push","leaf_toss","leaf_pick","leaf_balance","leaf_carry","nest_deposit","branch_step","obstacle_step","leaf_pass","leaf_receive"]: return larva
	if action in ["fly","takeoff","land","aerial_show","play_flight","courtship"]: return wing
	if action in ["nectar","emerge"]: return profile.body=="winged"
	if action in ["eat_leaf","spin","climb","roll","hide","hatch","egg"]: return larva
	return true
func populate_actions()->void:
	action_picker.clear()
	for action in Actions.action_ids():
		if not allowed(FAMILY[species_picker.selected],action): continue
		var games:Dictionary={"game_ready":"游戏准备","game_search":"寻找伙伴","game_found":"发现伙伴 / 欢庆","race_run":"地面竞速动作","race_fly":"飞行竞速动作","bite":"虫咬","gust":"起风","guard":"变硬","silk_cast":"吐丝招式","corpse":"尸体静置"}
		action_picker.add_item(str(games.get(action,Actions.TASK_NAMES.get(action,lab.ACTIONS.get(action,MORE_NAMES.get(action,action))))))
		action_picker.set_item_metadata(action_picker.item_count-1,action)
		if action=="groom": action_picker.select(action_picker.item_count-1)
	for action in ["hide_seek","race","sparring","chase"]+Tasks.MODES:
		if not allowed(FAMILY[species_picker.selected],action): continue
		action_picker.add_item(str(Actions.TASK_NAMES.get(action,"多人捉迷藏" if action=="hide_seek" else "自愿切磋" if action=="sparring" else "追逐轮换" if action=="chase" else "竞速"))+"（真实活动）")
		action_picker.set_item_metadata(action_picker.item_count-1,action)
	if action_picker.selected<0: action_picker.select(0)
func choose(species_index:int,action:String,count:int=1,target:int=0)->void:
	species_picker.select(species_index); populate_actions()
	for i in range(action_picker.item_count):
		if action_picker.get_item_metadata(i)==action: action_picker.select(i); break
	number_picker.set_value_no_signal(count); target_picker.select(target); reset_preview()
func apply_preview_direction()->void:
	if actual: return
	for uid in preview_ids:
		if lab.world.animals.has(uid): lab.world.animals[uid].direction=[2,4,6,8][direction_picker.selected]
	lab.animate_actors(0.0)
func choose_game(species_index:int,action:String,count:int=2)->void:
	species_picker.select(species_index); populate_actions()
	for i in range(action_picker.item_count-1,-1,-1):
		if action_picker.get_item_metadata(i)==action: action_picker.select(i); break
	number_picker.set_value_no_signal(count); reset_preview()
func requested_target(action:String)->String:
	var forced:Array=["","","tree","flower","water","leaf","grass","actor"]
	if target_picker.selected>0: return forced[target_picker.selected]
	if action in Tasks.MODES: return str(Leisure.MODES[action].resource)
	if action in ["eat_leaf","spin","climb","pupa","pupa_rest","pupa_sense","pupa_react","emerge","courtship"]: return "tree"
	if action in ["nectar","sniff"]: return "flower"
	if action=="eat_seed": return "seed"
	if action=="dust_bath": return "dust"
	if action in ["beak_rub","feed_chick","chick_beg","nest_guard"]: return "tree"
	if action in ["drink","bathe","play_water"]: return "water"
	if action=="play_leaf": return "leaf"
	if action in ["hide","hide_seek"]: return "grass"
	if action in ["lunge","slash","fatal_hit","bite","gust","silk_cast"]: return "actor"
	return ""
func empty_fixture()->void:
	for id in lab.leaf_transfers.keys(): lab.finish_leaf_transfer(id)
	for node in lab.actors.values(): node.free()
	lab.actors.clear(); lab.world=Model.new()
	lab.world.bird_family_enabled=Profiles.get_profile({"species_id":FAMILY[species_picker.selected]}).diet=="seed"
	lab.world.setup(); lab.world.animals.clear(); lab.world.activities.clear(); lab.world.tribes.clear(); lab.rendered_hit_serial=0; lab.rendered_battle_serial=0; lab.rendered_leaf_serial=0; lab.rendered_presentation_serial=0
	if Profiles.rodent({"species_id":FAMILY[species_picker.selected]}):
		if not lab.world.individual.load_rodents(): push_error("Gallery rodent catalog unavailable")
	# Rebuild only venue resources added/removed by the selected family.
	for id in lab.plants.keys():
		if not lab.world.resources.has(id): lab.plants[id].get_parent().free(); lab.plants.erase(id)
	lab.make_resources()
	for r in lab.world.resources.values(): r.occupants.clear()
	if size_picker.selected>0:
		lab.world.spatial_motion_enabled=true; lab.world.size_variation_enabled=true
	preview_ids.clear(); lab.resource_reactions.clear()
func selected_percentile(index:int)->float:
	return 0.0 if size_picker.selected==1 else 1.0 if size_picker.selected==3 else float(index%2) if size_picker.selected==4 else 0.5
func legal_preview_spawn(species:String,p:Vector2i,gender:String,egg:bool,q:float)->String:
	if size_picker.selected==0: return lab.world.spawn(species,p,gender,egg)
	var probe:Dictionary={"uid":"gallery_probe","species_id":species,"is_egg":egg,"size_value":q,"attached":""}
	if not lab.world.SpatialMotion.landing_clear(lab.world,probe,p): return ""
	var uid:String=lab.world.spawn(species,p,gender,egg)
	if uid!="": lab.world.animals[uid].size_value=q
	return uid
func reset_preview()->void:
	if action_picker==null or action_picker.selected<0: return
	actual=false; attack_pending=false; attack_target=""; elapsed=0.0; accumulator=0.0
	empty_fixture()
	# Grow the already installed leaf litter by an ordinary hour of world ticks,
	# not by inserting a successful interaction or manually granting stock.
	# Ordinary environment time advance to daylight before introducing the
	# controlled gallery actors; never override their actual day/night rules.
	for i in range(84): lab.world.tick()
	subject_action=str(action_picker.get_item_metadata(action_picker.selected))
	var kind:=requested_target(subject_action); target_id=""; stage_center=Vector2i(16,16)
	if kind in ["","actor"]:
		var best_clearance:=-1.0
		for y in range(9,22):
			for x in range(10,25):
				var candidate:=Vector2i(x,y)
				if not lab.world.walkable(candidate): continue
				var clearance:=99
				for r in lab.world.resources.values():
					if r.kind=="tree": clearance=mini(clearance,lab.world.distance(candidate,lab.world.pos(r.cell)))
				var score:float=clearance-float(lab.world.distance(candidate,Vector2i(16,16)))*0.05
				if score>best_clearance: best_clearance=score; stage_center=candidate
	if kind not in ["","actor"]:
		var closest:=99999
		for r in lab.world.resources.values():
			if r.kind!=kind or (kind=="leaf" and r.stock<=0): continue
			for p in lab.world.available_cells(r,false):
				var d:int=lab.world.distance(p,Vector2i(16,16))
				if d<closest: closest=d; stage_center=p; target_id=r.id
	if subject_action=="hide_seek":
		# Choose a real reachable venue for the requested group instead of
		# always choosing the nearest isolated bush. No grass is fabricated.
		var best_score:=99999.0
		var required:=maxi(2,int(number_picker.value))
		for y in range(4,Model.HEIGHT-4):
			for x in range(4,Model.WIDTH-4):
				var candidate:=Vector2i(x,y)
				if not lab.world.walkable(candidate) or lab.world.resource_at(candidate)!="": continue
				var sites:=Games.grass_sites(lab.world,candidate)
				if sites.size()<required: continue
				var sum:=0
				for id in sites.slice(0,required):
					sum+=lab.world.distance(candidate,lab.world.pos(lab.world.resources[id].cell))
				var score:float=sum+lab.world.distance(candidate,Vector2i(16,16))*0.2
				if score<best_score: best_score=score; stage_center=candidate; target_id=sites[0]
	var species:String=FAMILY[species_picker.selected]
	var slots:Array=[stage_center]
	if subject_action=="courtship" and target_id!="" and lab.world.resources[target_id].kind=="tree":
		for p in lab.world.available_cells(lab.world.resources[target_id],false):
			if p not in slots: slots.append(p)
	for radius in range(1,9 if size_picker.selected>0 else 5):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if absi(x)+absi(y)!=radius: continue
				var p:=stage_center+Vector2i(x,y)
				if not lab.world.walkable(p) or p in slots: continue
				if Profiles.capability({"species_id":species},"fly") and subject_action!="courtship" and slots.any(func(q):return lab.world.distance(q,p)<3): continue
				slots.append(p)
	var count:int=int(number_picker.value)
	for spawn_cell in slots:
		var i:int=preview_ids.size()
		if i>=count: break
		var starting_species:String=species
		if subject_action=="emerge":
			for id in Profiles.FAMILY:
				if Profiles.FAMILY[id].get("evolution","")==species and Profiles.FAMILY[id].life_stage=="pupa": starting_species=id; break
		var id:String=legal_preview_spawn(starting_species,spawn_cell,"FEMALE" if i%2==0 else "MALE",subject_action in ["egg","hatch"],selected_percentile(i))
		if id=="": continue
		preview_ids.append(id)
		var a:Dictionary=lab.world.animals[id]; a.activity="game_ready" if subject_action not in Actions.action_ids() else subject_action; a.target=target_id
		if lab.world.spatial_motion_enabled and Profiles.flies(a) and subject_action in lab.world.SpatialMotion.AIR_ACTIONS+["bank_turn"]:
			var origin:Vector3=lab.world.SpatialMotion.location(lab.world,a,lab.world.pos(a.cell),0,false)
			var dest:Vector3=lab.world.SpatialMotion.location(lab.world,a,lab.world.pos(a.cell),0,true)
			if lab.world.SpatialMotion.permits(lab.world,a,origin,dest): a.space_airborne=true; a.flight_level=0
		if subject_action=="emerge":
			# Isolated preview begins at the declared maturity threshold.
			# Actual evolution still follows the ordinary lifecycle and clearance gate.
			a.reserve=100
			lab.world.individual.update_level(a,int(Profiles.get_profile(a).get("evolution_level",a.level)))
		if not target_id.is_empty() and lab.world.resources[target_id].kind=="tree" and subject_action in ["climb","spin","pupa","pupa_rest","pupa_react","pupa_sense","emerge","courtship"]:
			for p in lab.world.available_cells(lab.world.resources[target_id],false):
				if lab.world.distance(lab.world.pos(a.cell),p)==0: lab.world.attach(a,target_id); break
	if kind=="actor":
		for d in lab.world.DIRS:
			var p:Vector2i=stage_center+d
			if lab.world.walkable(p) and not preview_ids.any(func(id):return lab.world.pos(lab.world.animals[id].cell)==p):
				attack_target=legal_preview_spawn("CATERPIE",p,"MALE",false,selected_percentile(1))
				if attack_target!="": break
		if not attack_target.is_empty(): lab.world.animals[attack_target].activity="rest"
	lab.player.position=lab.feet(stage_center)+Vector2(-78,0)
	lab.player.hide()
	lab.camera.zoom=Vector2(1.0,1.0) if subject_action in ["hide_seek","race","chase"] else Vector2(2.0,2.0)
	lab.sync_actors(false)
	for uid in preview_ids:
		if lab.actors.has(uid): lab.actors[uid].set_meta("gait_preview",true)
	apply_preview_direction()
	# Real lifecycle transitions keep the previous sprite in the shared renderer.
	if subject_action in ["hatch","emerge"]:
		for id in preview_ids:
			var a:Dictionary=lab.world.animals[id]
			var profile:Dictionary=Profiles.get_profile(a)
			a.stage_age=int(profile.get("pupal_minutes",1440) if subject_action=="emerge" else profile.get("birth_minutes",1440))-5
			if subject_action=="emerge" and a.attached=="": continue
			lab.world.tick_animal(a)
		lab.sync_actors(false)
	lab.animate_actors(0.0)
	if size_picker.selected>0: fit_size_camera(0.0,true)
	status.text="演出预览 · 不产生游戏收益\n"+str(preview_ids.size())+" / "+str(count)+"只 / "+subject_action
	if preview_ids.size()<count: status.text+="\n场地不足，未强行放置重叠个体。"
	playing=true
func interrupt_preview()->void:
	actual=false; attack_pending=false
	for duel in lab.world.duels.keys(): Combat.finish(lab.world,duel,"gallery_interrupted")
	for id in preview_ids:
		var a:Dictionary=lab.world.animals[id]; Leisure.remove(lab.world,a); a.activity="rest" if a.alive and a.hp>0 else "knockdown" if a.alive else "dead"
		if lab.actors.has(id):
			var node:Node2D=lab.actors[id]
			for k in ["battle_pose","pending_hit","transition","reaction","stage_transition","food_receipt","food_anchor"]:
				if node.has_meta(k): node.remove_meta(k)
	lab.sync_actors(false); status.text="已中断至休息（保留真实状态）"
func start_actual()->void:
	if subject_action!="sparring" and subject_action not in ["eat_leaf","eat_seed","nectar","drink"] and not Leisure.MODES.has(subject_action):
		status.text="该动作尚无直接娱乐入口；可观察演出。"; return
	if subject_action in ["hop","roll","eat_seed"] and size_picker.selected==0: size_picker.select(2)
	reset_preview()
	if preview_ids.is_empty(): return
	for id in preview_ids:
		# Explicit initial conditions for the isolated activity test. No stock
		# or success event is injected; live-world QA uses natural conditions.
		var a:Dictionary=lab.world.animals[id]; a.activity="rest"; a.hunger=10.0; a.thirst=10.0; a.energy=90.0
	var a:Dictionary=lab.world.animals[preview_ids[0]]
	if subject_action in ["eat_leaf","eat_seed","nectar","drink"]:
		if size_picker.selected>0:
			lab.world.realtime_combat_enabled=true; lab.world.continuous_ground_enabled=true; lab.world.continuous_space_enabled=true
		for id in preview_ids:
			var consumer:Dictionary=lab.world.animals[id]
			# Initial needs of an isolated fixture, not a completion grant.
			if subject_action=="drink": consumer.thirst=70.0
			else: consumer.hunger=60.0
		actual=true; accumulator=0.0; playing=true
		status.text="真实觅食/饮水 · 实际寻路、库存扣除及需求反馈"
		return
	if subject_action=="sparring":
		if preview_ids.size()<2: status.text="切磋需要至少两名实际参与者"; return
		if not Combat.start(lab.world,preview_ids[0],preview_ids[1]): status.text="双方未接受或身体/场地条件不满足"; return
		actual=true; accumulator=0; playing=true; status.text="真实切磋 · 同一招式/HP/PP结算"; return
	if not Leisure.start(lab.world,a,subject_action): status.text="场地、能力或身体需求不满足"; return
	if subject_action in ["hop","roll"]:
		lab.world.realtime_combat_enabled=true; lab.world.continuous_ground_enabled=true; lab.world.continuous_space_enabled=true
		lab.world.Motor.queue_exercise(lab.world,a,subject_action,a.leisure_id)
	var s:Dictionary=lab.world.activities[a.leisure_id]
	for id in preview_ids.slice(1):
		var b:Dictionary=lab.world.animals[id]
		if Leisure.MODES[subject_action].group:
			Leisure.join(lab.world,s,b,"performer" if Leisure.supported(b,subject_action) else "watcher",Leisure.slot_for(lab.world,s,b))
	actual=true; accumulator=0; playing=true; status.text="真实五分钟调度 · 资源、需求和状态真实变化\n隔离世界不写存档"
func start_realtime_tackle()->void:
	if size_picker.selected==0: size_picker.select(2)
	var index:=species_picker.selected
	if not Profiles.FAMILY[FAMILY[index]].mobile: return
	choose(index,"sparring",2)
	if preview_ids.size()!=2: status.text="没有合法的双人场地"; return
	lab.world.realtime_combat_enabled=true
	for uid in preview_ids:
		var a:Dictionary=lab.world.animals[uid]; var other:String=preview_ids[1] if uid==preview_ids[0] else preview_ids[0]
		# Explicit isolated test cohort with prior familiarity, not a forced hit.
		a.activity="rest"; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.stress=0.0; a.nature="JOLLY"
		a.relationships[other]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":lab.world.minute}
	if not Combat.start(lab.world,preview_ids[0],preview_ids[1]): status.text="双方未接受或撞击不可用"; return
	actual=true; playing=true; accumulator=0.0; status.text="即时撞击 · 实际碰撞与闪避 · 60Hz · 不写存档"
func start_hit()->void:
	if subject_action not in ["lunge","slash","fatal_hit"]: status.text="先选择扑击、挥击或致死演出"; return
	reset_preview()
	if attack_target.is_empty() or preview_ids.is_empty(): status.text="请选择受击目标"; return
	var attacker:Dictionary=lab.world.animals[preview_ids[0]]; var target:Dictionary=lab.world.animals[attack_target]
	var d:Vector2i=lab.world.pos(target.cell)-lab.world.pos(attacker.cell)
	attacker.direction=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	attack_kind=subject_action; attack_elapsed=0; attack_pending=true; playing=true
func fit_size_camera(dt:float,immediate:bool=false)->void:
	var bounds:=Rect2(); var found:=false
	for id in preview_ids+[attack_target]:
		if not lab.actors.has(id): continue
		var sprite:Sprite2D=lab.actors[id].get_node("Sprite")
		var rect:Rect2=sprite.global_transform*sprite.get_rect()
		bounds=rect if not found else bounds.merge(rect); found=true
	if not found: return
	var viewport_size:=get_viewport_rect().size
	var left_panel:=258.0 if controls.visible else 0.0
	var zoom:=clampf(minf((viewport_size.x-left_panel-48.0)/maxf(1.0,bounds.size.x+48.0),(viewport_size.y-48.0)/maxf(1.0,bounds.size.y+48.0)),0.5,2.2)
	var focus:=bounds.get_center()-Vector2(left_panel/(2.0*zoom),0)
	var weight:=1.0 if immediate else minf(1.0,dt*5.0)
	lab.player.position=lab.player.position.lerp(focus,weight)
	lab.camera.zoom=lab.camera.zoom.lerp(Vector2.ONE*zoom,weight)
func advance_visual(delta:float)->void:
	var dt:=delta*playback; elapsed+=dt
	for uid in preview_ids:
		if lab.actors.has(uid): lab.actors[uid].set_meta("gait_preview",not actual)
	if actual:
		if lab.world.realtime_combat_enabled:
			var flags:int=lab.world.advance_realtime(dt)
			if flags!=0: lab.sync_actors()
			if subject_action=="sparring" and lab.world.duels.is_empty():
				actual=false; status.text="即时切磋结束 · 实际命中 %d 次"%int(lab.world.totals.get("hit_serial",0))
			elif subject_action in ["hop","roll"] and lab.world.activities.is_empty() and not preview_ids.any(func(id):return lab.world.animals[id].has("rt_space")):
				actual=false; status.text="真实运动结束 · 完成 %d 次"%int(lab.world.totals.get("exercise_completed",0))
		else:
			accumulator+=dt
			if accumulator>=0.8: accumulator-=0.8; lab.world.tick(); lab.sync_actors()
	if attack_pending:
		attack_elapsed+=dt
		if attack_elapsed>=0.35:
			var target:Dictionary=lab.world.animals[attack_target]
			# Only this isolated explicit damage fixture may cause injury/death.
			var amount:int=int(target.hp) if attack_kind=="fatal_hit" else 3
			if lab.world.hit(lab.world.animals[preview_ids[0]],target,amount,attack_kind=="fatal_hit",{"trauma":attack_kind=="slash" or attack_kind=="fatal_hit"}):
				lab.sync_actors(false)
				status.text="真实伤害回执：HP %d/%d"%[target.hp,Vitals.maximum(target)]
			attack_pending=false
	if not actual:
		if lab.world.realtime_combat_enabled and preview_ids.any(func(id):return lab.world.Motor.exercise_job(lab.world.animals[id])):
			lab.world.advance_realtime(dt)
			lab.sync_realtime_actors()
		for id in preview_ids:
			var a:Dictionary=lab.world.animals[id]
			if not target_id.is_empty() and a.activity in ["eat_leaf","nectar","spin","climb","sniff","play_leaf","hide","play_water","bathe"]:
				if fmod(elapsed,float(Actions.clip_for(a.activity)[0]))<0.08: lab.resource_reactions[target_id]=0.65
	lab.sync_realtime_actors(); lab.animate_actors(dt)
	if size_picker.selected>0: fit_size_camera(dt)
	elif subject_action in ["hide_seek","race","chase"] or subject_action in Tasks.ROUTES or subject_action in Tasks.GROUP:
		# Track the real participant positions. Zoom does not change physical
		# footprint or sprite scale, and the production camera is unaffected.
		var bounds:=Rect2(lab.feet(stage_center),Vector2.ZERO)
		for id in preview_ids:
			if lab.actors.has(id): bounds=bounds.expand(lab.actors[id].position)
		var focus:=bounds.get_center()
		var target_zoom:=clampf(minf(680.0/(bounds.size.x+180),440.0/(bounds.size.y+140)),0.9,2.2)
		lab.player.position=lab.player.position.lerp(focus+Vector2(-55/target_zoom,0),minf(1.0,dt*4.0))
		lab.camera.zoom=lab.camera.zoom.lerp(Vector2.ONE*target_zoom,minf(1.0,dt*3.0))
	lab.update_tree_occlusion(dt,lab.player.position if subject_action in ["hide_seek","race","chase"] else lab.feet(stage_center))
func _process(delta:float)->void:
	if lab!=null and playing: advance_visual(delta)
func _unhandled_key_input(event:InputEvent)->void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_H: controls.visible=not controls.visible
		KEY_SPACE: playing=not playing
		KEY_R: reset_preview()
		KEY_I: interrupt_preview()
		KEY_ESCAPE: get_tree().quit()
