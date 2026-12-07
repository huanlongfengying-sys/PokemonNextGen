extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Dynamics=preload("res://runtime/ecology/ecology_body_dynamics.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
const Games=preload("res://runtime/ecology/ecology_games.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func fixture()->Model:
	var w:=Model.new(); w.setup(); w.animals.clear(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	return w
func add_actor(w:Model,species:String,p:Vector2i,q:float)->Dictionary:
	var id:=w.spawn(species,p,"FEMALE",false,[],true)
	var a:Dictionary=w.animals[id]; a.size_value=q; a.activity="rest"; a.hunger=5; a.thirst=5; a.energy=98; a.entertainment=45; a.social=25; a.stress=0; a.nature="JOLLY"; return a
func partner(w:Model,a:Dictionary,b:Dictionary)->void:
	a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}
	b.relationships[a.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}
func find_pair(w:Model,species:String)->Array:
	var a:Dictionary={"uid":"probe:a","species_id":species,"size_value":1.0,"is_egg":false,"attached":""}
	var b:Dictionary=a.duplicate(); b.uid="probe:b"; b.size_value=0.0
	for y in range(31,43):
		for x in range(6,26):
			var p:=Vector2i(x,y); var q:=p+Vector2i.RIGHT*Combat.spacing(a,b,Vector2i.RIGHT)
			if q.x>=29 or not Space.landing_clear(w,a,p) or not Space.landing_clear(w,b,q) or not Space.landing_clear(w,b,q+Vector2i.RIGHT): continue
			if Space.overlaps(a,Vector3(p.x*32,p.y*32,0),b,Vector3(q.x*32,q.y*32,0)): continue
			return [p,q]
	return []
func pp(a:Dictionary,id:String)->int:
	for m in a.moves:
		if m.id==id: return int(m.pp)
	return -1
func hit_case(big_attacker:bool,blocked:bool,species:String,move:String)->void:
	var w:=fixture(); var p:=find_pair(w,species)
	if p.is_empty(): check(false,"legal size combat fixture"); return
	var a:=add_actor(w,species,p[0],1.0 if big_attacker else 0.0)
	var b:=add_actor(w,species,p[1],0.0 if big_attacker else 1.0)
	# Explicit controlled stats and learned move, never grant a hit or PP refund.
	a.iv.SPEED=31; b.iv.SPEED=0; partner(w,a,b)
	var unit=w.individual.unit(a); unit.learn_move(move,0); a.merge(unit.state,true)
	var label:=species+" "+move+" "+("large" if big_attacker else "small")+" blocked="+str(blocked)
	check(Combat.start(w,a.uid,b.uid),label+" genuine invitation")
	var id:=w.duel_of(a.uid)
	if id=="": return
	for i in range(12):
		w.minute+=5; w.space_segments.clear(); Combat.tick(w)
		if not w.duels.has(id) or w.duels[id].phase=="fight": break
	if not w.duels.has(id) or w.duels[id].phase!="fight": check(false,label+" actual rendezvous"); return
	var s:Dictionary=w.duels[id]; check(s.first==a.uid,label+" faster real actor starts")
	if s.first!=a.uid: return
	var before:Vector2i=w.pos(b.cell); var dir:Vector2i=(before-w.pos(a.cell)).sign()
	if blocked: w.player_obstacle=before+dir
	var hp:int=b.hp; var oldpp:=pp(a,move)
	w.minute+=5; w.space_segments.clear()
	var result:=Combat.turn(w,s,a,b,move)
	var actions:Array=w.events.filter(func(e):return e.kind=="battle_action")
	var receipt:Dictionary=actions.back().data if not actions.is_empty() else {}
	print("SIZE_HIT ",label," ",JSON.stringify(receipt))
	check(result and hp>b.hp and oldpp-pp(a,move)==1 and hp-b.hp==int(receipt.get("damage",0)),label+" actual HP PP transaction")
	var k:Dictionary=receipt.get("knockback",{})
	var expected:="blocked" if blocked else "displaced" if big_attacker else "resisted"
	check(k.get("result")==expected and w.pos(b.cell)==(before+dir if expected=="displaced" else before),label+" physical mass response changes actual coordinates only when legal")
	check(not Combat.turn(w,s,a,b,move),label+" duplicate action rejected")
	var copy:=Model.new(); copy.spatial_motion_enabled=true
	var snap:=w.snapshot(); var ok:=copy.restore(JSON.parse_string(JSON.stringify(snap)))
	check(ok,label+" save validates real impulse receipt")
	if ok:
		var bad:=snap.duplicate(true)
		for e in bad.events:
			if e.kind=="battle_action" and e.data.has("knockback"): e.data.knockback.to=[0,0]
		check(not copy.restore(bad) and norm(copy.snapshot())==norm(snap),label+" forged displacement rejected transactionally")
		w.player_obstacle=Vector2i(-1,-1); w.tick(); copy.tick()
		check(norm(w.snapshot())==norm(copy.snapshot()),label+" reassembly or continuation deterministic")
func race_case()->void:
	var w:=fixture(); var p:=find_pair(w,"CATERPIE")
	var a:=add_actor(w,"CATERPIE",p[0],0.0); var b:=add_actor(w,"CATERPIE",p[1],1.0); partner(w,a,b)
	# Same speed genes and environment; only body inertia changes starting acceleration.
	b.iv=a.iv.duplicate(true); b.ev=a.ev.duplicate(true); b.nature=a.nature
	check(Leisure.start(w,a,"race"),"extreme bodies accept actual race")
	if a.leisure_id=="": return
	var s:Dictionary=w.activities[a.leisure_id]
	check(Leisure.join(w,s,b,"performer",Leisure.slot_for(w,s,b)) and Games.configure(w,s),"race selects real enlarged lanes")
	if not s.has("game"): return
	var result:="continue"; var legal:=true; var first:=false; var reload:=false
	for i in range(40):
		var x:Vector2i=w.pos(a.cell); var y:Vector2i=w.pos(b.cell)
		w.minute+=5; w.space_segments.clear(); result=Games.tick(w,s)
		if w.distance(x,w.pos(a.cell))>1 or w.distance(y,w.pos(b.cell))>1: legal=false
		for actor in [a,b]:
			if Space.collision_count(w,actor,Games.body_location(w,actor),true)>0: legal=false
		if s.game.phase=="race" and s.game.lanes[a.uid].has("motor") and not first:
			first=true
			check(float(s.game.lanes[a.uid].credit)>float(s.game.lanes[b.uid].credit),"same-stat small body gains actual start distance credit faster")
			var copy:=Model.new(); copy.spatial_motion_enabled=true; reload=copy.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
			if reload:
				var bad:=w.snapshot(); bad.activities[s.id].game.lanes[a.uid].motor=[4,0]
				check(not copy.restore(bad),"invalid persistent velocity rejected")
		if result!="continue": break
	print("SIZE_RACE ",result," ",JSON.stringify(s.game))
	check(first and reload and legal and result=="complete","extreme race finishes via legal actual steps and saves motor state")
func run()->void:
	var small:Dictionary={"size_value":0.0}; var big:Dictionary={"size_value":1.0}
	check(Dynamics.speed_fraction(548)==1.0 and Dynamics.speed_fraction(200)<Dynamics.speed_fraction(548) and Dynamics.speed_fraction(0)==0,"548 cap preserved without choosing px/s")
	check(Dynamics.advance(small,Vector2.ZERO,Vector2.RIGHT,0.25).x>Dynamics.advance(big,Vector2.ZERO,Vector2.RIGHT,0.25).x,"small body accelerates faster for the same target speed")
	check(Dynamics.advance(small,Vector2.RIGHT,Vector2.ZERO,0.25).length()<Dynamics.advance(big,Vector2.RIGHT,Vector2.ZERO,0.25).length(),"large body requires longer braking")
	check(Dynamics.advance(small,Vector2.RIGHT,Vector2.UP,0.25).y<Dynamics.advance(big,Vector2.RIGHT,Vector2.UP,0.25).y,"mass affects directional acceleration")
	check(Dynamics.displacement(small,1.0)>Dynamics.displacement(big,1.0),"same impulse yields different integrated displacement")
	hit_case(true,false,"CATERPIE","TACKLE"); hit_case(false,false,"CATERPIE","TACKLE"); hit_case(true,true,"CATERPIE","TACKLE")
	hit_case(true,false,"BUTTERFREE","GUST")
	race_case()
	print("SIZE_DYNAMICS_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
