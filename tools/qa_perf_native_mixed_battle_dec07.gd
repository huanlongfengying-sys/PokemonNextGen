extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	w.set_meta("native_ground_run",true)
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal native world")
	var requests:Array=[]
	for actor in w.animals.values():
		if not w.Profiles.mobile(actor) or not w.visible_body(actor) or actor.attached!="" or w.Profiles.aquatic_resident(actor):continue
		var cell:Vector2i=w.pos(actor.cell);var goals:Array=[]
		for direction in w.DIRS:
			if w.walkable(cell+direction):goals.append(cell+direction)
		requests.append({"uid":actor.uid,"goals":goals,"activity":"seek_play"})
	var admitted:Array=w.Motor.queue_ground_ordered(w,requests)
	check(admitted.size()>=100,"dense ordinary walkers admitted")
	var prototype:Dictionary={}
	for a in w.animals.values():
		if a.species_id=="PIKACHU":prototype=a.duplicate(true);prototype.uid="qa_probe";prototype.size_value=1.0;break
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-12,game.cell.y+13):
		for x in range(game.cell.x-12,game.cell.x+13):
			var q:=Vector2i(x,y)
			if not w.inside(q) or q.x<3 or q.y<3 or w.distance(q,game.cell)<4:continue
			var ok:=true
			for yy in range(4):
				for xx in range(4):
					var c:=q+Vector2i(xx,yy)
					if not w.inside(c) or not w.walkable(c) or not w.SpatialMotion.player_clear(w,c,c) or (not prototype.is_empty() and not w.SpatialMotion.landing_clear(w,prototype,c)) or w.region_id(c)!=w.region_id(q):ok=false;break
				if not ok:break
			if ok:p=q;break
		if p.x>=0:break
	check(p.x>=0,"16 legal combat positions")
	if p.x<0:result();return
	var ids:Array=[];var starts:Dictionary={};var paths:Dictionary={};var prior:Dictionary={}
	for y in range(4):
		for x in range(4):
			var species:String=["PIKACHU","RATTATA","PIKACHU","RATTATA"][(x+y)%4]
			var dest:=p+Vector2i(x,y)
			var uid:String=w.spawn(species,dest,"FEMALE" if (x+y)%2==0 else "MALE",false,[],true)
			if uid=="":print("SPAWN FAIL ",species," ",dest);continue
			var a:Dictionary=w.animals[uid]
			w.individual.update_level(a,25)
			var u=w.individual.unit(a);var move:String="THUNDERSHOCK" if species=="PIKACHU" else "TACKLE"
			u.learn_move(move,0);a.merge(u.state,true);a.moves=[w.Realtime.pp_entry(a,move).duplicate(true)]
			a.size_value=0.5;a.activity="rest";a.hunger=5;a.thirst=5;a.energy=98;a.stress=0;a.social=20;a.sleep_pressure=0
			ids.append(uid);starts[uid]=w.Motor.point(a);prior[uid]=starts[uid];paths[uid]=0.0
			print("SPAWN ",species," desired ",dest," actual ",a.cell," volume ",w.SpatialMotion.volume(a))
	check(ids.size()==16,"sixteen actual native learned actors")
	if ids.size()!=16:result();return
	var edges:=0
	for i in range(ids.size()):
		for j in range(i+1,ids.size()):
			if not w.Combat.legal_spacing(w.animals[ids[i]],w.animals[ids[j]],w.pos(w.animals[ids[j]].cell)-w.pos(w.animals[ids[i]].cell),false):continue
			if w.hit(w.animals[ids[i]],w.animals[ids[j]],1,false,{"hostile":true}):edges+=1
	print("MASS_LAYOUT ",starts," edges ",edges)
	check(edges>=15 and w.Realtime.Group.connected(ids,w.Realtime.Group.conflict_edges(w,ids)),"real connected hostility receipts")
	check(w.Realtime.Group.start_hostile(w,ids),"one sixteen-member mixed fight")
	var sid:String=w.duel_of(ids[0])
	if sid=="":result();return
	var s:Dictionary=w.duels[sid]
	var original_links:Dictionary=w.Realtime.Group.adjacency(s)
	var baseline_world=clone(w);var native_world=clone(w)
	check(baseline_world!=null and native_world!=null,"paired active-fight transient snapshots")
	if baseline_world==null or native_world==null:result();return
	baseline_world.set_meta("native_ground_run",false);native_world.set_meta("native_ground_run",true)
	var all_legal:=true;var unique_targets:Dictionary={};var unique_attackers:Dictionary={};var hits:=0;var plan_count:=0;var restored:=false
	var begin:=Time.get_ticks_usec();var steps:=0
	for i in range(540):
		w.advance_realtime(w.Motor.DT);steps+=1
		if w.duels.has(sid):
			for uid in ids:
				var a:Dictionary=w.animals[uid];var m:Dictionary=s.rt.motors[uid]
				var cur:Vector2=w.Motor.point(a);paths[uid]+=cur.distance_to(prior[uid]);prior[uid]=cur
				if not m.opponent in original_links[uid]:all_legal=false
				if m.has("tactical_plan"):plan_count+=1
			if i==90:restored=clone(w)!=null
		if not w.duels.has(sid):break
	for row in w.events:
		if row.kind=="hit" and row.data.get("session")==sid and row.data.has("rt"):
			hits+=1;unique_targets[row.uid]=true;unique_attackers[row.data.attacker]=true
			if row.uid not in original_links.get(row.data.attacker,[]):all_legal=false
	var changes:Array=w.events.filter(func(e):return e.kind=="combat_target_changed" and e.data.get("session")==sid)
	var movers:=0;var travel:=0.0
	for uid in paths:
		if paths[uid]>16.0:movers+=1
		travel+=paths[uid]
	print("MASS_BATTLE_METRICS count=",ids.size()," edges=",edges," ticks=",steps," hits=",hits," attackers=",unique_attackers.size()," targets=",unique_targets.size()," switched=",changes.size()," movers=",movers," total_travel=",travel," plan_ticks=",plan_count," ms=",(Time.get_ticks_usec()-begin)/1000.0)
	check(all_legal,"no fabricated hostility or damage to non-opposing actor")
	check(unique_attackers.size()>=4 and unique_targets.size()>=4 and hits>=6,"multiple independent combatants hit distinct real opponents")
	check(changes.size()>=1,"autonomous target reassignment")
	check(movers>=8 and plan_count>=30,"multiple actors perform physical tactical paths")
	check(restored,"active mass-fight snapshot restores")
	check(clone(w)!=null,"final canonical world snapshot")
	print("NATIVE_MIXED_ACTORS ",w.get_meta("native_ground_run_actors",0))
	check(int(w.get_meta("native_ground_run_actors",0))>=100,"native ordinary movement during group battle")
	var exact:bool=true
	for sample in range(16):
		baseline_world.advance_realtime(0.5);native_world.advance_realtime(0.5)
		var original:Dictionary=baseline_world.snapshot();var candidate:Dictionary=native_world.snapshot()
		if original!=candidate or baseline_world.rt_subtick!=native_world.rt_subtick:
			print("NATIVE_MIXED_DIFF sample=",sample)
			for key in original:
				if original[key]!=candidate.get(key):print("NATIVE_MIXED_DIFF_KEY ",key)
			exact=false;break
	check(exact and int(native_world.get_meta("native_ground_run_actors",0))>=100,"480 mixed-combat fixed steps and 16 exact snapshots with native walkers")
	game.queue_free();await process_frame;result()

