extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func fixture()->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear(); w.minute=420
	w.player_perception_enabled=true
	for r in w.resources.values(): r.occupants.clear()
	return w
func larva(w:Model,p:Vector2i)->Dictionary:
	var uid:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
	if uid=="": return {}
	var a:Dictionary=w.animals[uid]; a.size_value=0.5; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.hp=Vitals.maximum(a); a.hp_residual=0.0; a.stress=0.0; a.activity="rest"
	var unit=w.individual.unit(a); unit.learn_move("TACKLE",0); a.merge(unit.state,true)
	return a
func clone(w:Model)->Model:
	var c:=Model.new(); c.spatial_motion_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
	c.player_perception_enabled=w.player_perception_enabled
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func events(w:Model,kind:String,uid:String="")->Array:
	return w.events.filter(func(e):return e.kind==kind and (uid=="" or e.uid==uid))
func run()->void:
	var w:=fixture()
	var a:Dictionary={}; var refuge:Dictionary={}; var threat:=Vector2i(-1,-1); var previous:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="grass": continue
		for d in w.DIRS:
			var g:=w.pos(r.cell); var p:=g+d; var t:=g+d*3; var prev:=g+d*4
			if not w.walkable(p) or not w.walkable(t) or not w.walkable(prev): continue
			a=larva(w,p)
			if a.is_empty(): continue
			if not w.Habitat.fits_grass(a) or not Motor.clear(w,a,Vector2(p)*32,Vector2(g)*32):
				w.animals.erase(a.uid); a={}; continue
			refuge=r; threat=t; previous=prev; break
		if not a.is_empty(): break
	check(not a.is_empty(),"actual reachable original grass entity")
	if a.is_empty(): quit(1); return
	var uid:String=a.uid; var origin:=Motor.point(a)
	w.player_obstacle=threat; w.notice_player_step(previous,threat)
	check(w.Defense.active(a) and not w.Defense.concealed(w,a),"approaching player detected without fake arrival")
	w.Defense.tick(w,a)
	check(a.has("rt_walk") and Motor.point(a)==origin and w.Defense.occupant(w,refuge.id)=="","refuge approach queues actual movement, not teleport")
	w.advance_realtime(0.3)
	check(Motor.point(a).distance_to(origin)>0 and not w.Defense.concealed(w,a),"actual continuous crawling before concealment")
	var c:=clone(w)
	check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"escape state and in-flight save restore")
	if c!=null:
		c.player_obstacle=w.player_obstacle
		w.advance_realtime(0.1); c.advance_realtime(0.1)
		check(norm(c.snapshot())==norm(w.snapshot()),"same player and saved escape route continue deterministically")
	for i in range(350):
		w.advance_realtime(0.1)
		if w.Defense.concealed(w,a): break
	print("REFUGE actual=",w.Defense.concealed(w,a)," cell=",a.cell," source=",refuge.id," state=",a.get("defense",{}))
	check(w.Defense.concealed(w,a) and w.Defense.occupant(w,a.defense.refuge)==uid and events(w,"refuge_entered",uid).size()==1,"arrived refuge has one real occupant and one entry")
	if w.Defense.concealed(w,a):
		check(not w.Defense.detectable(w,threat,a) and w.Defense.detectable(w,w.pos(a.cell)+Vector2i.RIGHT,a),"distant visual concealment, adjacent search remains possible")
		check(clone(w)!=null,"hidden animal survives unified snapshot")
		check(w.Defense.claimed(w,a.defense.refuge,"other"),"second creature cannot claim occupied grass")
		var bad:=w.snapshot(); bad.animals[uid].defense.refuge="missing"
		check(not w.restore(bad),"forged missing refuge rejected")
	w.player_obstacle=Vector2i(-1,-1); w.player_previous=Vector2i(-1,-1)
	for i in range(250):
		w.advance_realtime(0.1)
		if not w.Defense.active(a): break
	check(not w.Defense.active(a) and not w.Defense.concealed(w,a),"safe after bounded threat absence, normal life resumes")
	# A boxed ground larva may counter a confirmed hostile contact. Trees are
	# physical blockers in this isolated fixture, not production mutations.
	w=fixture(); var p:=Vector2i(10,42); var q:=p+Vector2i.RIGHT
	for i in range(4):
		var block:Array=[p+Vector2i.LEFT,p+Vector2i.UP,p+Vector2i.DOWN,q+Vector2i.RIGHT]
		w.add_resource("tree:%02d"%(90+i),"tree",block[i],240)
	w._rebuild_geometry()
	a=larva(w,p); var b:=larva(w,q)
	check(not a.is_empty() and not b.is_empty(),"trapped counterattack physical fixture")
	if a.is_empty() or b.is_empty(): quit(1); return
	uid=a.uid; var before:int=b.hp; var entertainment:float=a.entertainment
	check(not w.Combat.start_defense(w,a.uid,b.uid),"no counter without hostile hit evidence")
	check(w.hit(b,a,1,false,{"hostile":true}) and w.Defense.active(a),"confirmed hostile damage creates genuine threat")
	w.Defense.tick(w,a)
	var id:=w.duel_of(a.uid)
	check(id!="" and w.duels[id].get("defender")==a.uid and a.defense.countered,"no safe exit selects single defensive Tackle")
	if id!="":
		check(clone(w)!=null,"counter session and evidence persist")
		for i in range(260):
			w.advance_realtime(0.1)
			if w.duel_of(a.uid)=="": break
		var releases:=events(w,"rt_move_released",a.uid); var actions:=events(w,"battle_action",a.uid)
		print("COUNTER hp=",before," -> ",b.hp," release=",releases," actions=",actions)
		check(releases.size()==1 and actions.size()==1 and events(w,"rt_move_released",b.uid).is_empty(),"one paid defensive release, no forced opposing attack")
		check(b.hp<before and actions.size()==1 and actions[0].data.effect=="damage","real swept collision deals actual damage")
		check(w.totals.get("spar_completed",0)==0 and a.entertainment<=entertainment and events(w,"defense_counter_ended",a.uid).size()==1,"defense no friendly sparring rewards")
		check(clone(w)!=null,"settled defensive result persists")
	print("DEFENSE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
