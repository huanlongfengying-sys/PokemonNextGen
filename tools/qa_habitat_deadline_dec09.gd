extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var failures:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("DEADLINE ","PASS " if ok else "FAIL ",label)
func run():
	if "--egg-calendar" in OS.get_cmdline_user_args():run_egg_calendar();return
	if "--adult-rest-calendar" in OS.get_cmdline_user_args():run_adult_rest_calendar();return
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var control:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	if control==null:quit(2);return
	control.set_meta("habitat_owner_enabled",true);control.set_meta("lod_motion_focus",Vector2i(-1,-1));control.set_meta("habitat_deadline_enabled",false)
	O.admit(w);O.admit(control)
	for i in range(4):w.tick();control.tick()
	var key:="";var uid:=""
	for k in w.habitat_groups:
		var g:Dictionary=w.habitat_groups[k]
		if g.get("quiet_until",0)>=w.minute+60:
			key=k;uid=g.ids.keys()[0];break
	ck(key!="","natural ordinary group has one need-derived deadline at least 60 minutes away")
	if key=="":quit(1);return
	var original:Dictionary=w.habitat_records[uid].duplicate(true);var g:Dictionary=w.habitat_groups[key];var due:int=g.due
	ck(g.population.count>0 and g.population.hunger_rate>0,"actual aggregate population and demand slopes")
	var elapsed:int=mini(80,due-int(g.base)-20)
	var sample:Dictionary=original.duplicate(true)
	var rate:=O.Kernel.rates(g.species,w.need_factor())
	O.project_quiet(w,sample,g,int(g.base)+elapsed,rate)
	ck(elapsed>=40 and int(sample.age)==int(original.age)+elapsed and int(sample.stage_age)==int(original.stage_age)+elapsed,"multi-interval elapsed age settles once")
	ck(absf(float(sample.hunger)-minf(100.0,float(original.hunger)+float(rate.hunger)*elapsed/5.0))<0.002 and absf(float(sample.thirst)-minf(100.0,float(original.thirst)+float(rate.thirst)*elapsed/5.0))<0.002 and float(sample.energy)>=0.0 and float(sample.energy)<=100.0 and sample.hp==original.hp,"elapsed quiet needs remain finite and conserved")
	for i in range(4):w.tick();control.tick()
	var projected:Dictionary=w.snapshot().animals[uid];var exact:Dictionary=control.snapshot().animals[uid]
	ck(w.habitat_records[uid].age==original.age and w.habitat_groups[key].due==due,"no per-member update at obsolete fixed deadline")
	var fields:Array=["age","stage_age","hunger","thirst","energy","sleep_pressure","cleanliness","stress","social","entertainment","hp"]
	ck(fields.all(func(k):return absf(float(projected[k])-float(exact[k]))<0.002),"projected member state matches original 20-minute cadence")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"projected save restores")
	O.touch(w,uid,w.minute)
	ck(not w.habitat_groups[key].has("quiet_until") and w.habitat_records[uid].age==projected.age,"external write barrier materializes earlier elapsed time")
	var before:Dictionary=w.snapshot().animals[uid]
	w.set_meta("lod_motion_focus",w.pos(before.cell));w.cohort_focus_changed()
	ck(w.animals.has(uid) and w.animals[uid].personal_id==before.personal_id and w.animals[uid].age==before.age,"focus restores exact identity and age")
	print("DEADLINE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"uid":uid,"due":due,"minute":w.minute,"baseline_records":control.habitat_record_updates,"deadline_records":w.habitat_record_updates}))
	quit(0 if failures.is_empty() else 1)

func run_egg_calendar():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var site:=Vector2i(-1,-1)
	for y in range(12,w.map_height-12,9):
		for x in range(12,w.map_width-12,9):
			var q:=Vector2i(x,y)
			if not O.far_sector(w,q) or not w.walkable(q) or w.resource_at(q)!="":continue
			if w.animals.values().any(func(a):return w.pos(a.cell)==q):continue
			site=q;break
		if site.x>=0:break
	ck(site.x>=0,"real distant legal egg hatch site")
	if site.x<0:quit(1);return
	var uid:String=w.spawn("ODDISH",site,"FEMALE",true,[],true)
	ck(uid!="" and w.animals.has(uid),"one authentic individual egg with unique UID")
	if uid=="":quit(1);return
	var egg:Dictionary=w.animals[uid];var incubation:int=O.Macro.Reproduction.incubation(egg)
	egg.age=incubation-145;egg.stage_age=incubation-145
	egg.egg_steps=w.individual.remaining_egg_steps(egg)
	var personal:int=int(egg.personal_id);var original_uid:int=w.next_uid
	var initial_hatches:int=int(w.totals.get("hatches",0));var start:int=w.minute
	O.admit(w)
	ck(w.habitat_records.has(uid) and not w.animals.has(uid),"distant egg archived into exclusive real habitat owner")
	if not w.habitat_records.has(uid):quit(1);return
	var key:String=w.habitat_member_keys[uid];var g:Dictionary=w.habitat_groups[key];var due:int=int(g.due)
	ck(g.ids.size()==1 and g.get("lifecycle_due","")=="hatch" and due==start+145,"single actual incubation completion on shared calendar")
	ck(int(w.task_calendar.lane("habitat").members.get(key,-1))==due,"calendar membership has the exact one due deadline")
	for i in range(28):w.tick()
	ck(w.habitat_groups.has(key) and int(w.habitat_groups[key].due)==due and int(w.habitat_groups[key].base)==start,"no fixed 20-minute egg AI before actual incubation")
	var projection:Dictionary=w.snapshot().animals[uid]
	ck(projection.is_egg and int(projection.stage_age)==incubation-5 and int(projection.egg_steps)==w.individual.remaining_egg_steps(projection),"intermediate snapshot projects exact age and incubation steps")
	var resumed:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(resumed!=null,"pending egg deadline survives canonical JSON restore")
	if resumed!=null:
		resumed.set_meta("habitat_owner_enabled",true);resumed.set_meta("lod_motion_focus",Vector2i(-1,-1))
		O.admit(resumed)
		ck(resumed.habitat_records.has(uid) and int(resumed.habitat_groups[resumed.habitat_member_keys[uid]].due)==due,"restored calendar retains five-minute remaining incubation, not a twenty-minute fallback")
		resumed.tick()
		var from_disk:Dictionary=resumed.snapshot().animals.get(uid,{})
		ck(not from_disk.is_empty() and not from_disk.is_egg and int(from_disk.personal_id)==personal and resumed.events.any(func(e):return e.kind=="hatch" and e.uid==uid and int(e.minute)==due),"restored egg hatches at original real deadline with identical UID")
	w.tick()
	var result:Dictionary=w.snapshot().animals.get(uid,{})
	ck(not result.is_empty() and not result.is_egg and int(result.personal_id)==personal,"native hatching at the actual due minute preserves UID and personal ID")
	var matching:Array=w.events.filter(func(e):return e.kind=="hatch" and e.uid==uid)
	print("EGG_RECEIPT_DIAG ",JSON.stringify({"next_uid_before":original_uid,"next_uid_after":w.next_uid,"hatches_before":initial_hatches,"hatches_after":int(w.totals.get("hatches",0)),"matching":matching,"births":w.totals.get("births",0)}))
	ck(int(w.totals.get("hatches",0))>=initial_hatches+1 and matching.size()==1 and int(matching[0].minute)==due and w.next_uid>=original_uid,"single real hatch receipt without duplicate UID or fabricated birth")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"hatched identity and stage survive canonical JSON restore")
	w.set_meta("lod_motion_focus",site);w.cohort_focus_changed()
	ck(w.animals.has(uid) and w.animals[uid].personal_id==personal and not w.animals[uid].is_egg,"near/far wake retains actual hatch and identity")
	print("EGG_CALENDAR_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"uid":uid,"due":due,"end":w.minute,"events":w.habitat_group_events,"record_updates":w.habitat_record_updates,"personal":personal,"hatches":int(w.totals.get("hatches",0))-initial_hatches}))
	quit(0 if failures.is_empty() else 1)

# Source-only staged until prime grants CPU exclusivity. No outcome may be
# reported before running this native test in the official engine.
func run_adult_rest_calendar():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96+720)
	if w==null:quit(2);return
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var site:=Vector2i(-1,-1)
	for y in range(12,w.map_height-12,9):
		for x in range(12,w.map_width-12,9):
			var q:=Vector2i(x,y)
			if not O.far_sector(w,q) or not w.walkable(q) or w.resource_at(q)!="":continue
			if w.animals.values().any(func(other):return w.pos(other.cell)==q):continue
			site=q;break
		if site.x>=0:break
	ck(site.x>=0,"real remote habitat has legal adult site")
	if site.x<0:quit(1);return
	var uid:String=w.spawn("ODDISH",site,"FEMALE",false,[],true)
	ck(uid!="" and w.animals.has(uid),"authentic adult individual with native UID")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid]
	a.age=O.Macro.Reproduction.ready_age(a)+1440;a.stage_age=a.age
	a.hunger=1.0;a.thirst=1.0;a.energy=100.0;a.sleep_pressure=0.35;a.stress=0.0;a.activity="rest"
	a.body_temperature=float(O.Profiles.get_profile(a).thermal.optimum)
	a.breed_attempt_until=w.minute+360;a.courtship_retry=w.minute+360;a.last_breed=-2880
	var start:int=w.minute;var personal:int=int(a.personal_id);var original_age:int=int(a.age)
	ck(O.Climate.rest_window(w,a) and not O.Climate.sleep_due(w,a),"genuine awake rest, not artificial sleep or unbounded inactivity")
	O.admit(w)
	ck(w.habitat_records.has(uid) and not w.animals.has(uid),"distant owner exclusively archives adult")
	if not w.habitat_records.has(uid):quit(1);return
	var key:String=w.habitat_member_keys[uid];var g:Dictionary=w.habitat_groups[key]
	var rate:=O.Kernel.rates(g.species,w.need_factor())
	O.next_quiet(w,key,rate)
	var due:int=int(g.due)
	ck(g.has("quiet_until") and due>=start+60 and due<=start+O.QUIET_MAX,"actual awake rest advances to first bounded biological event")
	ck(not bool(g.get("pair_possible",true)) and not w.habitat_hourly_groups.has(key),"fertility cooldown removes otherwise empty hourly pair polling")
	ck(int(w.task_calendar.lane("habitat").members.get(key,-1))==due,"existing task calendar owns one remote group deadline")
	if not g.has("quiet_until"):quit(1);return
	var youth:Dictionary=a.duplicate(true)
	youth.parents=["parent_a","parent_b"];youth.incubation_minutes=720;youth.age=820
	youth.breed_attempt_until=0;youth.courtship_retry=0;youth.last_breed=-1
	var maturity:int=O.Macro.Reproduction.ready_age(youth)
	var eligible:int=O.Kernel.adult_courtship_earliest(start,youth,O.Profiles.Size.post_hatch_age(youth),maturity,O.Macro.Reproduction.interval(youth))
	ck(eligible==start+maturity-100,"juvenile courtship clock uses post-hatch age, not egg-inclusive age")
	var control:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(control!=null,"same-world native reference checkpoint restores")
	if control!=null:
		control.set_meta("habitat_owner_enabled",true);control.set_meta("habitat_deadline_enabled",false);control.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(control)
	for i in range(12):
		w.tick()
		if control!=null:control.tick()
	ck(w.habitat_groups.has(key) and int(w.habitat_groups[key].base)==start and int(w.habitat_groups[key].due)==due and not w.habitat_hourly_groups.has(key),"crosses one real hour without archived adult body or empty pair work")
	var projected:Dictionary=w.snapshot().animals.get(uid,{})
	ck(not projected.is_empty() and int(projected.age)==original_age+60 and int(projected.personal_id)==personal,"sixty elapsed minutes project exact age and personal identity")
	if control!=null:
		var reference:Dictionary=control.snapshot().animals.get(uid,{})
		var needs:Array=["age","stage_age","hunger","thirst","energy","sleep_pressure","cleanliness","stress"]
		ck(not reference.is_empty() and needs.all(func(field):return absf(float(projected[field])-float(reference[field]))<0.01),"projected rest/needs match ordinary twenty-minute native biology")
	ck(not w.events.any(func(e):return e.uid==uid and e.kind in ["egg_laid","courtship_completed"] and int(e.minute)<=w.minute),"cooldown does not create fictitious courtship or eggs")
	var resumed:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(resumed!=null,"unexpired adult biological deadline native save restores")
	if resumed!=null:
		resumed.set_meta("habitat_owner_enabled",true);resumed.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(resumed)
		var stored:Dictionary=resumed.snapshot().animals.get(uid,{})
		ck(not stored.is_empty() and int(stored.personal_id)==personal and int(stored.breed_attempt_until)==start+360,"native restore preserves real cooldown and original identity")
	O.touch(w,uid,w.minute)
	ck(not g.has("quiet_until") and not g.has("pair_possible") and int(g.base)==w.minute,"external change barrier materializes rest and invalidates stale pair eligibility")
	w.set_meta("lod_motion_focus",site);w.cohort_focus_changed()
	ck(w.animals.has(uid) and int(w.animals[uid].personal_id)==personal and not w.habitat_member_keys.has(uid),"near/far wake materializes elapsed adult without clone")
	print("ADULT_REST_CALENDAR_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"uid":uid,"start":start,"due":due,"minute":w.minute}))
	quit(0 if failures.is_empty() else 1)

