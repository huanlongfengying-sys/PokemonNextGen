extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Release=preload("res://runtime/ecology_release.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func fixture()->Model:
	var w:=Model.new(); w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	return w
func clone(w:Model)->Model:
	var c:=Model.new(); c.spatial_motion_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func location(w:Model,a:Dictionary)->Vector3:
	return Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
func add(w:Model,species:String,p:Vector2i)->Dictionary:
	var uid:=w.spawn(species,p,"FEMALE",false,[],true)
	if uid=="": return {}
	var a:Dictionary=w.animals[uid]; a.size_value=0.5; a.hunger=0; a.thirst=0; a.energy=98; a.hp=Vitals.maximum(a); a.hp_residual=0.0; a.nature="JOLLY"; a.iv.SPEED=31; a.ev.SPEED=252; a.activity="rest"
	return a
func finish(w:Model,a:Dictionary)->bool:
	var prev:=location(w,a); var count:=0; var legal:=true
	while a.has("rt_space") and count<4000:
		Motor.advance_space(w,a); count+=1
		var p:=location(w,a)
		if p.distance_to(prev)>Motor.TEST_MAX_PX*Motor.DT+0.01 or Space.collision_count(w,a,p,true)>0: legal=false
		prev=p
	print("SPACE_TRAVEL steps=",count," point=",prev," pending=",a.has("rt_space")," legal=",legal)
	return not a.has("rt_space") and legal

func food_case(species:String,kind:String,q:float=0.5)->void:
	var w:=fixture(); var a:Dictionary={}; var r:Dictionary={}; var site:Dictionary={}
	for resource in w.resources.values():
		if resource.kind!=kind: continue
		for y in range(-1,2):
			for x in range(-1,2):
				var cell:=w.pos(resource.cell)+Vector2i(x,y)
				if not w.walkable(cell): continue
				var probe:Dictionary={"uid":"probe","species_id":species,"is_egg":false,"size_value":q,"attached":""}
				var candidate:=Motor.Contact.food_site(w,probe,resource,cell)
				if candidate.is_empty(): continue
				if not Space.landing_clear(w,probe,cell) or not Motor.clear(w,probe,Vector2(cell)*32.0,candidate.stand): continue
				a=add(w,species,cell)
				if a.is_empty(): continue
				a.size_value=q
				r=resource; site=candidate; break
			if not a.is_empty(): break
		if not a.is_empty(): break
	check(not a.is_empty(),species+" %.1f has a real food-contact site"%q)
	if a.is_empty(): return
	for other in w.resources.values():
		if other.kind==kind and other.id!=r.id: other.stock=0
	var stock:int=r.stock; a.hunger=55
	w.eat(a,kind)
	check(r.stock==stock or (Motor.point(a).distance_to(site.stand)<0.01 and a.hunger<55),species+" no food debit before contact")
	for i in range(20):
		if r.stock<stock: break
		if a.has("rt_space"):
			var snap:=w.snapshot(); var c:=clone(w)
			check(c!=null and norm(c.snapshot())==norm(snap),species+" contact journey restores")
			finish(w,a)
		elif a.has("rt_walk"):
			for j in range(500):
				Motor.advance_walk(w,a)
				if not a.has("rt_walk"): break
		w.minute+=5; w.eat(a,kind)
		if r.stock<stock: break
	check(r.stock<stock and a.hunger<55 and Motor.point(a).distance_to(site.stand)<0.02,species+" %.1f consumes only at measured mouth position"%q)
func knock_case()->void:
	var w:=fixture(); var a:=add(w,"BUTTERFREE",Vector2i(6,29))
	check(not a.is_empty(),"KO fixture")
	if a.is_empty(): return
	var cell:=w.pos(a.cell)
	Space.step(w,a,cell,cell,"fly",true,0)
	if not a.has("rt_space"): check(false,"KO takeoff"); return
	for i in range(200):
		Motor.advance_space(w,a)
		if location(w,a).z>=10: break
	var before:=location(w,a)
	a.hp=0
	Motor.knockout_air(w,a)
	check(a.has("rt_air") and location(w,a).distance_to(before)<0.001,"midair knockout preserves actual position")
	check(clone(w)!=null,"midair knockout snapshot")
	var prev:=location(w,a); var legal:=true
	for i in range(2000):
		Motor.recover_air(w,a)
		var now:=location(w,a)
		if now.distance_to(prev)>1.51: legal=false
		prev=now
		if not a.has("rt_air"): break
	check(not a.has("rt_air") and location(w,a).z==0 and a.hp==0 and legal,"unconscious butterfly descends continuously")
func race_case()->void:
	var w:=fixture(); w.minute=420
	var a:=add(w,"CATERPIE",Vector2i(10,30)); var b:=add(w,"CATERPIE",Vector2i(10,32))
	if a.is_empty() or b.is_empty(): check(false,"race fixtures"); return
	a.entertainment=20; b.entertainment=20
	check(w.Leisure.start(w,a,"race"),"real race session starts")
	if a.leisure_id=="": return
	var s:Dictionary=w.activities[a.leisure_id]
	check(w.Leisure.join(w,s,b,"performer",b.cell.duplicate()),"second runner joins")
	if b.leisure_id=="": return
	var games=w.Leisure.Games
	check(games.configure(w,s),"legal race lanes configured")
	if not s.has("game"): return
	var last:Dictionary={a.uid:location(w,a),b.uid:location(w,b)}
	var physical:=true; var saved:=false; var complete:=false
	for tick in range(40):
		var result:String=games.tick(w,s)
		if result=="complete": complete=true; break
		if result=="cancel": break
		for i in range(480):
			for p in [a,b]:
				if p.has("rt_walk"): Motor.advance_walk(w,p)
				elif p.has("rt_space"): Motor.advance_space(w,p)
				var now:=location(w,p)
				if now.distance_to(last[p.uid])>Motor.TEST_MAX_PX*Motor.DT+0.01: physical=false
				last[p.uid]=now
			w.rt_subtick+=1
			if not saved and s.game.phase=="race" and a.has("rt_walk"):
				saved=true; check(clone(w)!=null,"race moving snapshot restores")
		w.rt_subtick=0; w.minute+=5
	check(physical,"race uses bounded physical displacement")
	check(complete and s.game.lanes[a.uid].has("finish_tick") and s.game.lanes[b.uid].has("finish_tick"),"both runners finish using motor time")
func run()->void:
	food_case("BUTTERFREE","flower"); food_case("PIDGEY","seed"); knock_case(); race_case()
	print("UNIFIED_MOTION_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
