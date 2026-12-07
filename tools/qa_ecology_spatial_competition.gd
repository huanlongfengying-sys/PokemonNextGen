extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Games=preload("res://runtime/ecology/ecology_games.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func fixture(species:String)->Model:
	var w:=Model.new(); w.setup(); w.spatial_motion_enabled=true; w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear()
	var center:=Vector2i(15,38)
	for y in range(33,42):
		for x in range(8,24):
			var p:=Vector2i(x,y)
			if Games.chase_field(w,p) and w.walkable(p+Vector2i(3,0)) and w.walkable(p+Vector2i(0,2)):
				center=p; break
		if center!=Vector2i(15,38): break
	var gap:=3 if species=="BUTTERFREE" else 1
	for p in [center,center+Vector2i(gap,0)]:
		var uid:=w.spawn(species,p,"FEMALE")
		var a:Dictionary=w.animals[uid]
		a.activity="rest"; a.hunger=5; a.thirst=5; a.energy=98; a.entertainment=45; a.social=25; a.stress=0; a.nature="JOLLY"
	var ids:=w.animals.keys(); ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals[uid]; var other:String=ids[1] if uid==ids[0] else ids[0]
		a.relationships[other]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":420}
	return w
func positions_legal(w:Model)->bool:
	for a in w.animals.values():
		if not w.visible_body(a): continue
		var p:=Games.body_location(w,a)
		if Space.collision_count(w,a,p,true)>0: return false
	return true
func pp(a:Dictionary)->int:
	var n:=0
	for m in a.moves: n+=int(m.pp)
	return n
func game_case(mode:String,species:String)->void:
	var w:=fixture(species); var ids:=w.animals.keys(); ids.sort()
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	var label:=species+" "+mode
	check(positions_legal(w),label+" legal start")
	check(Leisure.start(w,a,mode),label+" invitation host")
	if a.leisure_id=="": return
	var s:Dictionary=w.activities[a.leisure_id]
	check(Leisure.join(w,s,b,"performer",Leisure.slot_for(w,s,b)) and Games.configure(w,s),label+" feasible real venue")
	if not s.has("game"): return
	var result:=Games.tick(w,s)
	check(result=="continue" and a.practice_minutes.is_empty() and b.practice_minutes.is_empty(),label+" no assembly rewards")
	var legal:=true; var actual_steps:=0; var restored:=false; var consistent:=true
	for i in range(36):
		var previous:Dictionary={}
		for uid in ids: previous[uid]=w.pos(w.animals[uid].cell)
		w.minute+=5; w.space_segments.clear(); result=Games.tick(w,s)
		for uid in ids:
			var now:Vector2i=w.pos(w.animals[uid].cell); var delta:=w.distance(previous[uid],now)
			if delta>1: legal=false
			if delta==1: actual_steps+=1
		if not positions_legal(w): legal=false
		if result=="continue" and s.game.phase!="assemble" and not restored:
			var copy:=Model.new(); copy.spatial_motion_enabled=true
			restored=copy.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
			if restored:
				var clone:Dictionary=copy.activities[s.id]
				copy.minute+=5; copy.space_segments.clear()
				var copy_result:=Games.tick(copy,clone)
				w.minute+=5; w.space_segments.clear(); result=Games.tick(w,s)
				consistent=result==copy_result and norm(w.snapshot())==norm(copy.snapshot())
		if result!="continue": break
	print("SPATIAL_GAME ",label," result=",result," steps=",actual_steps," game=",JSON.stringify(s.game))
	check(legal and actual_steps>0,label+" real bounded motion and half-body budget")
	check(restored and consistent,label+" deterministic live game reload")
	check(result=="complete",label+" real completion")
	if mode=="race":
		check(s.game.lanes.values().all(func(l):return l.step==5 and l.finished>=0),label+" both actual finish cells")
	else:
		check(s.game.rounds.size()==2 and w.events.filter(func(e):return e.kind=="chase_round").size()==2,label+" both roles completed")
func run()->void:
	var w:=fixture("BUTTERFREE"); var ids:=w.animals.keys(); ids.sort()
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	check(not Games.tag_reachable(w,a,b),"grounded flyers cannot claim an aerial tag")
	a.space_airborne=true; b.space_airborne=true; a.flight_level=0; b.flight_level=2
	check(not Games.tag_reachable(w,a,b),"different altitude does not count as a tag")
	b.flight_level=0
	check(Games.tag_reachable(w,a,b) and positions_legal(w),"same-height near tag respects actual physical clearance")
	a.space_airborne=false; b.space_airborne=false
	b.thirst=49.0
	check(not Games.chase_peer(w,a,b) and not Leisure.invite_chase(w,a,ids,"race"),"thirsty peer cannot be recruited for strenuous race")
	b.thirst=5.0
	var mix:=fixture("BUTTERFREE"); var mid:=mix.animals.keys(); mid.sort()
	var host:Dictionary=mix.animals[mid[0]]; var peer:Dictionary=mix.animals[mid[1]]
	var larva_id:=mix.spawn("CATERPIE",mix.pos(host.cell)+Vector2i(0,2),"MALE")
	var larva:Dictionary=mix.animals[larva_id]; larva.activity="rest"; larva.hunger=5; larva.thirst=5; larva.energy=95
	check(Leisure.start(mix,host,"chase"),"competitive session exists before automatic join")
	var group:Dictionary=mix.activities[host.leisure_id]
	check(not Leisure.join(mix,group,larva,"performer",Leisure.slot_for(mix,group,larva)),"incompatible movement type cannot invalidate a chase by joining")
	check(Leisure.join(mix,group,peer,"performer",Leisure.slot_for(mix,group,peer)) and Games.configure(mix,group),"compatible accepted peer can still assemble")
	var group_id:String=group.id
	Leisure.remove(mix,peer,"interrupted")
	var count_before:int=mix.totals.get("games_cancelled",{}).get("chase",0)
	Leisure.remove(mix,host,"interrupted")
	check(not mix.activities.has(group_id) and host.leisure_id=="" and peer.leisure_id=="" and count_before==1 and mix.totals.games_cancelled.chase==1,"urgent interruption releases whole game with exactly one cancellation")
	check(mix.events.filter(func(e):return e.kind=="game_cancelled" and e.data.session==group_id).size()==2,"both real participants receive interruption receipt")
	check(Combat.start(w,a.uid,b.uid),"actual spatial spar invitation chooses reachable two-body venue")
	var session_id:=w.duel_of(a.uid)
	if session_id!="":
		var pre:=pp(a)+pp(b)
		a.activity="rest"
		check(not Leisure.start(w,a,"hop"),"sparring actor cannot enter overlapping leisure session")
		var legal:=true; var saw_fight:=false
		for i in range(15):
			w.tick()
			if not positions_legal(w): legal=false
			if w.duels.has(session_id) and w.duels[session_id].phase=="fight": saw_fight=true
			if not w.duels.has(session_id): break
		check(legal and saw_fight,"spatial spar reaches actual grounded fight without collisions")
		check(int(w.totals.get("spar_completed",0))==1 and pp(a)+pp(b)<pre,"spatial spar completes with real PP expenditure")
	game_case("race","CATERPIE")
	game_case("race","BUTTERFREE")
	game_case("chase","BUTTERFREE")
	game_case("chase","CATERPIE")
	print("SPATIAL_COMPETITION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
