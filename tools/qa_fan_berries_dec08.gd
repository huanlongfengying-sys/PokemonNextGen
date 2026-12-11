extends SceneTree
const B=preload("res://runtime/ecology/ecology_berries.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failures:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("FAN_BERRY ","PASS " if ok else "FAIL ",label)
func fruit_sum(w)->int:
	var n:=0
	for r in w.resources.values():n+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
	return n
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame;game.set_process(false)
	var w=game.ecology
	var defs:=B.rows();var fan:Array=[]
	for id in defs:
		if defs[id].get("fan",false):fan.append(id)
	ck(fan.size()==11 and defs.size()==79 and not B.known("CROSSSEED"),"11 new edible species plus special non-food seed")
	ck(w.Trainer.register(w,w.Trainer.PLAYER,0),"native player inventory")
	var plants:Dictionary={}
	for r in w.resources.values():
		if B.is_plant(r) and B.id_of(r) in fan:
			var id:=B.id_of(r)
			if not plants.has(id):plants[id]=[]
			plants[id].append(r.id)
	ck(plants.size()==11 and plants.values().all(func(ids):return ids.size()==2),"all fan fruit varieties have the newly requested two initial plants")
	for id in fan:
		if not plants.has(id):continue
		var r:Dictionary=w.resources[plants[id][0]];var d:Dictionary=defs[id]
		var at:=Vector2i(-1,-1)
		for direction in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+direction
			if w.walkable(q) and w.resource_at(q)=="":
				at=q;break
		if at.x<0:ck(false,id+" free harvest site");continue
		# Controlled soil fixture, native hourly growth and physical harvest.
		var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
		soil.moisture=80;soil.fertility=80
		if r.environment.products.fruit==0:
			for i in range(4*int(d.stage_hours)):B.hourly(w,r,soil)
		var initial:int=r.environment.products.fruit
		var drop:=B.harvest(w,r,at,w.Trainer.PLAYER,initial)
		var item:Dictionary=w.resources.get(drop,{})
		ck(initial>0 and item.get("kind")=="berry" and B.id_of(item)==id and item.stock==initial and r.environment.products.fruit==0,id+" physical harvest conserved")
		if drop=="":continue
		ck(B.pickup(w,item,at,w.Trainer.PLAYER)==initial and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(id)==initial,id+" exact native bag inventory")
		var uid:String=w.spawn("RATTATA",at,"MALE",false,[],true)
		if uid=="":
			ck(false,id+" native eater admission");continue
		var a:Dictionary=w.animals[uid]
		a.hunger=80.0;a.thirst=70.0;a.energy=95.0
		# Native registered trainer with a real party slot. Return the actor
		# to wild ownership by creating a new trainer for each fixture.
		var trainer:String="trainer:fan_"+id.to_lower()
		w.Trainer.register(w,trainer,0)
		var pbag=w.Trainer.bag(w,w.Trainer.PLAYER);var tbag=w.Trainer.bag(w,trainer)
		pbag.remove(id,1);tbag.add(id,1)
		w.trainers[w.Trainer.PLAYER].bag=pbag.snapshot();w.trainers[trainer].bag=tbag.snapshot()
		w.Trainer.bind(w,a,trainer,"POKEBALL",false)
		var expected:=maxf(0.0,80.0-B.Size.food_satiation(a,1,float(d.nutrition),w.Profiles.get_profile(a)))
		ck(B.feed_from_bag(w,id,uid,trainer) and absf(a.hunger-expected)<0.001 and a.thirst<70.0 and w.Trainer.bag(w,trainer).quantity(id)==0,id+" actual nutrition and hydration")
		# A berry must occupy an empty physical soil cell when replanted.
		var planted:=false
		for direction in w.DIRS:
			var p:Vector2i=w.pos(r.cell)+direction
			if not w.walkable(p) or w.resource_at(p)!="":continue
			var ground:Dictionary=w.Entities.soil_at(w,p);ground.moisture=70;ground.fertility=70;ground.compaction=0
			if B.plant(w,id,p):
				var seedling:Dictionary=w.resources[w.resource_at(p)]
				planted=B.id_of(seedling)==id and seedling.environment.berry_progress==0;break
		ck(planted,id+" species-preserving new seedling")
	var b=w.Trainer.bag(w,w.Trainer.PLAYER)
	ck(not B.convert_crossseed(w,w.Trainer.PLAYER),"no seed or reagent cannot convert")
	b.add("CROSSSEED",1);w.trainers[w.Trainer.PLAYER].bag=b.snapshot()
	ck(not B.convert_crossseed(w,w.Trainer.PLAYER) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("CROSSSEED")==1,"missing sacred water preserves seed")
	ck(not B.plant_from_bag(w,"CROSSSEED",game.cell,w.Trainer.PLAYER),"extinct seed cannot become generic berry bush")
	b=w.Trainer.bag(w,w.Trainer.PLAYER);b.add("SACREDAQUA",1);w.trainers[w.Trainer.PLAYER].bag=b.snapshot()
	ck(B.convert_crossseed(w,w.Trainer.PLAYER),"original Hope sacred water recipe succeeds")
	b=w.Trainer.bag(w,w.Trainer.PLAYER)
	ck(b.quantity("CROSSSEED")==0 and b.quantity("SACREDAQUA")==0 and b.quantity("CROSSROSE")==1 and not B.convert_crossseed(w,w.Trainer.PLAYER),"atomic conversion; no duplication")
	ck(B.fruit_image("CROSSSEED")!=null and B.fruit_image("SACREDAQUA")!=null and B.fruit_image("CROSSROSE")!=null,"three exact original recipe icons")
	var copy:=S.model(S.Atlas.ANCHOR)
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"all native fan state and inventory restore")
	copy=null
	var saves:=Store.new(Store.FORMAL_PATH).candidates()
	if not saves.is_empty():
		var old:Dictionary=saves[0].state.ecology
		var restored:=S.model(S.Atlas.ANCHOR)
		var sum:=0
		for r in old.resources.values():sum+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
		var ok:=restored.restore(old)
		ck(ok and fruit_sum(restored)==sum and restored.resources.size()==old.resources.size(),"official existing save preserves all old fruit and resource count")
		if ok:
			var found:Dictionary={}
			for r in restored.resources.values():
				if B.is_plant(r) and B.id_of(r) in fan:found[B.id_of(r)]=true
			ck(found.size()==11,"all 11 new fruit species available after existing save migration")
	print("FAN_BERRY_RESULT checks=",checks," failed=",failures)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
