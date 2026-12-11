extends "res://tools/qa_components24_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_CORD","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CLOTH","ECO_FIBER","ECO_WOOD","ECO_QUARTZ","ECO_CANTEEN_FULL"]:bag.add(id,60)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["HOOK","DISPLAY_STAND","PISTON","GEAR","CONTAINER","TRAINING_TARGET"]:check(craft(g,k),"paid "+k)
	var a:Dictionary=g.native_avatar.body(g)
	g.player_survival.energy=100.0
	var recipe_id:=""
	for key in E.RECIPES:
		if E.RECIPES[key].out=="ECO_STONE_BLADE":recipe_id=key;break
	check(recipe_id!="" and E.complete(w,g.player_equipment,g.player_survival,recipe_id).ok,"craft durable equipment")
	if not a.human_equipment.wear.has("ECO_STONE_BLADE"):result();return
	check(E.equip(w,a.human_equipment,"ECO_STONE_BLADE"),"equip original blade")
	E.damage(w,a.human_equipment,"ECO_STONE_BLADE",7)
	var p:=site(g)
	if p.x<0:check(false,"site");result();return
	var hook:=install(g,"HOOK",p,p+Vector2i.DOWN)
	var display:=install(g,"DISPLAY_STAND",p+Vector2i.RIGHT,p+Vector2i(1,1))
	if hook.is_empty() or display.is_empty():check(false,"storage fixtures");result();return
	check(stand(g,p+Vector2i.DOWN) and put(g,hook,"ECO_STONE_BLADE",1),"store worn equipped blade")
	check(hook.building.get("wear",{}).get("ECO_STONE_BLADE")==53 and not a.human_equipment.wear.has("ECO_STONE_BLADE") and a.human_equipment.slots.is_empty(),"wear and slots follow sole owner")
	check(clone(w)!=null,"stored equipment survives canonical snapshot")
	check(not B.storage_move(w,hook,hook) and hook.building.storage.get("ECO_STONE_BLADE")==1,"self transfer cannot duplicate durable stock")
	g.player_survival.energy=100.0
	check(E.complete(w,g.player_equipment,g.player_survival,recipe_id).ok,"craft separate blade while original is stored")
	check(stand(g,p+Vector2i(1,1)) and put(g,display,"ECO_STONE_BLADE",1),"store second blade in separate inventory")
	check(not B.storage_move(w,hook,display) and hook.building.get("wear",{}).get("ECO_STONE_BLADE")==53 and display.building.storage.get("ECO_STONE_BLADE")==1,"durable transfer cannot overwrite destination wear")
	check(clone(w)!=null,"both independent equipment ledgers remain valid")
	check(B.transfer(w,display,g.cell,"ECO_STONE_BLADE",1,false),"retrieve second blade")
	check(E.damage(w,a.human_equipment,"ECO_STONE_BLADE",60) or not a.human_equipment.wear.has("ECO_STONE_BLADE"),"remove second blade through ordinary wear")
	check(not B.storage_move(w,hook.duplicate(true),display) and display.building.storage.is_empty(),"detached storage snapshot cannot duplicate live goods")
	check(B.storage_move(w,hook,display) and display.building.get("wear",{}).get("ECO_STONE_BLADE")==53 and not hook.building.has("wear"),"storage logistics preserves wear")
	check(stand(g,p+Vector2i(1,1)) and B.transfer(w,display,g.cell,"ECO_STONE_BLADE",1,false) and a.human_equipment.wear.get("ECO_STONE_BLADE")==53,"retrieve original wear")
	check(not B.transfer(w,display,g.cell,"ECO_STONE_BLADE",1,false),"cannot duplicate retrieved equipment")
	p=site(g)
	if p.x<0:check(false,"push site");result();return
	var gear:=install(g,"GEAR",p,p+Vector2i.DOWN)
	var piston:=install(g,"PISTON",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var box:=install(g,"CONTAINER",p+Vector2i(2,0),p+Vector2i(2,1))
	if [gear,piston,box].any(func(r):return r.is_empty()):check(false,"push fixtures");result();return
	check(op(g,box,"water_store") and put(g,box,"ECO_WOOD",2),"fund moving container")
	check(stand(g,p+Vector2i(1,1)) and op(g,piston,"configure:2"),"configure push")
	var old:String=box.id
	var remote:=Macro.Ledger.new(w.snapshot(),Macro.Atlas.ANCHOR)
	var moving:Dictionary=remote.resources[old]
	var obstacle:Dictionary=a.duplicate(true);obstacle.cell=w.xy(p+Vector2i(3,0));obstacle.erase("rt_position");obstacle.erase("rt_walk");obstacle.erase("rt_space");obstacle.erase("rt_air");obstacle.attached=""
	remote.animals.erase(a.uid)
	check(B.relocation_clear(remote,moving,p+Vector2i(3,0)),"remote clear mechanical sweep")
	remote.detailed_records[a.uid]=obstacle
	check(not B.relocation_clear(remote,moving,p+Vector2i(3,0)),"remote sweep respects detailed resident")
	check(stand(g,p+Vector2i.DOWN) and op(g,gear,"crank") and w.pos(box.cell)==p+Vector2i(3,0) and not w.resources.has(old),"paid mechanical relocation")
	check(box.building.water==5 and box.building.storage.get("ECO_WOOD")==2,"relocation preserves contents")
	check(craft(g,"CONTAINER"),"paid diagonal load")
	var diagonal:=install(g,"CONTAINER",p+Vector2i(2,1),p+Vector2i(2,2))
	check(not diagonal.is_empty(),"diagonal load placement")
	if not diagonal.is_empty():
		check(stand(g,p+Vector2i(1,1)) and op(g,piston,"configure:6"),"configure original actuator diagonal vector")
		check(stand(g,p+Vector2i.DOWN),"clear load swept volume")
		var original:String=diagonal.id
		check(B.push_resource(w,piston,Vector2i(1,1),1,4.0,1.0,1.0)==0 and diagonal.id==original,"insufficient work cannot move diagonal load")
		check(op(g,gear,"crank") and w.pos(diagonal.cell)==p+Vector2i(3,2) and not w.resources.has(original),"actual diagonal displacement through shared sweep")
		check(clone(w)!=null,"diagonal movement canonical restore")
	p=site(g)
	if p.x<0:check(false,"training site");result();return
	var target:=install(g,"TRAINING_TARGET",p,p+Vector2i.DOWN)
	var P=w.Realtime.Program
	var strike:Dictionary=P.Human.basic(P,"hand")
	check(P.configure(w,a,strike),"configure original physical skill")
	g.native_avatar.push_ui(g)
	var energy:float=a.energy
	check(op(g,target,"practice_skill") and a.skill_research.hits==1 and a.energy<energy,"paid physical contact credits native skill research")
	check(not op(g,target,"practice_skill") and a.skill_research.hits==1,"cooldown rejects spam")
	check(clone(w)!=null,"final canonical restore with target receipt")
	check(P.valid_target_receipt(a,w.events.filter(func(e):return e.kind=="skill_target_contact")[-1].data),"valid target contact witness")
	var fake:Dictionary=w.events.filter(func(e):return e.kind=="skill_target_contact")[-1].data.duplicate(true)
	fake.contact=[0,0]
	check(not P.valid_target_receipt(a,fake),"reject fabricated target contact geometry")
	var uid:String=w.spawn("RATTATA",p+Vector2i(2,0),"MALE",false,[],true)
	check(uid!="","spawn real training teammate")
	if uid!="":
		var b:Dictionary=w.animals[uid]
		T.bind(w,b,T.PLAYER,"POKEBALL",false)
		var skill:Dictionary=P.compile({"carrier":"part_contact","part":"mouth","mix":{"NORMAL":100}})
		check(P.configure(w,b,skill),"same research owner for Pokemon")
		var x:float=maxf(16.5,B.trunk(target).x+w.SpatialMotion.core_volume(b).x+0.5)
		var from:Vector3=w.Motor.point3(w,b)
		var to:=Vector3(p.x*32+x,p.y*32,0)
		check(w.SpatialMotion.permits(w,b,from,to),"real clear contact position")
		b.rt_position=w.Motor.pack(Vector2(to.x,to.y));b.cell=w.xy(Vector2i(roundi(to.x/32),roundi(to.y/32)))
		w.motion_grid.clear();w.motion_index_cache={}
		check(op(g,target,"team_practice_skill") and b.get("skill_research",{}).get("hits",0)==1,"owned Pokemon uses the same paid contact sink")
		check(clone(w)!=null,"team training receipt persists")
	check(craft(g,"TRAINING_TARGET") and craft(g,"WALL"),"paid ranged fixture")
	p=site(g)
	if p.x<0:check(false,"ranged site");result();return
	var ranged_target:=install(g,"TRAINING_TARGET",p,p+Vector2i.DOWN)
	var wall:=install(g,"WALL",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var caster_uid:String=w.spawn("CHARMANDER",p+Vector2i(3,0),"MALE")
	check(not ranged_target.is_empty() and not wall.is_empty() and caster_uid!="","real ranged target and obstruction")
	if caster_uid!="" and not ranged_target.is_empty() and not wall.is_empty():
		var caster:Dictionary=w.animals[caster_uid]
		T.bind(w,caster,T.PLAYER,"POKEBALL",false)
		var recipe:Dictionary=P.compile({"carrier":"ball","mix":{"FIRE":100}})
		check(P.configure(w,caster,recipe),"configure innate fire carrier")
		var before:float=caster.energy
		check(not P.target_practice(w,caster,ranged_target) and caster.energy==before,"solid obstacle blocks training admission")
		check(stand(g,p+Vector2i(1,1)) and op(g,wall,"pack"),"remove real obstacle")
		var hp:int=ranged_target.building.hp
		check(P.target_practice(w,caster,ranged_target) and P.target_cast_active(w,caster_uid) and caster.get("skill_research",{}).get("hits",0)==0 and caster.energy<before and ranged_target.building.hp==hp,"release pays once, no premature damage")
		check(not P.target_practice(w,caster,ranged_target),"reject duplicate release")
		w.advance_realtime(w.Motor.DT)
		check(P.target_cast_active(w,caster_uid) and ranged_target.building.hp==hp,"first actual world step still in flight")
		if DisplayServer.get_name()!="headless":
			g.camera.limit_left=-100000;g.camera.limit_top=-100000;g.camera.limit_right=100000;g.camera.limit_bottom=100000
			g.camera.position_smoothing_enabled=false;g.camera.global_position=g.player.global_position;g.camera.reset_smoothing();g.camera.force_update_scroll()
			for i in range(3):await process_frame
			g.ecology_view.sync_field_views()
			var visible_key:String=""
			for id in w.world_fields:
				if w.world_fields[id].field.get("training_target","")==ranged_target.id:visible_key="world:"+id;break
			check(visible_key!="" and g.ecology_view.field_views.has(visible_key),"visible native carrier sprite")
			var old_light:Color=g.climate_ambient.color
			g.climate_ambient.color=Color.WHITE
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://qa_reports/target_native_flight_dec10.png")
			g.climate_ambient.color=old_light
		var saved=clone(w)
		check(saved!=null,"in-flight canonical restore")
		var cast_id:String=""
		for id in w.world_fields:
			if w.world_fields[id].field.get("training_target","")==ranged_target.id:cast_id=id;break
		if cast_id!="":
			var tampered:Dictionary=w.snapshot()
			tampered.world_fields[cast_id].next+=3
			var validator:=W.new()
			validator.configure_kanto_test_profile(true)
			validator.spatial_motion_enabled=true;validator.size_variation_enabled=true;validator.realtime_combat_enabled=true;validator.continuous_ground_enabled=true;validator.continuous_space_enabled=true
			validator.caves_enabled=true;validator.rodent_family_enabled=true;validator.bird_family_enabled=true;validator.environment_enabled=true
			check(not validator.restore(tampered),"reject forged flight age")
			validator=null;tampered.clear()
		for i in range(60):
			if not P.target_cast_active(w,caster_uid):break
			w.advance_realtime(w.Motor.DT)
		check(not P.target_cast_active(w,caster_uid) and caster.get("skill_research",{}).get("hits",0)==1 and ranged_target.building.hp<hp,"carrier reaches target on later world tick")
		if saved!=null:
			for i in range(60):
				if not P.target_cast_active(saved,caster_uid):break
				saved.advance_realtime(saved.Motor.DT)
			check(saved.animals[caster_uid].skill_research.hits==1 and saved.resources[ranged_target.id].building.hp==ranged_target.building.hp,"restored flight reaches same outcome")
			saved=null
		var receipts:Array=w.events.filter(func(e):return e.kind=="skill_target_contact" and e.uid==caster_uid)
		check(not receipts.is_empty() and P.valid_target_receipt(caster,receipts[-1].data),"carrier geometry receipt")
		check(clone(w)!=null,"ranged practice canonical restore")
		# Keep the same original caster and target; let the actual skill
		# clock expire, then change geometry after the next paid release.
		for i in range(90):
			if P.Stamina.available(caster,recipe.base,0,recipe):break
			w.advance_realtime(w.Motor.DT)
		var hp2:int=ranged_target.building.hp
		var e2:float=caster.energy
		check(P.target_practice(w,caster,ranged_target) and caster.energy<e2,"second paid release")
		w.advance_realtime(w.Motor.DT)
		var barrier:=install(g,"WALL",p+Vector2i.RIGHT,p+Vector2i(1,1))
		check(not barrier.is_empty(),"new obstacle constructed during flight")
		for i in range(60):
			if not P.target_cast_active(w,caster_uid):break
			w.advance_realtime(w.Motor.DT)
		var terminal:Array=w.events.filter(func(e):return e.kind=="skill_target_ended" and e.uid==caster_uid)
		check(not P.target_cast_active(w,caster_uid) and ranged_target.building.hp==hp2 and caster.skill_research.hits==1 and not terminal.is_empty() and terminal[-1].data.reason=="blocked","new obstacle terminates carrier without false mastery")
		check(clone(w)!=null,"blocked paid flight canonical restore")
		check(stand(g,p+Vector2i(1,1)) and op(g,barrier,"pack"),"restore open path")
		for i in range(90):
			if P.Stamina.available(caster,recipe.base,0,recipe):break
			w.advance_realtime(w.Motor.DT)
		var curved:Dictionary=P.compile({"carrier":"ball","mix":{"FIRE":100},"vm":[{"op":"turn","degrees":15},{"op":"wait","ticks":4},{"op":"turn","degrees":-30},{"op":"wait","ticks":4},{"op":"turn","degrees":15}]})
		check(not curved.is_empty() and P.configure(w,caster,curved),"configure ordinary VM composed path")
		var hp3:int=ranged_target.building.hp
		check(P.target_practice(w,caster,ranged_target),"release VM carrier")
		w.advance_realtime(w.Motor.DT)
		var moved_sideways:=false
		for id in w.world_fields:
			var f:Dictionary=w.world_fields[id].field
			if f.get("training_target","")==ranged_target.id:
				moved_sideways=absf(w.WorldFields.visible_state(w.world_fields[id]).point.y-f.center[1])>0.1
		check(moved_sideways,"VM turn changes actual world carrier trajectory")
		for i in range(60):
			if not P.target_cast_active(w,caster_uid):break
			w.advance_realtime(w.Motor.DT)
		check(not P.target_cast_active(w,caster_uid) and caster.skill_research.hits==1 and ranged_target.building.hp<hp3,"composed carrier actual contact trains matching recipe")
		check(clone(w)!=null,"VM trajectory and paid receipt restore")
	check(["mat","training_target","mobile_carrier"].all(func(n):return B.texture(n)!=null),"dedicated original sprites load")
	g.camera.limit_left=-100000;g.camera.limit_top=-100000;g.camera.limit_right=100000;g.camera.limit_bottom=100000
	g.camera.position_smoothing_enabled=false;g.camera.global_position=g.player.global_position;g.camera.reset_smoothing();g.camera.force_update_scroll()
	await capture_day(g,"components_followup_dec10")
	result()
