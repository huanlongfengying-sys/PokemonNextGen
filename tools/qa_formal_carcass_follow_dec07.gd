extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var w=S.model("4,3")
	w.setup(int(S.Atlas.tile("4,3").seed))
	w.next_uid=S.Atlas.initial_uid("4,3")
	w.minute=480
	var pa:=Vector2i(-1,-1);var pb:=Vector2i(-1,-1)
	var p:Dictionary={"uid":"qa_bird","species_id":"PIDGEY","is_egg":false,"size_value":0.0,"attached":""}
	var q:Dictionary={"uid":"qa_prey","species_id":"CATERPIE","is_egg":false,"size_value":0.0,"attached":""}
	for y in range(4,70):
		for x in range(4,120):
			var a:=Vector2i(x,y)
			var b:Vector2i=a+Vector2i.RIGHT*int(w.Combat.spacing(p,q,Vector2i.RIGHT))
			if not w.walkable(a) or not w.walkable(b) or not w.SpatialMotion.landing_clear(w,p,a) or not w.SpatialMotion.landing_clear(w,q,b):continue
			if not w.Habitat.sight_clear(w,Vector3(a.x*32,a.y*32,0),Vector3(b.x*32,b.y*32,0)):continue
			pa=a;pb=b;break
		if pa.x>=0:break
	check(pa.x>=0,"actual native ranged hunting venue")
	if pa.x<0:result();return
	var aid:String=w.spawn("PIDGEY",pa,"MALE",false,[],true)
	var bid:String=w.spawn("CATERPIE",pb,"FEMALE",false,[],true)
	check(aid!="" and bid!="","actual predator and prey spawned")
	if aid=="" or bid=="":result();return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
	a.size_value=0.0;b.size_value=0.0
	a.hunger=55.0;a.thirst=60.0;a.energy=95.0;a.activity="rest"
	b.hunger=5.0;b.thirst=5.0;b.energy=95.0;b.activity="rest"
	w.individual.update_level(a,9)
	var unit=w.individual.unit(a);unit.learn_move("GUST",0);a.merge(unit.state,true)
	a.moves=a.moves.filter(func(m):return m.id=="GUST")
	w.individual.damage(b,int(b.hp)-1)
	check(not w.FoodSearch.water_first(w,a) and w.Birds.hunt_ready(w,a),"moderate thirst no longer prohibits higher-priority food")
	a.thirst=85.0
	check(not w.Birds.hunt_ready(w,a),"critical thirst still prevents ordinary hunt")
	a.thirst=60.0
	check(w.Realtime.native_ready(a) and w.Birds.hunt_tick(w,a),"real native Gust hunt starts")
	var dead_at:=-1;var paid:=0
	for i in range(2880):
		w.advance_realtime(w.Motor.DT)
		if not b.alive and dead_at<0:dead_at=w.minute
		paid=int(b.get("meat",{}).get("eaten_g",0))
		if dead_at>=0 and paid>0:break
	check(dead_at>=480 and not b.alive and b.get("meat",{}).get("killer","")==a.uid,"actual paid KO generates own carcass")
	var own_receipts:Array=w.recent_events("meat_eaten").filter(func(e):return e.uid==a.uid and e.data.get("source","")==b.uid)
	check(paid>0 and not own_receipts.is_empty(),"same hunter autonomously reaches and eats its actual kill")
	check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"physical carcass mass conserved")
	var restored=S.model("4,3")
	check(restored.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"actual feeding state restores")
	print("CARCASS_FOLLOW_QA death=",dead_at," eaten_g=",paid," minute=",w.minute," hunter_hunger=",a.hunger," own=",own_receipts," hunt_end=",w.recent_events("hunt_ended"))
	result()
