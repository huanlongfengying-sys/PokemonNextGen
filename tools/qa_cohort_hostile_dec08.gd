extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_cohort_conflict.gd")
var checks:=0;var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("HOSTILE ","PASS " if ok else "FAIL ",label)
func run():
	var region:="7,5";var w:=S.create_at_epoch(region,480*96)
	if w==null:quit(2);return
	w.set_meta("cohort_conflicts_enabled",true);w.set_meta("local_cohort_policy",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var at:=Vector2i(-1,-1)
	for y in range(8,w.map_height-8):
		for x in range(8,w.map_width-8):
			var q:=Vector2i(x,y);var legal:=true
			for dy in range(-2,3):
				for dx in range(-2,5):
					if not w.walkable(q+Vector2i(dx,dy)):legal=false
			if legal and w.animals.values().any(func(p):return w.distance(q,w.pos(p.cell))<20):legal=false
			if legal:at=q;break
		if at.x>=0:break
	if at.x<0:quit(2);return
	var aid:=w.spawn("PIDGEY",at,"MALE",false,[],true);var bid:=w.spawn("CATERPIE",at+Vector2i(2,0),"FEMALE",false,[],true)
	ck(aid!="" and bid!="","legal native actors")
	if aid=="" or bid=="":quit(1);return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
	a.size_value=0.0;b.size_value=0.0;a.hunger=80.0;a.energy=85.0;a.thirst=5.0;a.activity="rest";b.energy=90.0;b.hunger=5.0;b.thirst=5.0;b.activity="rest"
	w.individual.damage(b,int(b.hp)-1)
	ck(w.individual.update_level(a,9),"native species level and real learned move")
	var unit=w.individual.unit(a);unit.learn_move("GUST",0);a.merge(unit.state,true);a.moves=a.moves.filter(func(m):return m.id=="GUST")
	# Fixture places the prey on a legal native contact stand before the
	# encounter, not during it. No speculative travel or generated damage.
	for d in w.DIRS:
		var q:=w.pos(a.cell)+d*w.Combat.spacing(a,b,d)
		if w.SpatialMotion.landing_clear(w,b,q):b.cell=w.xy(q);b.rt_position=w.Motor.pack(Vector2(q*32));break
	ck(w.Profiles.prey_for(a,b) and w.Birds.hunt_ready(w,a),"natural edible prey and hungry viable hunter")
	ck(S.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"fixture itself satisfies formal founder/namespace restore")
	var before:float=a.energy;var prior_hp:int=b.hp
	ck(w.Birds.hunt_tick(w,a),"native hunger initiates actual pursuit")
	for i in range(18):
		if not b.alive:break
		w.advance_realtime(float(w.realtime_clock_steps())*w.Motor.DT)
		if a.has("bird_hunt") and w.duel_of(a.uid)=="":w.Birds.hunt_tick(w,a)
	var actions:Array=w.events.filter(func(e):return e.kind=="cohort_bout_action" and e.uid==aid)
	ck(not actions.is_empty(),"native hunt contact selected cohort event owner")
	ck(a.energy<before and actions.all(func(e):return w.Realtime.Stamina.valid_cost(e.data,e.data.move)),"every attack paid authentic stamina")
	ck(not b.alive and b.hp==0 and b.has("meat") and b.meat.killer==aid and b.meat.cause=="predation","actual final damage creates finite carcass")
	ck(w.duels.is_empty() and not a.has("bird_hunt"),"no realtime battle object or dangling hunt")
	ck(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"mass conserved")
	ck(S.restore_native(region,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native restore after hostile event")
	print("HOSTILE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actions":actions.size(),"hp_before":prior_hp,"hp_after":b.hp,"energy_before":before,"energy_after":a.energy,"deaths":w.totals.deaths}))
	quit(0 if failures.is_empty() else 1)
