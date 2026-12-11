extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var w=S.model("4,3")
	w.setup(int(S.Atlas.tile("4,3").seed))
	w.next_uid=S.Atlas.initial_uid("4,3")
	w.minute=480
	var at:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_predator","species_id":"CHARMANDER","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(4,70):
		for x in range(4,120):
			var q:=Vector2i(x,y)
			if not range(6).all(func(i):return w.walkable(q+Vector2i(i,0)) and w.SpatialMotion.landing_clear(w,probe,q+Vector2i(i,0))):continue
			if not w.Habitat.sight_clear(w,Vector3(x*32,y*32,0),Vector3((x+5)*32,y*32,0)):continue
			at=q;break
		if at.x>=0:break
	check(at.x>=0,"real unobstructed five-cell chase venue")
	if at.x<0:result();return
	var aid:String=w.spawn("CHARMANDER",at,"MALE",false,[],true)
	var bid:String=w.spawn("CATERPIE",at+Vector2i(5,0),"FEMALE",false,[],true)
	check(aid!="" and bid!="","native hunter and prey")
	if aid=="" or bid=="":result();return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
	a.hunger=65.0;a.thirst=5.0;a.energy=95.0;a.activity="rest"
	b.hunger=5.0;b.thirst=5.0;b.energy=95.0;b.activity="rest"
	w.individual.update_level(a,12)
	w.individual.damage(b,int(b.hp)-1)
	check(w.Realtime.native_ready(a) and w.Profiles.prey_for(a,b),"native legal hunter and edible prey")
	check(w.Birds.hunt_tick(w,a) and a.get("rt_walk",{}).get("activity","")=="chase","real autonomous hunting queues first edge")
	check(w.duel_of(a.uid)=="" and b.alive,"no distant battle or fake hit")
	var start:float=a.energy
	var maxdist:=0
	var contact_minute:=-1
	for i in range(1800):
		w.advance_realtime(w.Motor.DT)
		maxdist=maxi(maxdist,w.distance(at,w.pos(a.cell)))
		if contact_minute<0 and not w.recent_events("hunt_contact_started").is_empty():contact_minute=int(w.recent_events("hunt_contact_started")[0].minute)
		if not b.alive:break
	check(maxdist>=3 and contact_minute==480,"multiple real chase edges before next five-minute biology decision")
	check(a.energy<start,"actual movement and battle cost")
	check(not b.alive and b.has("meat") and b.meat.killer==a.uid,"paid native combat settles actual hunt")
	check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"actual meat conservation")
	var copy=S.model("4,3")
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"actual hunt save roundtrip")
	print("PHYSICAL_CHASE_QA distance=",maxdist," contact_minute=",contact_minute," energy=",a.energy," death=",not b.alive)
	result()
