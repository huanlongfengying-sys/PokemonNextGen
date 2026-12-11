extends "res://tools/qa_habitat_specialists_dec09.gd"
func mark(id:int,ok:bool,label:String):ck(ok,"BUG%03d "%id+label)
func run():
	var w=S.create_at_epoch("0,6",0)
	var c:Dictionary={}
	for cave in w.caves.values():
		w.Caves.seep(w,cave);w.Caves.river_flow(w,cave)
		if not cave.has("river") or cave.river.stock<=0:continue
		c=cave;break
	ck(not c.is_empty(),"generated finite underground river")
	if c.is_empty():quit(1);return
	var L=w.Caves.RiverLife
	var old_portals:int=c.portals.size()
	var reachable:bool=false
	for q in w.water_cells.values():
		var p:Vector2i=w.pos(q)
		if w.distance(p,w.pos(c.portals[0].surface))>20 or w.Entities.Basins.id_at(w,p) not in [c.river.source,c.river.outlet]:continue
		if w.DIRS.filter(func(d):return w.Entities.liquid_at(w,p+d)).size()>=3:reachable=true;break
	ck(reachable and old_portals<4,"real open water portal candidate")
	var freezes:Dictionary={}
	for rid in [c.river.source,c.river.outlet]:
		if freezes.has(rid):continue
		var r:Dictionary=w.resources[rid]
		freezes[rid]=r.environment.get("frozen",{}).duplicate()
		var frozen:Dictionary={}
		for k in r.environment.basin_cells:frozen[k]=w.minute+65
		r.environment.frozen=frozen
	L.links(w,c)
	ck(c.portals.size()==old_portals,"temporary ice prevents liquid link")
	for rid in freezes:w.resources[rid].environment.frozen=freezes[rid]
	w.minute=1440
	L.links(w,c)
	mark(107,reachable and c.portals.size()>old_portals,"thaw allows previously obstructed river link")
	var forged:=c.duplicate(true);forged.river.last_in=25
	mark(106,not L.valid(w,forged,w.resources,w.minute),"impossible inflow above actual physical maximum rejected")
	for hour in range(25,80):
		w.minute=hour*60;w.Caves.river_flow(w,c);L.hourly(w,c)
		if int(c.river.get("food",{}).get("plankton",0))>0:break
	print("RIVER_FOOD ",c.river.get("food",{}))
	var fish:Dictionary={}
	for q in w.water_cells.values():
		var at:Vector2i=w.pos(q)
		if w.Entities.Basins.id_at(w,at)!=c.river.source or not w.Entities.liquid_at(w,at):continue
		var uid:String=w.spawn("POLIWAG",at,"MALE",false,[],true)
		if uid!="":fish=w.animals[uid];break
	ck(not fish.is_empty(),"actual native freshwater feeder")
	if not fish.is_empty():
		var bed:=Vector2i(-1,-1)
		for k in c.river.cells:
			var q:Vector2i=w.Caves.point(k)
			if w.Caves.river_passable(c,fish,q) and w.Caves.floor_clear(c,fish,Vector2(q)*32.0):bed=q;break
		ck(bed.x>=0,"legal submerged cave pose")
		if bed.x>=0:
			fish.underground={"cave":c.id,"cell":w.xy(bed),"entry":0,"since":w.minute,"intent":"shelter"}
			var profile:Dictionary=w.Profiles.get_profile(fish)
			var tested:=false;var rich:=false
			for j in range(200):
				fish.hunger=80.0
				var old:float=fish.hunger
				var before:int=fish.get("digestive_residue",0)
				var old_stock:int=c.river.get("food_eaten",0)
				if not L.eat(w,c,fish):break
				var n:int=int(c.river.food_eaten)-old_stock
				var expected:int=roundi(float(n)*int(profile.metabolism.residue_per_unit.get("leaf",0)))
				var e:Dictionary=w.events.back()
				if not tested and expected>0:
					mark(104,int(fish.get("digestive_residue",0))-before==expected,"one consumed food unit creates one residue receipt")
					tested=true
				var val:float=w.Entities.More.water_food_value(e.data.food_kind)
				if val>4.0:
					mark(105,is_equal_approx(fish.hunger,maxf(0.0,old-w.Profiles.Size.food_satiation(fish,n,val,profile))),"cave and surface share nutrition for same aquatic food")
					rich=true;break
			ck(tested,"actual imported biomass residue case")
			ck(rich,"actual rich imported food case")
	print("B22 ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
