extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const L=C.RiverLife
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1;print("RIVER_LIFE ","PASS " if ok else "FAIL ",label)
	if not ok:fails.append(label)
func done():
	print("RIVER_LIFE_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
	quit(0 if fails.is_empty() else 1)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:ck(false,"native world");done();return
	var c:Dictionary={}
	for cave in w.caves.values():
		C.seep(w,cave);C.river_flow(w,cave);L.hourly(w,cave)
		if cave.has("river") and cave.portals.filter(func(e):return e.get("aquatic",false)).size()>=2 and L.food_amount(w,cave,{"species_id":"POLIWAG"})>0:c=cave;break
	ck(not c.is_empty(),"generated freshwater cave with two real liquid links and imported trophic stock")
	if c.is_empty():done();return
	var cid:String=c.id;var old_bed:int=c.river.cells.size();var old_land:Array=c.portals.filter(func(e):return not e.get("aquatic",false)).duplicate(true)
	var i:int=-1;var j:int=-1
	for n in range(c.portals.size()):
		if c.portals[n].get("aquatic",false):
			if i<0:i=n
			else:j=n
	var ep:Dictionary=c.portals[i];var p:=C.pos(ep.surface)
	ck(w.Entities.liquid_at(w,p) and w.Entities.Basins.id_at(w,p)==c.river.source,"actual source-side mouth is wet")
	ck(not C.river_passable(c,{"species_id":"HORSEA"},C.pos(ep.inside)) and not C.river_passable(c,{"species_id":"POLIWAG"},C.pos(c.portals[0].inside)),"marine and dry-floor exclusion")
	var uid:String=w.spawn("POLIWAG",p,"FEMALE",false,[],false)
	ck(uid!="","native freshwater fish at water mouth")
	if uid=="":done();return
	var a:Dictionary=w.animals[uid]
	a.hunger=20.0;a.thirst=15.0;a.energy=98.0
	for hour in range(1,13):
		if not L.choices(w,a).is_empty():break
		w.minute=hour*60;C.river_flow(w,c);L.hourly(w,c)
	print("ENTRY_DIAG ",JSON.stringify({"food":L.food_amount(w,c,a),"meal":w.Profiles.Size.food_meal(a,4.0,w.Profiles.get_profile(a)),"choices":L.choices(w,a).size(),"minute":w.minute}))
	ck(L.native_enter(w,a),"native autonomous waterway entry")
	if not a.has("underground"):done();return
	var start:=C.pos(a.underground.cell)
	var route:=C.actor_path(w,c,a,start,C.pos(c.portals[j].inside))
	ck(route.size()>1 and route.all(func(q):return C.river_passable(c,a,C.pos(q))),"continuous submerged route joins source and outlet")
	ck(C.actor_path(w,c,a,start,C.pos(c.portals[0].inside)).is_empty(),"cannot swim to dry cave entrance")
	a.hunger=50.0
	var food:int=L.food_amount(w,c,a);var h:float=a.hunger
	ck(L.eat(w,c,a) and L.food_amount(w,c,a)<food and a.hunger<h,"native diet consumes imported finite aquatic biomass")
	var dest:=C.pos(c.portals[j].inside)
	C.request_move(w,a,dest)
	for t in range(20000):
		if not a.underground.has("motion"):break
		C.advance(w,a)
	ck(C.pos(a.underground.cell)==dest and a.energy<98.0,"physical swimming to outlet pays motion")
	ck(C.leave(w,a,j) and w.pos(a.cell)==w.pos(c.portals[j].surface) and not a.has("underground"),"real exit into downstream water")
	if a.has("underground"):done();return
	# Re-enter from outlet and test actual archived allocation.
	a.hunger=8.0;a.thirst=5.0;a.energy=98.0
	ck(C.enter(w,a,cid,j),"bidirectional native submerged passage")
	if not a.has("underground"):done();return
	var b_uid:String=w.spawn("POLIWAG",p,"MALE",false,[],false)
	ck(b_uid!="","second native fish")
	if b_uid=="":done();return
	var b:Dictionary=w.animals[b_uid]
	b.hunger=5.0;b.thirst=5.0;b.energy=98.0
	ck(C.enter(w,b,cid,i),"second fish enters same habitat")
	if not b.has("underground"):done();return
	# Actual 60-minute transfers. No injected food, no erosion credits.
	for hour in range(int(w.minute/60)+1,85):
		w.minute=hour*60;C.river_flow(w,c);L.hourly(w,c)
		if int(c.river.get("eroded",0))>0 and L.food_amount(w,c,a)>=10:break
	ck(c.river.cells.size()>old_bed and c.river.eroded>0,"real through-flow erodes connected bank geometry")
	ck(c.portals.filter(func(e):return not e.get("aquatic",false))==old_land,"dry portals unchanged by erosion")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water conserved across flow and erosion")
	# Swim the male to within the actual pair radius.
	var sites:Array=c.river.cells.keys()
	sites.sort_custom(func(x,y):return C.point(x).distance_squared_to(C.pos(a.underground.cell))<C.point(y).distance_squared_to(C.pos(a.underground.cell)))
	for k in sites:
		var q:=C.point(k)
		if w.distance(q,C.pos(a.underground.cell))>3:break
		if not L.egg_site(w,c,b,q):continue
		if C.actor_path(w,c,b,C.pos(b.underground.cell),q).is_empty():continue
		C.request_move(w,b,q)
		for t in range(20000):
			if not b.underground.has("motion"):break
			C.advance(w,b)
		if C.pos(b.underground.cell)==q:break
	ck(w.distance(C.pos(a.underground.cell),C.pos(b.underground.cell))<=3,"real aquatic pair shares nearby wet habitat")
	for parent in [a,b]:
		w.Reproduction.initialize_founder(parent);parent.hunger=5.0;parent.thirst=5.0;parent.energy=98.0;parent.sleep_pressure=0.0
		parent.relationships={}
		w.Courtship.Relations.contact(parent,b.uid if parent.uid==a.uid else a.uid,120,w.minute,true)
	# Controlled biological willingness fixture; preserve conception RNG.
	var catalog:Dictionary=M.Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
	ck(L.pair_ok(w,c,a,b,catalog),"native courtship and compatibility gate")
	var saved:Dictionary=w.snapshot()
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(saved)))!=null,"native save with water links, erosion and residents")
	var forged:=saved.duplicate(true);forged.caves[cid].river.food.plankton=int(forged.caves[cid].river.food.get("plankton",0))+1
	ck(S.restore_native(id,forged)==null,"forged underground biomass rejected")
	var native_birth:int=w.totals.births
	for attempt in range(8):
		if int(w.totals.births)>native_birth:break
		for tick in range(4):
			w.minute+=5;L.native_pair(w,c,a)
		if int(w.totals.births)==native_birth:
			w.minute+=360
			for parent in [a,b]:parent.energy=98.0;parent.hunger=5.0;parent.thirst=5.0
	var eggs:Array=w.animals.values().filter(func(e):return e.is_egg and e.get("underground",{}).get("cave","")==cid and uid in e.parents)
	ck(not eggs.is_empty() and eggs.all(func(e):return C.river_depth(c,C.pos(e.underground.cell))>0),"native paid courtship lays real underwater eggs")
	if not eggs.is_empty():
		var egg:Dictionary=eggs[0];egg.stage_age=w.Reproduction.incubation(egg);egg.age=egg.stage_age
		C.tick_actor(w,egg)
		ck(not egg.is_egg and egg.underground.cave==cid,"native underwater hatching")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native clutch and hatch restore")
	# Start from pre-clutch real snapshot for independent archived test.
	w=S.restore_native(id,JSON.parse_string(JSON.stringify(saved)))
	if w==null:done();return
	c=w.caves[cid];a=w.animals[uid];b=w.animals[b_uid]
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(w)
	ck(w.habitat_records.has(uid) and w.habitat_records.has(b_uid),"native fish pair removed from detailed AI registry")
	if not w.habitat_records.has(uid) or not w.habitat_records.has(b_uid):done();return
	var old_birth:int=w.totals.births
	for attempt in range(4):
		for tick in range(4):w.tick()
		if int(w.totals.births)>old_birth:break
		# No forced random roll. Wait through the original retry interval.
		for tick in range(72):w.tick()
	var snap:Dictionary=w.snapshot();var remote_eggs:Array=snap.animals.values().filter(func(e):return e.is_egg and e.get("underground",{}).get("cave","")==cid and uid in e.parents)
	ck(not remote_eggs.is_empty(),"real archived habitat demographic deadline produces underwater clutch")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))!=null,"archived underwater identities and genetics native restore")
	# A fresh surface member enters at its actual group deadline; no
	# native actor simulation or manual coordinate reassignment.
	var migration_world:=S.restore_native(id,JSON.parse_string(JSON.stringify(saved)))
	if migration_world!=null:
		var mc:Dictionary=migration_world.caves[cid]
		var mp:=C.pos(mc.portals[i].surface)
		var migrant:=""
		for d in [Vector2i.ZERO]+C.DIRS:
			var q:=mp+Vector2i(d)
			if not migration_world.Entities.liquid_at(migration_world,q):continue
			migrant=migration_world.spawn("POLIWAG",q,"FEMALE",false,[],false)
			if migrant!="":break
		ck(migrant!="","new real surface migrant")
		if migrant!="":
			var actor:Dictionary=migration_world.animals[migrant]
			actor.hunger=15.0;actor.thirst=5.0;actor.energy=98.0
			# The source-side mouth is occupied by the prior pair only if
			# they have not swum downstream. The second mouth remains valid.
			migration_world.set_meta("habitat_owner_enabled",true);migration_world.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(migration_world)
			for t in range(12):
				migration_world.tick()
				if actor.has("underground"):break
			ck(actor.get("underground",{}).get("cave","")==cid and migration_world.habitat_records.has(migrant),"actual surface cohort migrates through waterway")
			ck(S.restore_native(id,JSON.parse_string(JSON.stringify(migration_world.snapshot())))!=null,"migrant exact identity and location restore")
	else:ck(false,"migration restore")
	print("RIVER_LIFE_DIAG ",JSON.stringify({"food":c.river.food,"eroded":c.river.get("eroded",0),"links":c.portals,"native_eggs":eggs.size(),"remote_eggs":remote_eggs.size(),"minute":w.minute}))
	done()
