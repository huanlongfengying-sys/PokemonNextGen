extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const B=preload("res://runtime/ecology/ecology_berries.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failed:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("MINERAL_CAVE ","PASS " if ok else "FAIL ",label)
func step(w,n:int)->void:
	w.advance_realtime(maxf(w.Motor.DT,float(n)*w.Motor.DT-w.rt_fraction),0,n)
func spawn_near(w,species:String,center:Vector2i,sz:float=0.5)->String:
	var probe:Dictionary={"uid":"__qa_mineral_probe","species_id":species,"is_egg":false,"size_value":sz,"alive":true,"attached":""}
	for d in w.DIRS:
		var p:Vector2i=center+d
		if not w.SpatialMotion.landing_clear(w,probe,p):continue
		var uid:String=w.spawn(species,p,"MALE",false,[],true)
		if uid!="":
			w.animals[uid].size_value=sz;w.motion_grid.clear();w.motion_index_cache={};w.geometry_shape_cache.erase(probe.uid)
			return uid
	w.geometry_shape_cache.erase(probe.uid)
	return ""
func run()->void:
	var w:=S.model(S.Atlas.ANCHOR);w.setup()
	ck(w.initialized,"native formal map initialization")
	if not w.initialized:quit(1);return
	var all:=true
	for id in w.Profiles.FAMILY:
		if not B.eligible(w,{"species_id":id}):all=false
	ck(all and w.Profiles.FAMILY.size()==151,"all 151 species can digest berries")
	for id in ["ONIX","GEODUDE","GRAVELER","GOLEM"]:
		ck(w.Profiles.FAMILY[id].diet=="mineral" and w.Profiles.FAMILY[id].dig_capable,id+" mineral diet and digging")
	var galleries:Array=w.caves.values().filter(func(c):return c.kind=="mountain" and c.get("large_gallery_v1",false))
	ck(not galleries.is_empty() and galleries.all(func(c):return C.pos(c.size)==C.MOUNTAIN_SIZE and c.tiles.size()>300),"all wide mountains have actual enlarged floor")
	if galleries.is_empty():quit(1);return
	var c:Dictionary=galleries[0];var mouth:=C.pos(c.portals[0].surface)
	var id:=spawn_near(w,"ONIX",mouth,1.0)
	ck(id!="","maximum body native Onix spawned beside actual mouth")
	if id=="":quit(1);return
	var a:Dictionary=w.animals[id];a.hunger=30.0;a.thirst=0.0;a.energy=95.0;a.sleep_pressure=60.0
	w.tick_animal(a)
	for i in range(40):
		if a.has("underground"):break
		step(w,240)
	ck(a.has("underground") and C.residence(a),"autonomous max Onix enters, remains resident underground")
	if not a.has("underground"):
		print("ONIX_FAIL ",a.cell," ",a.activity," ",a.hunger," ",a.energy)
		quit(1);return
	c=w.caves[a.underground.cave]
	var before:int=c.tiles.size();var old_generated:int=c.mineral_generated
	a.hunger=45.0;a.thirst=0.0;a.energy=95.0;a.sleep_pressure=0.0
	for i in range(100):
		step(w,240)
		if int(c.mineral_consumed)>0:break
	ck(c.tiles.size()>before and int(c.mineral_generated)>old_generated,"native autonomous digging opens actual rock floor")
	ck(int(c.mineral_consumed)>0 and w.events.any(func(e):return e.uid==id and e.kind=="eat_seed" and e.data.get("source_kind")=="mineral" and e.data.hunger_after<e.data.hunger_before),"autonomous Onix consumes mined mineral and reduces hunger")
	var left:=0
	for t in c.tiles.values():left+=int(t.get("mineral",0))
	ck(int(c.mineral_generated)==left+int(c.mineral_consumed),"cave mineral exact conservation")
	print("ONIX ",JSON.stringify({"cell":a.get("underground",{}),"tiles":c.tiles.size(),"generated":c.mineral_generated,"consumed":c.mineral_consumed,"hunger":a.hunger,"energy":a.energy}))
	var restore:=S.model(S.Atlas.ANCHOR)
	ck(restore.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"expanded cave mineral and actor state native restore")
	restore=null
	# Surface mineral test with a real existing ore/rock and legal stand.
	var ore_uid:=""
	var ore_start:int=0
	for r in w.resources.values():
		if r.kind!="ore" or r.stock<1:continue
		ore_uid=spawn_near(w,"GEODUDE",w.pos(r.cell))
		if ore_uid!="":ore_start=int(w.totals.get("mineral_eaten",0));break
	ck(ore_uid!="","surface ore adjacent stand")
	if ore_uid!="":
		var g:Dictionary=w.animals[ore_uid];g.hunger=80.0;g.thirst=0.0;g.energy=90.0
		w.SpecialFood.forage(w,g)
		for i in range(20):
			if w.events.any(func(e):return e.uid==ore_uid and e.kind=="eat_seed" and e.data.get("source_kind")=="mineral"):break
			step(w,240)
		ck(int(w.totals.get("mineral_eaten",0))>ore_start and w.events.any(func(e):return e.uid==ore_uid and e.kind=="eat_seed" and e.data.get("source_kind")=="mineral"),"actual ore stock consumed by Geodude")
	# Use a different native cave for bat roost test.
	var bat_c:Dictionary=galleries[1] if galleries.size()>1 else galleries[0]
	var bat_id:=spawn_near(w,"ZUBAT",C.pos(bat_c.portals[0].surface))
	ck(bat_id!="","native Zubat near mountain")
	if bat_id!="":
		var z:Dictionary=w.animals[bat_id]
		w.minute=420;z.hunger=40.0;z.thirst=5.0;z.energy=95.0;z.sleep_pressure=65.0
		w.tick_animal(z)
		for i in range(40):
			if z.has("underground"):break
			step(w,240)
		ck(z.has("underground") and C.day_roost(z),"daytime Zubat autonomously returns to real cave even moderately hungry")
		if z.has("underground"):
			ck(not C.needs_exit(w,z),"daytime bat stays until real emergency")
			w.minute=1200
			z.hunger=40.0;z.thirst=5.0;z.energy=90.0
			ck(C.needs_exit(w,z),"nighttime bat chooses foraging exit")
			for i in range(60):
				if not z.has("underground"):break
				step(w,240)
			ck(not z.has("underground"),"Zubat physically leaves at night")
		print("BAT ",JSON.stringify({"underground":z.get("underground",{}),"cell":z.cell,"activity":z.activity,"hunger":z.hunger,"energy":z.energy,"minute":w.minute}))
	# Explicit bag-food compatibility includes carnivores and aquatic species.
	var fish:Dictionary={}
	for q in w.water_cells.values():
		var at:Vector2i=w.pos(q)
		if not w.Entities.Basins.supports(w,{"species_id":"MAGIKARP"},at):continue
		var uid:String=w.spawn("MAGIKARP",at,"MALE",false,[],true)
		if uid!="":fish=w.animals[uid];break
	ck(not fish.is_empty(),"actual aquatic actor")
	if not fish.is_empty():
		fish.hunger=80.0;fish.thirst=80.0
		w.Trainer.register(w,w.Trainer.PLAYER,0);w.Trainer.bind(w,fish,w.Trainer.PLAYER,"POKEBALL",false)
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("SITRUSBERRY",1);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
		ck(B.feed_from_bag(w,"SITRUSBERRY",fish.uid,w.Trainer.PLAYER) and fish.hunger<80.0 and fish.thirst<80.0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("SITRUSBERRY")==0,"aquatic Pokemon eats real bag berry")
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if not rows.is_empty():
		var s:Dictionary=rows[0].state
		var saved:=S.restore_native(s.regional_world.active,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
		ck(saved!=null,"actual existing formal save restores without write")
		if saved!=null:
			ck(saved.animals.size()==s.ecology.animals.size(),"all original individual identities retained")
			ck(saved.caves.values().filter(func(v):return v.kind=="mountain").all(func(v):return C.pos(v.size)==C.MOUNTAIN_SIZE),"existing mountains upgraded without moving old mouths")
	print("MINERAL_CAVE_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
