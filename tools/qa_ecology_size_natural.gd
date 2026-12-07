extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Store=preload("res://runtime/realtime_save.gd")
func _initialize()->void: call_deferred("run")
func stock(w,kind:String)->int:
	var n:=0
	for r in w.resources.values():
		if r.kind==kind: n+=int(r.stock)
	return n
func source_hash()->String:
	var paths:Array[String]=["res://runtime/pokemon_individual.gd","res://runtime/pokemon_catalog.gd","res://tools/qa_ecology_size_natural.gd"]
	for base in ["res://runtime/ecology/","res://runtime/ecology/data/"]:
		for file in DirAccess.get_files_at(base):
			if file.ends_with(".gd") or file.ends_with(".json"): paths.append(base+file)
	paths.sort(); var signature:=""
	for p in paths: signature+=p+":"+FileAccess.get_sha256(p)+"\n"
	return signature.sha256_text()
func continuity(w:Model)->bool:
	var original:=w.snapshot(); var copy:=Model.new(); copy.spatial_motion_enabled=true
	if not copy.restore(JSON.parse_string(JSON.stringify(original))): return false
	w.tick(); copy.tick()
	var same:=JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(copy.snapshot())),"",true)
	# Speculative comparison in this isolated QA owner only. Restore the exact
	# milestone, so the continuation never gains an uncounted five minutes.
	return w.restore(original) and same
func run()->void:
	var args:=OS.get_cmdline_user_args(); var seed_value:=int(args[0]) if args.size()>0 else 20261203; var days:=int(args[1]) if args.size()>1 else 5
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.setup(seed_value)
	if not w.initialized: print("INITIAL SETUP FAILED"); quit(2); return
	var extremes:Dictionary={}
	if "extremes" in args:
		# Deliberately seeded extremes are a controlled cohort, not evidence
		# of naturally rolling exactly 0 or 1. Everything after placement is autonomous.
		for q in [0.0,1.0]:
			var placed:=false
			for y in range(24,40,3):
				for x in range(6,28,3):
					var p:=Vector2i(x,y)
					if not w.walkable(p): continue
					var a:Dictionary={"uid":"preview","species_id":"CATERPIE","is_egg":false,"size_value":q}
					if not Space.landing_clear(w,a,p): continue
					var uid:=w.spawn("CATERPIE",p,"FEMALE" if q==0.0 else "MALE")
					if uid=="": continue
					w.animals[uid].size_value=q; extremes[uid]=q; placed=true; break
				if placed: break
			if not placed: print("EXTREME PLACEMENT FAILED"); quit(2); return
	var leaves:=stock(w,"tree"); var nectar:=stock(w,"flower"); var water:=stock(w,"water")
	var severe:=0; var invalid:=0; var overlap:=0; var overload:=0; var stage_seen:Dictionary={}; var identities:Dictionary={}; var wall:=Time.get_ticks_msec(); var severe_seen:Dictionary={}
	var trace:bool="trace" in args
	var journal:RefCounted=null; var journal_name:=""; var stop_day:=0; var begin:=0; var completed:Dictionary={}; var milestones:Dictionary={}; var last_event:=w.minute
	for arg in args:
		if arg.begins_with("journal="): journal_name=arg.substr(8)
		if arg.begins_with("stop="): stop_day=int(arg.substr(5))
	if (journal_name!="" and (not journal_name.begins_with("qa_size_") or not journal_name.is_valid_filename())) or (stop_day!=0 and (journal_name=="" or stop_day<0 or stop_day%5!=0 or stop_day>=days)):
		print("INVALID ISOLATED JOURNAL ARGUMENT"); quit(2); return
	var signature:=source_hash()
	if journal_name!="":
		journal=Store.new("res://"+journal_name+".json")
		for entry in journal.candidates():
			var s:Dictionary=entry.state
			if s.get("hash")!=signature or s.get("seed")!=seed_value or s.get("days")!=days or s.get("extremes")!=extremes: continue
			if not w.restore(s.get("world")): continue
			begin=int(s.tick); leaves=int(s.leaves); nectar=int(s.nectar); water=int(s.water)
			severe=int(s.severe); invalid=int(s.invalid); overlap=int(s.overlap); overload=int(s.overload); stage_seen=s.stage_seen; identities=s.identities; severe_seen=s.severe_seen
			completed=s.completed; milestones=s.milestones; last_event=int(s.last_event); journal.adopt(entry)
			print("SIZE_RESUME tick=",begin," minute=",w.minute," hash=",signature); break
		if begin==0 and journal.has_history(): print("SIZE_JOURNAL_INCOMPATIBLE; refusing to mix source or overwrite history"); quit(2); return
	for tick in range(begin,days*288):
		var old:Dictionary={}
		for a in w.animals.values():
			if a.alive: old[a.uid]={"cell":a.cell.duplicate(),"species":a.species_id,"attached":a.attached,"egg":a.is_egg}
		w.tick()
		for i in range(w.events.size()-1,-1,-1):
			var event:Dictionary=w.events[i]
			if int(event.minute)<=last_event: break
			if event.kind in ["leisure_completed","game_completed"] and event.data.get("role","performer")!="watcher": completed[event.data.mode]=int(completed.get(event.data.mode,0))+1
		last_event=w.minute
		if trace and w.minute==27000:
			var file:=FileAccess.open("res://size_018_need_27000.json",FileAccess.WRITE)
			file.store_string(JSON.stringify(w.snapshot())); file.close()
		if trace and w.minute>=27000 and w.minute<=28700 and w.minute%20==0 and w.animals.has("wild:caterpie:000021"):
			var a:Dictionary=w.animals["wild:caterpie:000021"]
			var food:=w.nearest(a,"tree"); var drink:=w.nearest(a,"water")
			var target:String=a.get("target",""); var chosen:Dictionary=drink if target=="water:pond" else food
			var path:Array=[]
			if not chosen.is_empty():
				var blocked:=w.ground_blockers(a.uid); blocked.merge(Space.ground_mask(w,a),true)
				path=w.route(w.pos(a.cell),chosen.goal,false,blocked)
			print("NEED018 ",JSON.stringify({"minute":w.minute,"uid":a.uid,"hunger":a.hunger,"thirst":a.thirst,"health":Vitals.percent(a),"cell":a.cell,"activity":a.activity,"target":target,"attached":a.attached,"food":food,"drink":drink,"path_length":path.size(),"next":str(path[0]) if not path.is_empty() else ""}))
		for a in w.animals.values():
			if not Size.valid(a) or (identities.has(a.uid) and identities[a.uid]!=Size.percentile(a)): invalid+=1
			identities[a.uid]=Size.percentile(a)
			if not a.alive: continue
			if a.hunger>=95 or a.thirst>=95:
				severe+=5
				if not severe_seen.has(a.uid):
					severe_seen[a.uid]=true
					print("SIZE_SEVERE ",JSON.stringify({"minute":w.minute,"uid":a.uid,"species":a.species_id,"scale":Size.scale(a),"hunger":a.hunger,"thirst":a.thirst,"cell":a.cell,"target":a.target,"activity":a.activity,"attached":a.attached,"wait":a.get("space_wait",0),"destination":a.get("space_destination",{}),"band":a.get("flight_level",0)}))
			if old.has(a.uid) and old[a.uid].species=="METAPOD" and not old[a.uid].egg and old[a.uid].cell!=a.cell: invalid+=1
			if a.attached!="" and (not w.resources.has(a.attached) or a.uid not in w.resources[a.attached].occupants): invalid+=1
			if extremes.has(a.uid):
				if not stage_seen.has(a.uid): stage_seen[a.uid]={}
				stage_seen[a.uid][a.species_id]=true
		if tick%12==0:
			for a in w.animals.values():
				if not w.visible_body(a): continue
				var p:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
				if Space.collision_count(w,a,p,true)>0:
					overlap+=1
					if overlap<=3: print("OVERLAP minute=",w.minute," uid=",a.uid," species=",a.species_id," size=",Size.scale(a)," cell=",a.cell," attached=",a.attached)
			for r in w.resources.values():
				if r.kind!="tree": continue
				var kg:=0.0
				for uid in r.occupants:
					var a:Dictionary=w.animals[uid]; var m:=Space.branch_weight(w,a); kg+=m
					if m>Space.branch_capacity(r,w.branch_slot(a)): overload+=1
				if kg>Space.tree_capacity(r): overload+=1
		if (tick+1)%288==0:
			var live:=0; var current:Dictionary={}
			for a in w.animals.values():
				if a.alive: live+=1
				if extremes.has(a.uid): current[a.uid]={"species":a.species_id,"alive":a.alive,"health":Vitals.percent(a),"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"cell":a.cell,"attached":a.attached,"leaf_eaten":a.leaf_eaten,"level":a.level,"reserve":a.reserve}
			print("SIZE_DAY ",JSON.stringify({"seed":seed_value,"day":(tick+1)/288,"live":live,"births":w.totals.births,"evolutions":w.totals.evolutions,"deaths":w.totals.deaths,"severe":severe,"overlap":overlap,"overload":overload,"extremes":current,"wall_ms":Time.get_ticks_msec()-wall}))
		if (tick+1)%(30*288)==0:
			var day:=str((tick+1)/288)
			var continuous:=continuity(w)
			milestones[day]={"severe":severe,"invalid":invalid,"overlap":overlap,"overload":overload,"completed_modes":completed.size(),"continuity":continuous,"totals":w.totals.duplicate(true)}
			print("SIZE_MILESTONE ",day," ",JSON.stringify(milestones[day]))
			if not continuous: invalid+=1
		if journal!=null and (tick+1)%(5*288)==0:
			if source_hash()!=signature: print("SIZE_SOURCE_CHANGED; refusing cross-version checkpoint"); quit(2); return
			var record:Dictionary={"seed":seed_value,"days":days,"hash":signature,"extremes":extremes,"tick":tick+1,"world":w.snapshot(),"leaves":leaves,"nectar":nectar,"water":water,"severe":severe,"invalid":invalid,"overlap":overlap,"overload":overload,"stage_seen":stage_seen,"identities":identities,"severe_seen":severe_seen,"completed":completed,"milestones":milestones,"last_event":last_event}
			if not journal.commit(record): print("SIZE_CHECKPOINT_WRITE_FAILED"); quit(2); return
			print("SIZE_CHECKPOINT day=",(tick+1)/288," hash=",signature," revision=",journal.revision)
			if stop_day>0 and tick+1>=stop_day*288 and tick+1<days*288:
				print("SIZE_CHECKPOINT_ONLY; full release verdict pending"); quit(0); return
	var conserved:bool=stock(w,"tree")==leaves+int(w.totals.leaf_growth)-int(w.totals.leaf_eaten)-int(w.totals.get("nest_leaf_used",0)) and stock(w,"flower")==nectar+int(w.totals.nectar_growth)-int(w.totals.nectar_eaten) and stock(w,"water")==water+int(w.totals.get("water_growth",0))-int(w.totals.water_drunk)
	var copy:=Model.new(); copy.spatial_motion_enabled=true; var restored:=copy.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
	var deterministic:=false
	if restored:
		w.tick(); copy.tick(); deterministic=JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(copy.snapshot())),"",true)
	print("SIZE_NATURAL ",JSON.stringify({"seed":seed_value,"days":days,"severe_minutes":severe,"invalid":invalid,"sampled_overlaps":overlap,"overloads":overload,"conserved":conserved,"restored":restored,"deterministic":deterministic,"extreme_stages":stage_seen,"completed_modes":completed,"milestones":milestones,"totals":w.totals,"wall_ms":Time.get_ticks_msec()-wall}))
	quit(0 if severe==0 and invalid==0 and overlap==0 and overload==0 and conserved and restored and deterministic and (days<30 or completed.size()>=36) else 1)
