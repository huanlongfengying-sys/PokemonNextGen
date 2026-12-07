extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const M=preload("res://runtime/ecology/ecology_meat.gd")
const View=preload("res://runtime/ecology/ecology_cave_view.gd")
const MeatView=preload("res://runtime/ecology/ecology_meat_view.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func fixture()->W:
	var w:=W.new(); w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.environment_enabled=true
	w.setup(20261204)
	w.animals.clear(); w.tribes.clear(); w.activities.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	return w
func clone(w:W)->W:
	var n:=W.new(); n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true; n.environment_enabled=true
	var raw:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var restored:=n.restore(raw)
	print("DIAG restore=",restored," meatvalid=",M.valid(w,raw.animals,raw.totals,raw.caves,int(raw.minute))," cavevalid=",C.valid_world(w,raw.caves,raw.animals,raw.resources,raw.water_cells,int(raw.minute),int(raw.next_cave),raw.totals))
	if restored:
		var cur:=n.snapshot()
		for key in raw:
			if norm(raw[key])!=norm(cur.get(key)): print("DIFF ",key)
	else:
		var old:=raw.duplicate(true)
		for a in old.animals.values(): a.erase("meat"); a.erase("meat_carry")
		for k in ["meat_generated_g","meat_eaten_g","meat_spoiled_g","meat_fertility_added"]: old.totals.erase(k)
		print("DIAG without new fields=",n.restore(old))
	return n if restored else null
func norm(v:Variant)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func spawn(w:W,species:String,p:Vector2i,q:float=0.5)->Dictionary:
	var id:=w.spawn(species,p,"FEMALE",false,[],true)
	if id=="": return {}
	var a:Dictionary=w.animals[id]; a.size_value=q; a.hunger=20.0; a.energy=90.0; a.thirst=20.0; a.wound=0.0; a.activity="rest"
	return a
func open_pair(w:W)->Array:
	for y in range(3,45):
		for x in range(3,60):
			var a:=Vector2i(x,y); var b:=a+Vector2i.RIGHT
			if w.walkable(a) and w.walkable(b) and w.resource_at(a)=="" and w.resource_at(b)=="" and w.Habitat.sight_clear(w,Vector3(a.x*32,a.y*32,0),Vector3(b.x*32,b.y*32,0)): return [a,b]
	return []
func move_to(w:W,a:Dictionary,p:Vector2i)->bool:
	for i in range(100):
		if C.pos(a.underground.cell)==p and not a.underground.has("motion"): return true
		C.request_move(w,a,p)
		for f in range(120): C.advance(w,a)
	return false
func mass_test()->void:
	var w:=fixture(); print("BASE ",clone(w)!=null); var pair:=open_pair(w)
	check(pair.size()==2,"actual open surface pair")
	if pair.is_empty(): return
	var a:=spawn(w,"CATERPIE",pair[0]); var b:=spawn(w,"PIDGEY",pair[1])
	if a.is_empty() or b.is_empty(): check(false,"native actors spawn"); return
	var expected:=M.yield_g(w,a)
	var before:int=a.hp
	check(w.hit(b,a,before,false) and a.alive and a.hp==0 and not a.has("meat"),"real battle KO creates no meat")
	w.die(a,"predation",b.uid)
	check(not a.alive and a.has("meat") and a.meat.initial_g==expected and a.meat.nutrition_per_kg==120,"same death path yields exact native weight and tissue ratio")
	var initial:int=a.meat.initial_g; var serial:int=w.totals.meat_generated_g
	w.die(a); M.generate(w,a)
	check(w.totals.meat_generated_g==serial and a.meat.initial_g==initial,"repeat death cannot duplicate meat")
	check(M.description(w,a,a.meat.lots[0]).contains("绿毛虫肉") and M.description(w,a,a.meat.lots[0]).contains(a.uid),"dynamic Chinese name and individual origin")
	b.hunger=25.0
	var full:float=b.hunger; var exp:int=b.exp
	check(M.eat_ground(w,b,a) and b.hunger<full and b.exp>exp and a.meat.eaten_g>0 and a.meat.eaten_g<initial,"actual partial meat meal credits hunger and native experience")
	var eaten:int=a.meat.eaten_g
	check(not M.eat_ground(w,b,a) and a.meat.eaten_g==eaten,"sated consumer cannot manufacture second meal")
	b.hunger=40.0; b.cell=[60,46]
	check(not M.eat_ground(w,b,a) and a.meat.eaten_g==eaten,"remote food debit denied")
	var n:=clone(w)
	check(n!=null and norm(n.snapshot())==norm(w.snapshot()),"full dynamic meat save JSON roundtrip")
	if n!=null:
		var bad:=w.snapshot(); bad.animals[a.uid].meat.lots[0].g+=1
		var baseline:=norm(n.snapshot())
		check(not n.restore(bad) and norm(n.snapshot())==baseline,"mass forgery rejected transactionally")
		bad=w.snapshot(); bad.animals[a.uid].meat.nutrition_per_kg=999
		check(not n.restore(bad),"forged nutrient density rejected")
	var p:Vector2i=pair[0]
	var small:=spawn(w,"CATERPIE",p,0.0); var large:=spawn(w,"CATERPIE",p,1.0)
	if not small.is_empty() and not large.is_empty():
		var s:=M.yield_g(w,small); var l:=M.yield_g(w,large)
		check(l>s*10,"actual inherited body mass changes yield")
		large.hunger=100.0; large.wound=80.0
		check(M.yield_g(w,large)<l and M.density(large)<120,"deprivation and tissue injury reduce yield and nutrition")
	else: check(false,"size fixture")
	for species in ["METAPOD","BUTTERFREE","PIDGEOTTO","PIDGEOT","RATTATA","RATICATE"]:
		var specimen:=spawn(w,species,p)
		if specimen.is_empty(): check(false,species+" fixture"); continue
		var predicted:=M.yield_g(w,specimen)
		w.die(specimen,"age")
		check(specimen.has("meat") and specimen.meat.initial_g==predicted and M.description(w,specimen,specimen.meat.lots[0]).contains(M.NAMES[species]+"肉"),species+" same material system, dynamic species name")
	w.minute=int(a.meat.created)+M.LIFE_MINUTES
	M.decay(w)
	check(a.meat.lots.is_empty() and int(a.meat.eaten_g)+int(a.meat.spoiled_g)==initial,"expiry consumes only actual remaining grams")
	check(M.valid(w,w.animals,w.totals,w.caves,w.minute),"all source ledgers conserve after decay")
func storage_test()->void:
	var w:=fixture(); var c:Dictionary=w.caves["burrow:0001"]
	var mouth:=C.pos(c.portals[0].surface)
	var source_pos:=Vector2i(-1,-1)
	for d in w.DIRS:
		var q:=mouth+d
		if w.walkable(q) and w.Habitat.sight_clear(w,Vector3(mouth.x*32,mouth.y*32,0),Vector3(q.x*32,q.y*32,0)): source_pos=q; break
	check(source_pos.x>=0,"physical source near actual burrow")
	if source_pos.x<0: return
	var a:=spawn(w,"RATTATA",mouth); var prey:=spawn(w,"CATERPIE",source_pos)
	if a.is_empty() or prey.is_empty(): check(false,"storage actors"); return
	w.die(prey,"age")
	var total:int=prey.meat.initial_g
	var pack:=M.pickup(w,a,prey)
	check(not pack.is_empty() and a.has("meat_carry") and int(pack.amount)<=floori(w.Profiles.Size.carry_capacity(w,a)*1000.0),"scavenger picks actual meat up within capacity")
	if pack.is_empty(): return
	check(not M.release(w,pack.duplicate(true),a),"duplicate carry reference rejected")
	check(M.pickup(w,a,prey).is_empty(),"carrier cannot duplicate pickup")
	check(C.enter(w,a,c.id,0),"meat crosses actual cave mouth with carrier")
	if not a.has("underground"): return
	check(not M.deposit(w,a),"cannot deposit outside storage room")
	var storage:=Vector2i(-1,-1)
	for k in c.tiles:
		if c.tiles[k].room=="storage": storage=C.point(k); break
	check(storage.x>=0 and move_to(w,a,storage),"real underground storage route")
	check(M.deposit(w,a) and not a.has("meat_carry"),"deposit transfers existing lot to actual storage tile")
	var view:=View.new(); root.add_child(view)
	check(view.configure(w,c.id),"shared underground renderer")
	view.sync(0.1)
	check(view.meat_views.size()==1 and view.describe(storage).contains("绿毛虫肉"),"visible stored meat and source inspection")
	var saved:=clone(w)
	check(saved!=null and norm(saved.snapshot())==norm(w.snapshot()),"storage location and source ledger reload")
	a.hunger=55.0; var prior:int=prey.meat.eaten_g
	check(M.eat_ground(w,a,prey) and prey.meat.eaten_g>prior,"stored meat actually consumed in cave")
	view.sync(0.1)
	var node:Node2D=view.actors[a.uid]
	check(node.get_meta("activity")=="eat_meat" and node.get_node("FoodLeaf").visible,"real meal animates raw meat at mouth")
	if DisplayServer.get_name()!="headless":
		await process_frame; await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://.motion-unification/meat041-cave-food.png")==OK,"actual GPU cave render")
	var committed:int=w.totals.meat_eaten_g
	for i in range(12): view.sync(0.1)
	check(w.totals.meat_eaten_g==committed and not node.get_node("FoodLeaf").visible,"animation cannot pay or prolong meat")
	check(M.valid(w,w.animals,w.totals,w.caves,w.minute) and total==prey.meat.initial_g,"physical storage mass conservation")
	view.free()
func run()->void:
	mass_test()
	await storage_test()
	print("MEAT041_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)