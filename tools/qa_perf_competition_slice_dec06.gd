extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_competition.gd")
const Profiles=C.Profiles
const Traits=C.Traits
const Relations=C.Relations
func _initialize()->void:call_deferred("run")
static func reference_tick(w)->void:
	if not w.kanto_test_profile or not w.realtime_combat_enabled or w.minute%5!=0: return
	var bins:Dictionary={}; var ids:Array=w.animals.keys(); ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not C.ready(w,a): continue
		var p:Vector2i=w.pos(a.cell); var k:=Vector2i(floori(p.x/4.0),floori(p.y/4.0))
		if not bins.has(k): bins[k]=[]
		bins[k].append(uid)
	# A bounded rotating admission queue, following the existing stable-UID
	# tick buckets. Independent regions must not starve behind early UIDs.
	var regional_counts:Dictionary={}; var handled:Dictionary={}
	var eligible:Array=[]
	for uid in ids:
		if C.ready(w,w.animals[uid]): eligible.append(uid)
	var offset:int=posmod(int(w.minute/5),eligible.size()) if eligible.size()>6 else 0
	for i in range(eligible.size()):
		var uid:String=eligible[(offset+i)%eligible.size()]
		var a:Dictionary=w.animals[uid]
		if handled.has(uid) or not C.ready(w,a): continue
		var p:Vector2i=w.pos(a.cell); var k:=Vector2i(floori(p.x/4.0),floori(p.y/4.0))
		var region:int=w.region_id(p)
		if int(regional_counts.get(region,0))>=3: continue
		var candidates:Array=[]
		for y in range(-1,2):
			for x in range(-1,2): candidates.append_array(bins.get(k+Vector2i(x,y),[]))
		candidates.sort()
		for other in candidates:
			if uid==other or handled.has(other): continue
			var b:Dictionary=w.animals[other]
			if not C.ready(w,b) or C.allies(w,a,b) or Profiles.prey_for(a,b) or Profiles.prey_for(b,a) or not C.near(w,a,b): continue
			if Profiles.territoriality(a)<0.30 and Profiles.territoriality(b)<0.30 and Profiles.same_family(a,b): continue
			if not C.recent(a,"competition_yielded",b.uid,w.minute,C.COOLDOWN).is_empty() or not C.recent(b,"competition_yielded",a.uid,w.minute,C.COOLDOWN).is_empty(): continue
			var claim:=C.contested(w,a,b)
			if claim.is_empty(): continue
			var warning:=C.recent(a,"competition_warning",b.uid,w.minute,30)
			if warning.is_empty() or not C.same_claim(warning.data,claim):
				if not C.recent(b,"competition_warning",a.uid,w.minute,30).is_empty(): continue
				var d:=claim.duplicate(true); d.other=b.uid
				w.Social.face(w,a,b); w.Social.face(w,b,a)
				C.remember(w,a,"competition_warning",d)
				var observed:=claim.duplicate(true); observed.other=a.uid
				Relations.remember(b,{"kind":"competition_warned","minute":w.minute,"uid":b.uid,"data":observed})
				if claim.kind=="territory":
					for actor in [a,b]:
						if w.Defense.grounded(actor) and actor.activity=="rest" and actor.hunger<35 and actor.thirst<45 and actor.energy>=65 and actor.sleep_pressure<55:
							actor.activity="observe"
				C.relationship_loss(w,a,b); C.relationship_loss(w,b,a)
			elif w.minute>int(warning.minute):
				var ratio:=C.power(w,a,b)/maxf(1.0,C.power(w,b,a))
				if ratio>1.35 or float(Traits.traits(b).courage)<0.30: C.yield_to(w,b,a,claim)
				elif ratio<0.72 or float(Traits.traits(a).courage)<0.30: C.yield_to(w,a,b,claim)
				elif w.Combat.start_competition(w,a,b,claim): pass
				elif claim.kind=="resource" and (not w.Combat.can_continue(a,false,true) or not w.Combat.can_continue(b,false,true)):
					# Critical biological priority can resolve a standoff without
					# granting stock or forcing another exhausting fight.
					if maxf(a.hunger,a.thirst)>maxf(b.hunger,b.thirst)+8: C.yield_to(w,b,a,claim)
					elif maxf(b.hunger,b.thirst)>maxf(a.hunger,a.thirst)+8: C.yield_to(w,a,b,claim)
					else: continue
				else: continue
			else: continue
			handled[uid]=true; handled[other]=true
			regional_counts[region]=int(regional_counts.get(region,0))+1
			break

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=297 or w.animals.values().filter(func(a):return a.get("player_avatar",false)).size()!=1:quit(1);return
	var count:=0;var units:=0;var max_unit:=0;var old_total:=0;var new_total:=0
	for sample in range(2):
		var snapshot:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
		var a:=S.restore_native(game.region_active,snapshot)
		var b:=S.restore_native(game.region_active,snapshot)
		if a==null or b==null:print("SLICE_RESTORE_FAIL");quit(1);return
		var t:=Time.get_ticks_usec();reference_tick(a);old_total+=Time.get_ticks_usec()-t
		var state:Dictionary={}
		while true:
			t=Time.get_ticks_usec();var done:=C.advance_tick(b,state)
			var cost:=Time.get_ticks_usec()-t;new_total+=cost;max_unit=maxi(max_unit,cost);units+=1
			if done:break
			if units>2000:print("SLICE_RUNAWAY");quit(1);return
		if a.snapshot()!=b.snapshot():print("SLICE_DIFF ",sample);quit(1);return
		count+=1
		var goal:=S.clock(w)+480
		for i in range(16):
			if S.advance_toward(w,goal,0):break
		if S.clock(w)!=goal:quit(1);return
	print("COMPETITION_SLICE_EXACT snapshots=",count," units=",units," old_ms=",old_total/1000.0," new_ms=",new_total/1000.0," max_unit_ms=",max_unit/1000.0)
	root.remove_child(game);game.free();quit(0 if count==2 and units>2 else 1)
