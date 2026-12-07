extends Node2D
const Caves=preload("res://runtime/ecology/ecology_caves.gd")
const Art=preload("res://runtime/ecology/ecology_cave_art.gd")
const Animator=preload("res://runtime/presentation/ecology_readable_animator.gd")
var world:RefCounted
var cave_id:String=""
var actor_layer:Node2D
var animator:=Animator.new()
var actors:Dictionary={}
var tiles_version:int=-1
var cache_views:Array[Sprite2D]=[]
var material_views:Dictionary={}
var meat_views:Dictionary={}
var coherent_views:Dictionary={}
const CoherentView=preload("res://runtime/ecology/ecology_skill_coherent_view.gd")
const MeatView=preload("res://runtime/ecology/ecology_meat_view.gd")
var rendered_hit_serial:=0
var rendered_presentation_serial:=0
func configure(w,id:String)->bool:
	if not w.caves.has(id) or Art.load_atlas()==null: return false
	world=w; cave_id=id
	rendered_hit_serial=int(w.totals.get("hit_serial",0))
	rendered_presentation_serial=int(w.totals.get("presentation_serial",0))
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	actor_layer=Node2D.new(); actor_layer.y_sort_enabled=true; add_child(actor_layer)
	queue_redraw()
	return true
func _draw()->void:
	if world==null or not world.caves.has(cave_id): return
	var c:Dictionary=world.caves[cave_id]; var atlas:=Art.load_atlas()
	if atlas==null: return
	var size:=Caves.pos(c.size)
	draw_rect(Rect2(Vector2.ZERO,Vector2(size)*32.0),Color("161510"))
	for y in range(size.y):
		for x in range(size.x):
			var p:=Vector2i(x,y); var t:=Caves.tile(c,p)
			var dst:=Rect2(Vector2(p)*32.0,Vector2(32,32))
			if not t.is_empty():
				# Original FA_Caves plain floor and occasional native pebble
				# variants; stable per coordinate, never flicker on redraw.
				var variation:=posmod(hash(c.id+":"+Caves.key(p)),19)
				var floor_rect:=Rect2(32,512,32,32)
				if c.kind=="mountain":
					if variation==0: floor_rect=Rect2(0,576,32,32)
					elif variation==1: floor_rect=Rect2(32,704,32,32)
				else:
					floor_rect=Rect2(128+32*(variation%4),864+32*(variation%2),32,32)
				draw_texture_rect_region(atlas,dst,floor_rect)
				continue
			var left:=not Caves.tile(c,p+Vector2i.LEFT).is_empty()
			var right:=not Caves.tile(c,p+Vector2i.RIGHT).is_empty()
			var up:=not Caves.tile(c,p+Vector2i.UP).is_empty()
			var down:=not Caves.tile(c,p+Vector2i.DOWN).is_empty()
			if left or right or up or down:
				var rock:=Rect2(32,544,32,32)
				if up or down:
					if left and not right: rock=Rect2(64,544,32,32)
					elif right and not left: rock=Rect2(0,544,32,32)
				elif left and not right: rock=Rect2(64,512,32,32)
				elif right and not left: rock=Rect2(0,512,32,32)
				draw_texture_rect_region(atlas,dst,rock,Color.WHITE if c.kind=="mountain" else Color(0.78,0.77,0.63))
	for e in c.portals:
		var dst:=Rect2(Vector2(Caves.pos(e.inside))*32.0,Vector2(32,32))
		draw_texture_rect_region(atlas,dst,Rect2(128,576,32,32),Color.WHITE if e.open else Color(0.4,0.4,0.4))
func sync(delta:float)->void:
	if world==null or not world.caves.has(cave_id): return
	var c:Dictionary=world.caves[cave_id]
	var version:=hash([c.tiles,c.portals])
	if tiles_version!=version: tiles_version=version; queue_redraw()
	for uid in actors.keys():
		var a:Dictionary=world.animals.get(uid,{})
		if a.get("underground",{}).get("cave","")!=cave_id or (not a.get("alive",false) and int(a.get("corpse_until",-1))<=world.minute):
			actors[uid].queue_free(); actors.erase(uid)
	for a in world.animals.values():
		if a.get("underground",{}).get("cave","")!=cave_id or (not a.alive and int(a.get("corpse_until",-1))<=world.minute): continue
		if not actors.has(a.uid):
			var node:=animator.make(a); actor_layer.add_child(node); actors[a.uid]=node
		var node:Node2D=actors[a.uid]
		var old:=node.position
		node.position=Caves.render_point(a); node.set_meta("physical_height",0.0); node.set_meta("target_position",node.position)
		var session:Dictionary=world.duels.get(world.duel_of(a.uid),{})
		var motor:Dictionary=session.get("rt",{}).get("motors",{}).get(a.uid,{})
		node.set_meta("rt_phase",motor.get("phase",""))
		node.set_meta("rt_program",motor.get("attack",{}).get("program",{}))
		var charge:Dictionary={}
		if motor.get("phase")=="windup":
			charge=world.Realtime.Program.selected(world,session,a)
			if charge.is_empty(): charge=world.Realtime.Program.native_recipe(world,"TACKLE")
		node.set_meta("rt_charge_program",charge)
		node.set_meta("rt_heading",world.Motor.unpack(motor.get("heading",[1.0,0.0])))
		node.set_meta("rt_release",session.get("id","")+":"+str(motor.attack.id) if motor.get("attack",{}).has("id") else "")
		var recipe:Dictionary=motor.get("attack",{}).get("program",{})
		var offsets:Array=[]
		node.set_meta("rt_carrier_recipes",[])
		if motor.get("phase")=="dash" and not recipe.get("coalesce",false) and world.Realtime.Program.ranged(str(recipe.get("base",""))):
			if recipe.carrier=="compound":
				var shapes:Array=[]; var headings:Array=[]; var recipes:Array=[]
				for st in world.Realtime.Compound.visuals(a,motor,false,world):
					offsets.append(st.point-world.Motor.point(a)); shapes.append(st.shape); headings.append(st.heading); recipes.append(st.recipe)
				node.set_meta("rt_carrier_shapes",shapes); node.set_meta("rt_carrier_headings",headings); node.set_meta("rt_carrier_recipes",recipes)
			else:
				for point in world.Realtime.Carrier.visual_points(motor,world): offsets.append(point-world.Motor.point(a))
		node.set_meta("rt_carrier_offsets",offsets)
		if not offsets.is_empty(): node.set_meta("rt_carrier_offset",offsets[0])
		elif node.has_meta("rt_carrier_offset"): node.remove_meta("rt_carrier_offset")
		if motor.get("phase")=="dash" and world.Realtime.Program.melee(str(recipe.get("base",""))):
			var age:int=int(motor.age)
			if world.Realtime.Combo.count(recipe.base)>0: age=mini(world.Realtime.BodySkill.ACTIVE,world.Realtime.Combo.local_age(age))
			var origin:Vector2=world.Motor.point(a)
			node.set_meta("rt_body_offset",Vector2(world.Realtime.BodySkill.program_state(a,recipe,origin,world.Motor.unpack(motor.heading),age,motor.attack.get("body_trace",{})).point)-origin)
		elif node.has_meta("rt_body_offset"): node.remove_meta("rt_body_offset")
		var tick:int=int(session.get("rt",{}).get("ticks",0))
		var buff:Dictionary=motor.get("body_boost",{})
		node.set_meta("rt_net_bound",int(motor.get("net_until",0))>tick)
		node.set_meta("rt_boost_program",{"base":buff.move,"carrier":"self_boost","mix":buff.mix} if not buff.is_empty() and int(buff.until)>tick else {})
		node.set_meta("rt_age",int(motor.get("age",0)))
		node.set_meta("rt_stun",int(motor.get("stun",0)))
		node.set_meta("rt_travel",node.position-old)
		node.set_meta("physical_motion",true)
		animator.change(node,a,false,true)
	for receipt in world.events:
		var serial:int=int(receipt.data.get("presentation_serial",0))
		if serial<=rendered_presentation_serial: continue
		rendered_presentation_serial=serial
		if receipt.minute!=world.minute or receipt.data.get("cave","")!=cave_id or not actors.has(receipt.uid): continue
		if receipt.kind not in ["meat_eaten","eat_seed","drink","feed_chick"]: continue
		var node:Node2D=actors[receipt.uid]
		node.set_meta("food_receipt",receipt)
		node.set_meta("food_age",0.0)
	# Recompute the mouth target from the two real cave bodies each frame.
	# A paid delivery only remains visible while both still occupy adjacent
	# stationary cells in this cave; movement cannot leave a hanging tether.
	for uid in actors:
		var node:Node2D=actors[uid]
		if node.has_meta("care_anchor"): node.remove_meta("care_anchor")
		if node.has_meta("care_range"): node.remove_meta("care_range")
		if not node.has_meta("food_receipt"): continue
		var receipt:Dictionary=node.get_meta("food_receipt")
		if receipt.kind!="feed_chick" or str(receipt.data.get("cave",""))!=cave_id or float(node.get_meta("food_age",0.0))>=0.85: continue
		var child_id:String=str(receipt.data.get("child",""))
		if not actors.has(child_id) or not world.animals.has(child_id): continue
		var adult:Dictionary=world.animals[uid]
		var child:Dictionary=world.animals[child_id]
		var from:Dictionary=adult.get("underground",{})
		var to:Dictionary=child.get("underground",{})
		if from.get("cave","")!=cave_id or to.get("cave","")!=cave_id or from.has("motion") or to.has("motion"): continue
		if Caves.pos(from.cell).distance_to(Caves.pos(to.cell))!=1.0: continue
		var child_node:Node2D=actors[child_id]
		var child_sprite:Sprite2D=child_node.get_node("Sprite")
		node.set_meta("care_anchor",child_node.to_global(animator.body.anchor(child_sprite,child,"mouth")))
		node.set_meta("care_range",42.0)
	var wanted:Dictionary={}
	for group in world.Realtime.EntityRuntime.Dynamic.current_groups(world):
		if group[0].region=="cave:"+cave_id: CoherentView.sync_group(world,actor_layer,coherent_views,wanted,animator,group)
	for key in coherent_views.keys():
		if not wanted.has(key): coherent_views[key].queue_free(); coherent_views.erase(key)
	MeatView.sync(world,actor_layer,meat_views,animator,cave_id,Rect2i(Vector2i.ZERO,Vector2i(1000,1000)))
	for uid in actors:
		animator.update(actors[uid],world.animals[uid],delta,1.0,true)
	for receipt in world.events:
		if receipt.kind!="hit" or int(receipt.data.get("serial",0))<=rendered_hit_serial: continue
		rendered_hit_serial=int(receipt.data.serial)
		if receipt.data.get("rt",{}).get("cave","")!=cave_id or not actors.has(receipt.uid): continue
		var source:Vector2=world.Motor.unpack(receipt.data.rt.source)+Vector2(16,32)
		var move:String=str(receipt.data.get("move","TACKLE"))
		var program:Dictionary=receipt.data.get("program",{})
		if program.is_empty(): program=world.Realtime.Program.native_recipe(world,move)
		program=animator.BattleVFX.Semantics.receipt_program(program,receipt.data.rt)
		animator.damage_feedback(actors[receipt.uid],world.animals[receipt.uid],to_global(source),int(receipt.data.amount),bool(receipt.data.fatal),move,program)
	# Actual cached food batches get a visible original seed icon, never
	# decorative stock before anything has been deposited.
	while cache_views.size()>c.cache.size(): cache_views.pop_back().queue_free()
	var sites:Array=[]
	for k in c.tiles:
		if c.tiles[k].room=="storage": sites.append(Caves.point(k))
	sites.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	sync_materials(c,sites)
	if sites.is_empty(): return
	while cache_views.size()<c.cache.size():
		var i:=cache_views.size(); var s:=Sprite2D.new(); s.texture=animator.texture("seed_food"); s.scale=Vector2.ONE*0.25
		s.position=Vector2(sites[i%sites.size()])*32.0+Vector2(16+(i/sites.size())*3,24)
		actor_layer.add_child(s); cache_views.append(s)
func sync_materials(c:Dictionary,sites:Array)->void:
	var wanted:Dictionary={}
	var textures:Dictionary={"branch":"env_branch","wood":"env_wood","stone":"env3_rock"}
	var i:=0
	if not sites.is_empty():
		for kind in textures:
			for n in range(int(c.get("materials",{}).get(kind,0))):
				var id:String=str(kind)+":"+str(n)
				wanted[id]=true
				if not material_views.has(id):
					var s:=Sprite2D.new(); s.texture=animator.texture(textures[kind]); s.z_index=1
					if s.texture!=null: s.scale=Vector2.ONE*(14.0/maxf(s.texture.get_width(),s.texture.get_height()))
					actor_layer.add_child(s); material_views[id]=s
				var v:Sprite2D=material_views[id]
				var offset:=i/sites.size()
				v.position=Vector2(sites[i%sites.size()])*32.0+Vector2(6+int(offset)%4*6,6+int(offset)/4*6)
				i+=1
	for id in material_views.keys():
		if not wanted.has(id): material_views[id].queue_free(); material_views.erase(id)
func describe(at:Vector2i)->String:
	var meat_info:String=MeatView.describe_at(world,cave_id,at,1)
	if meat_info!="": return meat_info
	var c:Dictionary=world.caves[cave_id]; var t:=Caves.tile(c,at)
	var name:String={"passage":"通道","hall":"入口大厅","chamber":"洞室","alcove":"岩壁凹室","rest":"休息室","nursery":"育幼室","storage":"储藏室"}.get(t.get("room",""),"岩壁")
	var occupants:=0
	for a in world.animals.values():
		if a.alive and a.get("underground",{}).get("cave","")==cave_id: occupants+=1
	return "%s · 宽度 %dpx · 洞内精灵 %d · 储粮 %d"%[name,t.get("width",0),occupants,c.cache.size()]
