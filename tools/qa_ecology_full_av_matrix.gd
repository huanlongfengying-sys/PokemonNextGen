extends SceneTree
## GPU coverage of the applicable body/action matrix at normal world scale.
## The production animator is the only presentation owner. Controlled pose
## samples are explicitly separated from paid world receipts.
const A=preload("res://runtime/ecology/ecology_actions.gd")
const P=preload("res://runtime/ecology/ecology_profiles.gd")
const B=preload("res://runtime/ecology/ecology_body.gd")
const RETIRED=["ARTICUNO","ZAPDOS","MOLTRES","MEWTWO","MEW"]
const FOOD=["eat_leaf","eat_seed","rodent_nibble","nectar","drink","feed_chick","eat_meat","eat_waste","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit"]
const CONTEXT=["climb","rock_climb","hover","swim","water_dive","crawl","fly","land","takeoff","race_run","race_fly","chase","play_crawl","play_flight","seek_play","leaf_carry","leaf_push","leaf_toss","leaf_pick","leaf_balance","leaf_pass","leaf_receive","nest_deposit","nest_build","courtship","companion","chat","greet","mirror_bow","mirror_twist","call","answer","listen","play_leaf","hide","game_ready","game_search","game_found","flower_watch","pond_watch","branch_rest","dawn_watch","branch_step","shore_step","obstacle_step","formation_fly","glide","dive","pull_up","hop","roll","splash","play_water","bathe","burrow_dig","rodent_carry","beak_rub","dust_bath","chick_beg","nest_guard","lunge","bite","slash","fatal_hit","gust","silk_cast","hatch","emerge"]
var results:Array=[]
var failures:Array=[]
var w
var anim
var game
var output:String
var sample_layer:Node2D
var reports:Dictionary={}
func _initialize()->void: call_deferred("run")
func spawn_at(id:String,p:Vector2i)->Dictionary:
	var ratio:String=P.FAMILY[id].get("native_gender_ratio","")
	var gender:String="GENDERLESS" if ratio=="Genderless" else "FEMALE" if ratio=="AlwaysFemale" else "MALE"
	var uid:String=w.spawn(id,p,gender)
	if uid=="": return {}
	return w.animals[uid]
func advance(a:Dictionary)->void:
	for step in range(1800):
		if a.has("rt_walk"): w.Motor.advance_walk(w,a)
		elif a.has("rt_space"): w.Motor.advance_space(w,a)
		else: break
func receipt(a:Dictionary,kind:String,serial:int)->Dictionary:
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]
		if e.uid==a.uid and e.kind==kind and int(e.data.get("presentation_serial",0))>serial: return e.duplicate(true)
	return {}
func paid_food(id:String,action:String)->Dictionary:
	# No fabricated paid receipts. The model emits each real debit.
	var profile:Dictionary=P.FAMILY[id]
	var diet:String=profile.diet
	var kind:String="eat_seed" if action=="rodent_nibble" else "meat_eaten" if action=="eat_meat" else "waste_eaten" if action=="eat_waste" else action
	var serial:int=int(w.totals.get("presentation_serial",0))
	var a:Dictionary={}
	if action in ["eat_leaf","eat_seed","rodent_nibble","nectar","drink","absorb_fruit"]:
		var wet:bool=P.aquatic_resident({"species_id":id})
		var resource_kind:String="aquatic" if wet and action=="eat_leaf" else "water" if action=="drink" else "seed" if action in ["eat_seed","rodent_nibble"] else "flower" if action=="nectar" else "tree" if action=="absorb_fruit" else "grass"
		var attempts:=0
		for r in w.resources.values():
			if r.kind!=resource_kind or r.stock<=0: continue
			if action=="absorb_fruit" and int(r.get("environment",{}).get("products",{}).get("fruit",0))<=0: continue
			var sites:Array=[w.pos(r.cell)] if resource_kind in ["grass","aquatic"] else w.banks if resource_kind=="water" else [w.pos(r.cell)+Vector2i.LEFT,w.pos(r.cell)+Vector2i.RIGHT,w.pos(r.cell)+Vector2i.DOWN,w.pos(r.cell)+Vector2i.UP,w.pos(r.cell)]
			if wet and action=="drink": sites=w.water_cells.keys().map(func(k):return Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1))))
			for q in sites:
				if not (w.Entities.liquid_at(w,q) if wet else w.walkable(q)): continue
				a=spawn_at(id,q)
				if a.is_empty(): continue
				attempts+=1
				a.hunger=85.0; a.thirst=85.0
				for j in range(4):
					if action=="drink":
						w.drink(a) if wet else w.drink(a,{"id":r.id,"goal":q})
					elif action=="absorb_fruit": w.SpecialFood.forage(w,a)
					elif wet: w.Entities.More.water_contact(w,a,w.Motor.point3(w,a))
					elif resource_kind=="grass": w.Entities.work(w,a,r,"graze")
					else: w.eat(a,resource_kind,{"id":r.id,"goal":q})
					var e:=receipt(a,kind,serial)
					if not e.is_empty(): return {"actor":a.duplicate(true),"receipt":e}
					advance(a)
				# Detached test actors remain in the isolated formal world.
				if attempts>=12: return {}
	else:
		for x in w.animals.values():
			if x.species_id==id and not x.is_egg and x.alive and not x.has("underground"):
				a=x; break
		if a.is_empty():
			for x in w.animals.values():
				var q:Vector2i=w.pos(x.cell)+Vector2i.RIGHT
				if not (w.Entities.liquid_at(w,q) if P.aquatic_resident({"species_id":id}) else w.walkable(q)): continue
				a=spawn_at(id,q)
				if not a.is_empty(): break
		if a.is_empty(): return {}
		a.hunger=85.0; a.thirst=85.0
		var q:Vector2i=w.pos(a.cell)
		match action:
			"absorb_charge":
				w.Entities.soil_at(w,q); w.AmbientTransport.absorb(w,{"kind":"ground_charge","energy":64,"cell":a.cell}); w.SpecialFood.forage(w,a)
			"absorb_gas","eat_waste":
				var soil:Dictionary=w.Entities.soil_at(w,q)
				if not soil.is_empty():
					# Controlled finite input, accounted in the existing ledger.
					soil.waste_units=int(soil.get("waste_units",0))+4000
					w.totals.residue_generated=int(w.totals.get("residue_generated",0))+4000
					if action=="eat_waste": w.Waste.forage(w,a)
					else: w.SpecialFood.forage(w,a)
			"absorb_root_light":
				var old:int=w.minute; w.minute=480; w.SpecialFood.forage(w,a); w.minute=old
			"absorb_life_energy":
				for d in w.DIRS:
					if not w.walkable(q+d): continue
					var other:=spawn_at("CATERPIE",q+d)
					if other.is_empty(): continue
					other.activity="sleep"; other.energy=80.0
					w.SpecialFood.forage(w,a); break
			"eat_meat":
				for d in w.DIRS:
					var wet:bool=P.aquatic_resident(a)
					if not (w.Entities.liquid_at(w,q+d) if wet else w.walkable(q+d)): continue
					var prey:=spawn_at("MAGIKARP" if wet else "CATERPIE",q+d)
					if prey.is_empty(): continue
					w.die(prey,"isolated_carrion_fixture"); w.Meat.eat_ground(w,a,prey); break
		var e:=receipt(a,kind,serial)
		if not e.is_empty(): return {"actor":a.duplicate(true),"receipt":e}
	return {}
func make_actor(id:String,action:String)->Dictionary:
	var fixture:Dictionary=paid_food(id,action) if action in FOOD else {}
	var carrier:Dictionary={}
	if action=="rodent_carry":
		for r in w.resources.values():
			if r.kind!="seed" or r.stock<=0: continue
			for q in [w.pos(r.cell)+Vector2i.LEFT,w.pos(r.cell)+Vector2i.RIGHT,w.pos(r.cell)+Vector2i.DOWN]:
				if not w.walkable(q): continue
				var candidate:=spawn_at(id,q)
				if candidate.is_empty(): continue
				for i in range(4):
					w.Caves.collect_supply(w,candidate,{"id":r.id,"goal":q}); advance(candidate)
					if candidate.has("cave_food"): break
				if not candidate.has("cave_food"): continue
				for d in w.DIRS:
					if w.walkable(q+d):
						w.approach(candidate,{"id":"","goal":q+d},"crawl")
						if candidate.has("rt_walk"): carrier=candidate; break
				if not carrier.is_empty(): break
			if not carrier.is_empty(): break
		if not carrier.is_empty(): fixture={"actor":carrier}
	var a:Dictionary=fixture.get("actor",{}).duplicate(true)
	if a.is_empty():
		for other in w.animals.values():
			if other.species_id==id: a=other.duplicate(true); break
	if a.is_empty():
		a=w.animals.values()[0].duplicate(true); a.species_id=id
	# The fixture is detached from all world ledgers, not an extra individual.
	for key in ["rt_walk","rt_air","rt_space","rt_position","underground","bird_carry","meat_carry","cave_food","material_carry","battle_transform","body_shape","last_hit_minute","battle_action_minute","containment","space_airborne","size_value"]:
		a.erase(key)
	a.attached=""; a.uid="av:"+id+":"+action
	if fixture.is_empty(): a.direction=6
	a.activity=action; a.is_egg=action=="egg"; a.alive=action not in ["dead","corpse"]; a.hp=0 if action=="knockdown" else maxi(1,int(a.hp)); a.energy=20.0 if action=="tired" else 90.0; a.stage_age=1300 if action=="egg" else 0
	if not carrier.is_empty(): a.cave_food=carrier.cave_food.duplicate(true)
	return {"actor":a,"receipt":fixture.get("receipt",{}),"carrier":carrier}
func draw_case(id:String,action:String,slot:int)->Dictionary:
	var row:=make_actor(id,action)
	var a:Dictionary=row.actor
	var n:Node2D=anim.make(a)
	sample_layer.add_child(n)
	var center:=Vector2(160+(slot%3)*320,130+(slot/3)*190)
	n.position=center
	n.set_meta("gait_preview",true)
	n.set_meta("corpse_settled",action=="corpse")
	if not row.receipt.is_empty():
		n.set_meta("food_receipt",row.receipt)
		n.set_meta("food_age",0.0)
		var anchor:=Vector2(15,-7)
		if row.receipt.data.has("contact"):
			var stand:Vector2=w.Motor.unpack(row.receipt.data.stand) if row.receipt.data.has("stand") else w.Motor.point(row.actor)
			anchor=w.Motor.unpack(row.receipt.data.contact)-stand-Vector2(16,32)
		n.set_meta("food_anchor",center+anchor)
		if action=="drink": n.set_meta("water_anchor",center+anchor)
	var data:Dictionary={"action":action,"species":id,"body":P.FAMILY[id].body,"slot":slot,"paid_receipt":not row.receipt.is_empty(),"context_required":action in CONTEXT or action in FOOD,"sound_expected":anim.action_sound_key(a,action,row.receipt),"signatures":{},"visible_pixels":{},"phases":{},"sound_triggered":false,"contact_seen":false}
	return {"node":n,"actor":a,"data":data,"carrier":row.carrier,"origin":w.Motor.point(row.carrier) if not row.carrier.is_empty() else Vector2.ZERO,"center":center}
func run()->void:
	if DisplayServer.get_name()=="headless": print("GPU_REQUIRED"); quit(1); return
	output=OS.get_environment("KANTO_CAPTURE_DIR")
	if output=="": quit(1); return
	game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.input_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	w=game.ecology
	if w==null or not w.initialized: quit(1); return
	game.set_process(false); game.hide(); game.world_ui.hide(); game.ecology_view.hud_canvas.hide(); game.camera.enabled=false
	anim=game.ecology_view.animator
	var layer:=CanvasLayer.new(); layer.layer=50; root.add_child(layer)
	var bg:=ColorRect.new(); bg.color=Color("6d8961"); bg.size=Vector2(960,640); layer.add_child(bg)
	sample_layer=Node2D.new(); layer.add_child(sample_layer)
	sample_layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var matrix:Dictionary={}
	var excluded:Array=[]
	for action in A.action_ids():
		matrix[action]={}
		for id in P.FAMILY:
			if id in RETIRED or not A.applicable(id,action): continue
			var body:String=P.FAMILY[id].body
			if not matrix[action].has(body): matrix[action][body]=[]
			matrix[action][body].append(id)
		for body in B.TEMPLATES:
			if not matrix[action].has(body): excluded.append({"body":body,"action":action,"reason":"no active profile meets declared action capability"})
	var done:=0
	var actions:=0
	var pairs:=0
	for action in matrix:
		pairs+=matrix[action].size()
	print("AV_MATRIX_BEGIN actions=",matrix.size()," applicable_pairs=",pairs," excluded=",excluded.size())
	for action in matrix:
		var items:Array=[]
		for body in matrix[action]:
			var ids:Array=matrix[action][body]
			items.append(draw_case(ids[0],action,items.size()))
		if items.is_empty():
			failures.append("no active body for "+action); continue
		var duration:float=A.clip_for(action)[0]
		var sheet:=Image.create_empty(960,640*7,false,Image.FORMAT_RGBA8)
		for i in range(7):
			for row in items:
				anim.audio_last.clear()
				var n:Node2D=row.node
				if not row.carrier.is_empty():
					for step in range(4): w.Motor.advance_walk(w,row.carrier)
					n.position=row.center+w.Motor.point(row.carrier)-row.origin
					n.set_meta("gait_preview",false)
				anim.update(n,row.actor,duration/7.0,1.0,true)
			await process_frame; await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			if im.get_size()!=Vector2i(960,640): im.resize(960,640,Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(im,Rect2i(0,0,960,640),Vector2i(0,i*640))
			for row in items:
				var n:Node2D=row.node
				var d:Dictionary=row.data
				var sprite:Sprite2D=n.get_node("Sprite")
				var region:=Rect2i(int(row.center.x)-80,int(row.center.y)-100,160,135)
				var crop:=im.get_region(region)
				d.visible_pixels[hash(crop.get_data())]=true
				d.signatures[str(sprite.frame_coords)+str(sprite.position)+str(sprite.scale)+str(sprite.rotation)+str(sprite.material.get_shader_parameter("head_pitch"))]=true
				d.phases[n.get_meta("phase","")]=true
				d.sound_triggered=d.sound_triggered or n.get_meta("sound_action","")==action
				d.contact_seen=d.contact_seen or n.get_node("FoodLeaf").visible or n.get_node("MouthContact").visible or n.get_node("CareContact").visible or (d.action=="drink" and n.get_node("Ripple").visible)
		var path:=output+"/%03d_%s.png"%[actions,action]
		if sheet.save_png(path)!=OK: failures.append("capture "+action)
		for row in items:
			var d:Dictionary=row.data; var n:Node2D=row.node
			d.actual=n.get_meta("activity",""); d.gpu_signatures=d.visible_pixels.size(); d.pose_signatures=d.signatures.size(); d.phase_names=d.phases.keys()
			d.erase("visible_pixels"); d.erase("signatures"); d.erase("phases")
			d.file=path; d.applicable_species=matrix[action][d.body]
			d.scope="paid_fixture" if d.paid_receipt else "detached_pose"
			if d.actual!=action and not (action=="dead" and d.actual=="corpse"): failures.append(d.body+"/"+action+" route:"+d.actual)
			if d.gpu_signatures<2 and action not in ["corpse","egg","pupa_rest","pupa"]: failures.append(d.body+"/"+action+" static GPU")
			if d.paid_receipt and not d.contact_seen: failures.append(d.body+"/"+action+" missing contact")
			results.append(d)
			n.free()
			done+=1
		actions+=1
		if actions%8==0: print("AV_PROGRESS actions=",actions," pairs=",done," failures=",failures.size())
	var file:=FileAccess.open(output+"/index.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"actions":matrix.size(),"applicable_pairs":pairs,"rendered_pairs":done,"results":results,"excluded":excluded,"failures":failures},"\t")); file.close()
	print("AV_MATRIX_RESULT actions=",actions," pairs=",done,"/",pairs," failures=",failures)
	root.remove_child(game); game.free(); layer.free()
	quit(0 if failures.is_empty() and done==pairs else 1)
