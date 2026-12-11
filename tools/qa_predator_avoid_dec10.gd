extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run()->void:
	var w:=S.model("4,3")
	w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3")
	w.minute=720;w.staggered_ticklist_enabled=false
	var at:=Vector2i(-1,-1)
	for y in range(8,w.map_height-8):
		var q:=Vector2i(6,y)
		if range(12).all(func(i):return w.walkable(Vector2i(i,y)) and w.Entities.Heightfield.edge_allowed(w,Vector2i(i,y),Vector2i(maxi(0,i-1),y))):
			at=q;break
	check(at.x>=0,"generated open habitat and border")
	if at.x<0:result();return
	var uid:String=w.spawn("RATTATA",at,"FEMALE",false,[],true)
	var pred:String=w.spawn("ARBOK",at+Vector2i(3,0),"MALE",false,[],true)
	check(uid!="" and pred!="","actual predator and untagged prey spawned")
	if uid=="" or pred=="":result();return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[pred]
	a.nature="TIMID";a.energy=98.0;a.hunger=5.0;a.thirst=5.0
	b.hunger=5.0;b.activity="rest";b.energy=98.0
	check(w.Profiles.get_profile(a).prey_tag=="" and w.Defense.natural_enemy(a,b),"size/diet-derived enemy without prey tag")
	check(not b.has("bird_hunt") and w.Defense.senses_enemy(w,a,b),"satiated stationary predator actually perceived")
	w.Defense.observe_enemies(w,a)
	check(a.get("defense",{}).get("source")==pred and a.memories.any(func(m):return m.kind=="predator_sighted"),"native detection records threat before hostile action")
	check(w.Defense.risk_cost(w,a,w.pos(b.cell))>w.Defense.risk_cost(w,a,Vector2i(0,at.y)),"hazardous resource location has greater cost")
	var ledger=C.Ledger.new(w.snapshot(),"4,3")
	var la:Dictionary=ledger.animals[uid];var old:Vector2i=ledger.pos(la.cell);var energy:float=la.energy
	check(ledger.Defense.senses_enemy(ledger,la,ledger.animals[pred]),"same actual sensory geometry for distant encounter")
	var moved:=C.risk_retreat({"totals":ledger.totals},ledger,la,ledger.pos(b.cell),10)
	check(moved and ledger.distance(ledger.pos(la.cell),ledger.pos(b.cell))>ledger.distance(old,ledger.pos(b.cell)) and la.energy<energy,"far habitat retreat uses paid legal path")
	ledger=null
	w.Defense.clear(w,a,"qa_gap");w.minute+=60
	w.Defense.remember_enemy(w,a,b)
	check(w.Defense.relocation_due(w,a) and a.hunger<20 and a.thirst<20,"repeated sighting produces independent relocation motive")
	var journey:=w.RegionalMigration.choose(w,a)
	print("RISK_ROUTE ",at," threat=",b.cell," journey=",journey," westRisk=",w.Defense.departure_risk(w,a,at,Vector2i.LEFT)," eastRisk=",w.Defense.departure_risk(w,a,at,Vector2i.RIGHT))
	check(not journey.is_empty() and w.distance(w.pos(journey.goal),w.pos(b.cell))>w.distance(at,w.pos(b.cell)) and w.Defense.departure_risk(w,a,at,Vector2i.LEFT)<w.Defense.departure_risk(w,a,at,Vector2i.RIGHT) and w.RegionalMigration.delta(journey.from,journey.to)!=Vector2i.RIGHT,"chooses real border away from predator")
	if not journey.is_empty():
		check(w.RegionalMigration.tick(w,a) and a.has("region_journey"),"native migration starts without resource shortage")
		check(a.memories.any(func(m):return m.kind=="predator_relocation_started"),"migration reason persists in existing memory")
		check(w.Defense.relocation_due(w,a),"journey retains hazard motive")
		var old_pos:Vector2=w.Motor.point(a)
		for i in range(100):w.advance_realtime(0.1)
		check(w.Motor.point(a).distance_to(old_pos)>0.1 or w.RegionalMigration.ready(w,a),"actual native migration movement")
	check(not w.events.any(func(e):return e.kind=="hit" and e.uid==uid),"no invented attack")
	result()
