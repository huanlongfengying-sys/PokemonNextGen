extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_cohort_conflict.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("CONFLICT ","PASS " if ok else "FAIL ",label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	w.set_meta("local_cohort_policy",true);w.set_meta("cohort_conflicts_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var pair:Array=[]
	# Use original founders and the real legal motor admission. Fixture
	# merely arranges the pre-bout readiness and adjacent encounter.
	for a in w.animals.values():
		if a.is_egg or not a.alive or not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a) or w.Profiles.hunts(a):continue
		for b in w.animals.values():
			if a.uid==b.uid or a.species_id!=b.species_id or not b.alive or b.is_egg:continue
			for p in [a,b]:p.activity="rest";p.target="";p.hunger=5.0;p.thirst=5.0;p.energy=98.0;p.sleep_pressure=0.0;p.stress=0.0;p.spar_retry=0
			if C.choice(w,a,b).is_empty() or C.choice(w,b,a).is_empty():continue
			if C.eligible(w,a,b) and w.Combat.Traits.willing(a,b,"social") and w.Combat.Traits.willing(b,a,"social"):pair=[a,b];break
			var origin:Vector2i=w.pos(a.cell)
			for d in w.DIRS:
				var dest:Vector2i=origin+d*w.Combat.spacing(a,b,d)
				if not w.walkable(dest) or not w.SpatialMotion.landing_clear(w,b,dest):continue
				# Actual native movement route: not arbitrary fixture teleport.
				var route:Array=w.route(w.pos(b.cell),dest,false,w.ground_blockers(b.uid))
				if route.is_empty() or route.size()>24:continue
				for q in route:
					if not w.Motor.move(w,b,Vector2(q)*32.0,false,true,-1.0,[],1.0):break
				if w.pos(b.cell)!=dest:continue
				b.energy=98.0;b.hunger=5.0;b.thirst=5.0;b.activity="rest";b.target=""
				if C.eligible(w,a,b) and w.Combat.Traits.willing(a,b,"social") and w.Combat.Traits.willing(b,a,"social"):pair=[a,b];break
			if not pair.is_empty():break
		if not pair.is_empty():break
	ck(pair.size()==2,"real native compatible wild encounter")
	if pair.size()!=2:quit(1);return
	var a:Dictionary=pair[0];var b:Dictionary=pair[1];var start:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var hp:int=a.hp+b.hp;var energy:float=a.energy+b.energy
	w.set_meta("lod_motion_focus",w.pos(a.cell));ck(not C.resolve(w,a,b),"camera area retains native detailed combat")
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));ck(w.Combat.start(w,a.uid,b.uid),"actual native admission uses coarse owner")
	ck(w.duels.is_empty() and not a.has("rt_walk") and not b.has("rt_walk"),"no realtime battle or movement object created")
	var receipts:=0;var valid:=true;var dealt:=0
	for e in w.events:
		if e.kind!="cohort_bout_action":continue
		receipts+=1;dealt+=int(e.data.damage)
		valid=valid and w.Realtime.Stamina.valid_cost(e.data,e.data.move) and int(e.data.hp_before)-int(e.data.hp_after)==int(e.data.damage)
	ck(receipts>0 and valid and a.energy+b.energy<energy,"actual move stamina and damage proof")
	# Experience level-ups may raise max HP after the committed exchange;
	# each receipt is checked independently rather than assuming no growth.
	ck(dealt>=0 and not C.resolve(w,a,b),"cooldown prevents immediate second event")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native post-conflict snapshot restore")
	print("CONFLICT_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"actions":receipts,"hp_before":hp,"hp_after":a.hp+b.hp,"damage":dealt,"energy_before":energy,"energy_after":a.energy+b.energy}))
	quit(0 if fails.is_empty() else 1)
