extends SceneTree
## Independent regression. Use a detached new world, never write the official save.
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const B=preload("res://runtime/ecology/ecology_berries.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("MINERAL_INDEPENDENT ","PASS " if ok else "FAIL ",label)
func legal_site(w,id:String,wet:bool)->Vector2i:
	var probe:Dictionary={"uid":"__independent_probe_"+id,"species_id":id,"is_egg":false,"size_value":0.5,"alive":true,"attached":""}
	for y in range(4,w.map_height-4,3):
		for x in range(4,w.map_width-4,3):
			var q:=Vector2i(x,y)
			if wet!=w.Entities.liquid_at(w,q):continue
			if w.SpatialMotion.landing_clear(w,probe,q):return q
	return Vector2i(-1,-1)
func mineral_stock(w)->int:
	var total:=0
	for r in w.resources.values():
		if r.kind=="ore":total+=int(r.stock)
	return total
func run()->void:
	var w:=S.model(S.Atlas.ANCHOR);w.setup()
	if not w.initialized:ck(false,"native world initialized");quit(1);return
	var allowed:=0;var denied:Array=[]
	for id in w.Profiles.FAMILY:
		if B.eligible(w,{"species_id":id,"alive":true,"is_egg":false,"hp":10}):allowed+=1
		else:denied.append(id)
	ck(allowed==151,"all 151 registered species can consume berries")
	if not denied.is_empty():print("BERRY_DENIED ",denied)
	var trainer:=w.Trainer.PLAYER
	w.Trainer.register(w,trainer,0)
	for id in ["ONIX","GROWLITHE","MAGIKARP","BULBASAUR","ZUBAT","MAGNEMITE"]:
		var probe:Dictionary={"species_id":id,"is_egg":false}
		var at:=legal_site(w,id,w.Profiles.aquatic_resident(probe))
		if at.x<0:ck(false,id+" legal native site");continue
		var uid:=w.spawn(id,at,"GENDERLESS" if id=="MAGNEMITE" else "MALE",false,[],true)
		if uid=="":ck(false,id+" native admission");continue
		var a:Dictionary=w.animals[uid]
		w.Trainer.bind(w,a,trainer,"POKEBALL",false)
		a.hunger=80.0;a.thirst=80.0
		var bag=w.Trainer.bag(w,trainer)
		bag.add("SITRUSBERRY",1);w.trainers[trainer].bag=bag.snapshot()
		var qty:int=bag.quantity("SITRUSBERRY")
		var ok:=B.feed_from_bag(w,"SITRUSBERRY",uid,trainer)
		ck(ok and a.hunger<80.0 and a.thirst<80.0 and w.Trainer.bag(w,trainer).quantity("SITRUSBERRY")==qty-1,id+" consumes real bag fruit, nutrition and hydration")
	# Native cave residents must be able to move to an entrance and live
	# inside. This uses a newly spawned wild actor, no forced underground flag.
	var bat_uid:="";var bat_cave:Dictionary={}
	w.minute=600
	for c in w.caves.values():
		if c.kind!="mountain" or not c.get("large_gallery_v1",false):continue
		var p:=C.pos(c.portals[0].surface)
		var probe:Dictionary={"uid":"__independent_bat_probe","species_id":"ZUBAT","is_egg":false,"size_value":0.5,"alive":true,"attached":""}
		for d in w.DIRS:
			var q:Vector2i=p+d*3
			if not w.SpatialMotion.landing_clear(w,probe,q):continue
			bat_uid=w.spawn("ZUBAT",q,"FEMALE",false,[],true)
			if bat_uid!="":bat_cave=c;break
		if bat_uid!="":break
	ck(bat_uid!="","wild Zubat native fixture near a legal gallery")
	if bat_uid!="":
		var a:Dictionary=w.animals[bat_uid]
		a.hunger=5.0;a.thirst=5.0;a.energy=85.0;a.sleep_pressure=75.0
		var origin:Array=a.cell.duplicate()
		w.shelter(a,"sleep")
		for i in range(2400):
			if a.has("underground"):break
			w.advance_realtime(w.Motor.DT)
			if not w.FoodSearch.pending(a):w.shelter(a,"sleep")
		ck(a.has("underground") and a.cell!=origin,"Zubat physically reaches and enters cave from surface")
		if not a.has("underground"):print("BAT_DIAG ",JSON.stringify({"activity":a.activity,"cell":a.cell,"flight_level":a.flight_level,"rt_air":a.get("rt_air",{}),"rt_space":a.get("rt_space",{}),"rt_walk":a.get("rt_walk",{}),"energy":a.energy}))
		else:
			var c:Dictionary=w.caves[a.underground.cave]
			print("BAT_ENTRY ",JSON.stringify({"minute":w.minute,"residence":C.residence(a),"custody":a.get("custody"),"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"others":w.animals.values().filter(func(b):return b.get("underground",{}).get("cave","")==c.id).map(func(b):return [b.uid,b.species_id,b.hunger,b.thirst]),"u":a.underground}))
			w.minute+=65
			C.tick_actor(w,a)
			ck(a.has("underground"),"Zubat stays in daytime cave beyond old 60-minute timeout")
			if not a.has("underground"):print("BAT_EXIT ",JSON.stringify({"minute":w.minute,"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"residence":C.residence(a),"events":w.events.slice(maxi(0,w.events.size()-8))}))
			if a.has("underground"):ck(C.floor_clear(c,a,Vector2(C.pos(a.underground.cell))*32.0),"bat remains in valid cave floor")
	var geodude_uid:="";var ore:Dictionary={}
	for r in w.resources.values():
		if r.kind!="ore" or r.stock<=0:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			var probe:Dictionary={"uid":"__qa_geo","species_id":"GEODUDE","is_egg":false,"size_value":0.5,"alive":true,"attached":""}
			if not w.SpatialMotion.landing_clear(w,probe,q):continue
			geodude_uid=w.spawn("GEODUDE",q,"FEMALE",false,[],true)
			if geodude_uid!="":ore=r;break
		if geodude_uid!="":break
	ck(geodude_uid!="","existing ore has a physically reachable adjacent mining site")
	if geodude_uid!="":
		var a:Dictionary=w.animals[geodude_uid];a.hunger=80.0;a.thirst=20.0;a.energy=90.0
		var before:=mineral_stock(w);var ledger:int=w.totals.get("mineral_eaten",0)
		var ok:bool=w.SpecialFood.forage(w,a)
		var consumed:=before-mineral_stock(w)
		ck(ok and consumed>0 and int(w.totals.get("mineral_eaten",0))-ledger==consumed and a.hunger<80.0,"native Geodude mineral intake debits exact ore stock")
		ck(not w.SpecialFood.forage(w,a) and before-mineral_stock(w)==consumed,"same minute no duplicate ore intake")
		var left:=mineral_stock(w)
		w.Entities.More.hourly(w)
		ck(mineral_stock(w)==left,"ore has no renewable growth")
	var galleries:Array=w.caves.values().filter(func(c):return c.kind=="mountain" and c.get("mountain_expansion_v2",false))
	ck(not galleries.is_empty() and galleries.all(func(c):return C.pos(c.size)==Vector2i(48,36) and c.tiles.size()>250),"larger mountain maps have actual extended floors")
	if not galleries.is_empty():
		var c:Dictionary={};var uid:=""
		var probe:Dictionary={"uid":"__qa_onix","species_id":"ONIX","is_egg":false,"size_value":0.5,"alive":true,"attached":""}
		for gallery in galleries:
			if not gallery.get("large_gallery_v1",false) or w.animals.values().any(func(b):return b.get("underground",{}).get("cave","")==gallery.id):continue
			var p:=C.pos(gallery.portals[0].surface)
			if not w.SpatialMotion.landing_clear(w,probe,p):continue
			for d in w.DIRS:
				var q:Vector2i=p+d*2
				if not w.SpatialMotion.landing_clear(w,probe,q):continue
				uid=w.spawn("ONIX",q,"FEMALE",false,[],true)
				if uid!="":c=gallery;break
			if uid!="":break
		ck(uid!="","real Onix at legal cave mouth")
		if uid!="":
			var a:Dictionary=w.animals[uid];a.energy=90.0;a.hunger=50.0;a.thirst=10.0;a.sleep_pressure=0.0
			w.shelter(a,"sleep")
			for i in range(1200):
				if a.has("underground"):break
				w.advance_realtime(w.Motor.DT)
				if not w.FoodSearch.pending(a):w.shelter(a,"sleep")
			var entered:=a.has("underground")
			ck(entered,"real Onix admitted to enlarged cave")
			if entered:
				c=w.caves[a.underground.cave]
				var count:int=c.tiles.size();var made:int=c.get("mineral_generated",0)
				var consumed:int=c.get("mineral_consumed",0);var energy:float=a.energy
				var initial_hunger:float=a.hunger
				# Use normal biological decisions and fixed-step physics, not
				# direct wall editing or a fake inventory assignment.
				for i in range(12000):
					if not a.has("underground") or c.get("mineral_consumed",0)>consumed:break
					w.advance_realtime(w.Motor.DT)
				ck(c.tiles.size()>count and c.get("mineral_generated",0)>made,"autonomous Onix actually excavates new floor")
				ck(c.get("mineral_consumed",0)>consumed and a.hunger<initial_hunger and a.energy<energy,"excavated mineral becomes real food with paid stamina")
				var left:=0
				for t in c.tiles.values():left+=int(t.get("mineral",0))
				ck(left+c.get("mineral_consumed",0)==c.get("mineral_generated",0),"cave rubble stock conservation")
				if c.tiles.size()==count or c.get("mineral_consumed",0)==consumed:print("DIG_DIAG ",JSON.stringify({"minute":w.minute,"u":a.get("underground",{}),"energy":a.energy,"hunger":a.hunger,"activity":a.activity,"job":c.dig,"tiles":c.tiles.size(),"generated":c.get("mineral_generated"),"consumed":c.get("mineral_consumed")}))
	print("MINERAL_INDEPENDENT_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
