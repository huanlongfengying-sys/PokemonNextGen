extends "res://tools/qa_ecology_unified_motion.gd"
func advance(w:Model)->bool:
	var legal:=true
	for i in range(480):
		for a in w.animals.values():
			var before:=location(w,a)
			if a.has("rt_walk"): Motor.advance_walk(w,a)
			elif a.has("rt_space"): Motor.advance_space(w,a)
			elif a.has("rt_air"): Motor.recover_air(w,a)
			var after:=location(w,a)
			if before.distance_to(after)>Motor.TEST_MAX_PX*Motor.DT+0.02: legal=false
		w.rt_subtick+=1
	w.rt_subtick=0; w.minute+=5
	return legal
func bond(w:Model,a:Dictionary,b:Dictionary)->void:
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":180,"last_contact":w.minute}
	b.relationships[a.uid]={"affinity":80,"trust":80,"contact_minutes":180,"last_contact":w.minute}
func adult(w:Model,p:Vector2i)->Dictionary:
	var a:=add(w,"BUTTERFREE",p)
	if not a.is_empty():
		a.stage_age=1440; a.age=1440; a.nectar_eaten=50; a.social=85; a.entertainment=90
	return a
func social_case()->void:
	var w:=fixture(); w.minute=420
	var a:=add(w,"CATERPIE",Vector2i(10,30)); var b:=add(w,"CATERPIE",Vector2i(13,30))
	if a.is_empty() or b.is_empty(): check(false,"social fixtures"); return
	a.entertainment=30; a.social=35; b.entertainment=30; b.social=35
	w.Social.tick(w)
	check(a.play_partner==b.uid and a.has("rt_walk") and a.play_minutes==0 and b.play_minutes==0,"social invitation starts real travel without credit")
	check(clone(w)!=null,"social travel save")
	var legal:=true
	for i in range(16):
		legal=advance(w) and legal
		w.Social.tick(w,false)
		if w.totals.play_sessions>0: break
	check(legal and w.totals.play_sessions==1 and w.totals.play_minutes==20,"social contact after actual traversal")
func mission_case(cancel:bool)->void:
	var w:=fixture(); w.minute=1900
	var a:=adult(w,Vector2i(10,30)); var b:=adult(w,Vector2i(13,30))
	if a.is_empty() or b.is_empty(): check(false,"mission fixtures"); return
	bond(w,a,b)
	var id:=w.Tribes.create(w,a,b)
	check(id!="","real tribe created")
	if id=="": return
	var g:Dictionary=w.tribes[id]
	w.Tribes.elect(w,g); w.minute+=120; w.Tribes.elect(w,g)
	if g.leader=="": check(false,"real election"); return
	var leader:Dictionary=w.animals[g.leader]
	var r:Dictionary={}; var cost:=999
	for item in w.resources.values():
		var d:int=w.distance(w.pos(leader.cell),w.pos(item.cell))
		if item.kind=="flower" and d>=5 and d<cost: r=item; cost=d
	check(not r.is_empty() and w.Tribes.start_mission(w,g,"migration",r.id,[a.uid,b.uid],w.pos(r.cell)),"migration approved")
	if g.mission.is_empty(): return
	var old:Array=g.get("territory",leader.cell).duplicate()
	var slots:Dictionary=g.mission.slots.duplicate(true)
	w.Tribes.advance_mission(w,g)
	check(g.mission.watch==0 and (a.has("rt_space") or b.has("rt_space")),"migration queues without premature watch")
	check(clone(w)!=null,"migration moving save")
	if cancel:
		b.thirst=70
		w.Tribes.advance_mission(w,g)
		check(g.mission.is_empty() and g.get("territory",old)==old,"need cancels migration without moving territory")
		check(not a.has("rt_walk") and (not a.has("rt_space") or a.rt_space.returning) and (not b.has("rt_space") or b.rt_space.returning),"cancelled migration does not keep obsolete destination")
		return
	var legal:=true
	for i in range(24):
		legal=advance(w) and legal
		w.Tribes.advance_mission(w,g)
		if g.mission.is_empty(): break
	check(legal and g.mission.is_empty() and g.get("territory",[])==r.cell and a.cell==slots[a.uid] and b.cell==slots[b.uid],"migration only commits after both actual arrivals")
func courtship_case()->void:
	var w:=fixture(); w.minute=1900
	var a:=adult(w,Vector2i(10,30)); var b:=adult(w,Vector2i(13,30))
	if a.is_empty() or b.is_empty(): check(false,"courtship fixtures"); return
	b.gender="MALE"; bond(w,a,b)
	check(w.Courtship.ready(w,a) and w.Courtship.ready(w,b) and w.Courtship.plan(w,a,b),"courtship reserves two real branches")
	if a.courtship.is_empty(): return
	var tree:String=a.courtship.tree
	w.Courtship.tick(w)
	check(a.courtship.get("minutes",-1)==0 and b.courtship.get("minutes",-1)==0,"no courtship credit before arrival")
	var legal:=true; var saved:=false; var together:=false
	for i in range(24):
		if not saved and (a.has("rt_space") or b.has("rt_space")):
			saved=true; check(clone(w)!=null,"courtship in transit save")
		legal=advance(w) and legal
		w.Courtship.tick(w)
		if a.courtship.get("minutes",0)>0:
			together=a.attached==tree and b.attached==tree and w.branch_slot(a)!=w.branch_slot(b)
			if not together: legal=false
		if a.courtship.is_empty(): break
	check(legal and together,"courtship credit only at two distinct physical branches")
func game_case(mode:String,species:String)->void:
	var w:=fixture(); w.minute=420
	var a:=add(w,species,Vector2i(10,30)); var b:=add(w,species,Vector2i(10,32))
	if a.is_empty() or b.is_empty(): check(false,mode+" fixtures"); return
	a.entertainment=20; b.entertainment=20; bond(w,a,b)
	var tasks:bool=mode in w.Leisure.Tasks.MODES
	check(w.Leisure.start(w,a,mode),mode+" actual session created")
	if a.leisure_id=="": return
	var s:Dictionary=w.activities[a.leisure_id]
	check(w.Leisure.join(w,s,b,"performer",b.cell.duplicate()),mode+" peer joins")
	if b.leisure_id=="": return
	var configured:bool=w.Leisure.Tasks.configure(w,s) if tasks else w.Leisure.Games.configure(w,s)
	check(configured,mode+" legal layout")
	if not configured: return
	var result:String="continue"; var legal:=true; var saved:=false
	for i in range(36):
		result=w.Leisure.Tasks.tick(w,s,w.Leisure.MODES[mode]) if tasks else w.Leisure.Games.tick(w,s)
		if result!="continue": break
		if not saved and (a.has("rt_walk") or a.has("rt_space") or b.has("rt_walk") or b.has("rt_space")):
			saved=true; check(clone(w)!=null,mode+" moving save")
		legal=advance(w) and legal
	check(legal and result=="complete",mode+" completes through bounded actual movement")
	check(a.practice_minutes.get(mode,0)>0 and b.practice_minutes.get(mode,0)>0,mode+" actual participants earn practice")
func combat_case()->void:
	var w:=fixture(); w.minute=421
	var a:=add(w,"CATERPIE",Vector2i(10,30)); var b:=add(w,"CATERPIE",Vector2i(13,30))
	if a.is_empty() or b.is_empty(): check(false,"spar fixtures"); return
	bond(w,a,b)
	check(w.Combat.start(w,a.uid,b.uid),"spar accepted")
	var id:String=w.duel_of(a.uid)
	if id=="": return
	var session:Dictionary=w.duels[id]
	w.Combat.tick(w)
	check(session.phase=="assemble" and session.turn==0 and (a.has("rt_walk") or b.has("rt_walk")),"battle assembly travels before combat")
	check(clone(w)!=null,"battle assembly saved")
	var legal:=true
	for i in range(15):
		legal=advance(w) and legal
		w.Combat.tick(w)
		if session.phase=="realtime" or not w.duels.has(id): break
	check(legal and session.phase=="realtime" and a.cell==session.slots[0] and b.cell==session.slots[1],"real battle starts at physically occupied slots")
func carry_case()->void:
	var w:=fixture(); w.minute=420
	# Use actual canopy surplus at the hourly production boundary.
	w.Habitat.hourly(w)
	var a:Dictionary={}; var s:Dictionary={}
	for r in w.resources.values():
		if r.kind!="leaf" or r.stock!=1: continue
		var p:=w.pos(r.cell)
		if not w.walkable(p): continue
		a=add(w,"CATERPIE",p)
		if a.is_empty(): continue
		a.entertainment=20
		if w.Leisure.start(w,a,"leaf_collect"):
			s=w.activities[a.leisure_id]
			if w.Leisure.Tasks.configure(w,s) and w.pos(s.task.goal)!=p: break
			w.Leisure.remove(w,a)
		w.animals.erase(a.uid); a={}; s={}
	check(not a.is_empty() and not s.is_empty(),"leaf carry actual venue")
	if a.is_empty() or s.is_empty(): return
	var r:Dictionary=w.resources[s.task.token]; var tree:Dictionary=w.resources[s.task.tree]
	var before:int=tree.get("nest",{}).get("materials",0)
	var result:String="continue"; var moving:=false; var legal:=true
	for i in range(36):
		result=w.Leisure.Tasks.tick(w,s,w.Leisure.MODES[s.mode])
		if result!="continue": break
		if not moving and r.get("carrier","")==a.uid and a.has("rt_walk"):
			moving=true; check(clone(w)!=null,"carry route save with unique leaf")
		legal=advance(w) and legal
		if r.get("carrier","")==a.uid and r.cell!=a.cell: legal=false
	check(legal and moving and result=="complete" and r.stock==0 and r.get("carrier","")=="" and int(tree.get("nest",{}).get("materials",0))==before+1,"leaf follows actual body then deposits exactly once")
func run()->void:
	social_case(); mission_case(false); mission_case(true); courtship_case()
	game_case("chase","CATERPIE"); game_case("race","BUTTERFREE"); game_case("formation_flight","BUTTERFREE")
	combat_case(); carry_case()
	print("MOTION_SESSIONS_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
