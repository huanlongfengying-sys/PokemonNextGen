extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const K=preload("res://runtime/ecology/ecology_cohort_kernel.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("COHORT_KERNEL ","PASS " if ok else "FAIL ",label)
func norm(v:Variant)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func run():
	var id:="7,5";var a:=S.create_at_epoch(id,0)
	if a==null:quit(2);return
	var quiet_uid:=""
	for y in range(10,40):
		for x in range(10,40):
			var p:=Vector2i(x,y)
			if not a.walkable(p) or a.ground_blockers("").has(a.key(p)):continue
			quiet_uid=a.spawn("PIKACHU",p,"MALE",false,[],true)
			if quiet_uid!="":break
		if quiet_uid!="":break
	if quiet_uid=="":quit(2);return
	var resting:Dictionary=a.animals[quiet_uid];resting.hunger=8.0;resting.thirst=5.0;resting.energy=95.0;resting.sleep_pressure=0.0;resting.activity="rest"
	var state:Dictionary=a.RemoteCohorts.prepare(a)
	var snapshot:Dictionary=a.snapshot()
	var independent:=K.plan(snapshot.animals,state.groups,a.need_factor())
	ck(independent.population>0 and norm(independent)==norm(state.kernel),"data-only kernel reproduces native group pressure without a world object")
	var total:=0
	for row in independent.groups.values():total+=int(row.count)
	ck(total==independent.population and total==independent.members.size(),"group totals and individual ownership agree")
	var math_ok:=true
	for uid in independent.members:
		var old:Dictionary=snapshot.animals[uid];var next:Dictionary=old.duplicate(true)
		var p:Dictionary=a.Profiles.get_profile(old);var f:=a.basal_energy_factor(old)
		K.basal(next,independent.rates[old.species_id],f)
		math_ok=math_ok and next.hunger==minf(100,float(old.hunger)+a.Profiles.Size.hunger_step(p)) and next.thirst==minf(100,float(old.thirst)+float(p.get("thirst_rate",0.22))*a.need_factor()) and next.energy==maxf(0,float(old.energy)-float(p.get("activity_energy_rate",0.24))*f)
	ck(math_ok,"every grouped metabolic rate equals existing native formula")
	var elapsed_ok:=true
	for uid in independent.members:
		var old:Dictionary=snapshot.animals[uid];var live:=old.duplicate(true);var far:=old.duplicate(true)
		var rate:=K.profile_rates(a.Profiles.get_profile(old),a.need_factor())
		for j in range(4):K.basal(live,rate,0.20)
		K.basal(far,rate,0.20,4)
		for k in ["hunger","thirst","energy"]:elapsed_ok=elapsed_ok and absf(float(live[k])-float(far[k]))<0.000001
	ck(elapsed_ok,"four native basal intervals equal one archived interval")
	var rows:Array=[]
	for i in range(120):rows.append({"id":"r%03d"%i,"distance":posmod(i*37,23),"stock":1})
	var sorted:Array=rows.duplicate();sorted.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.id<y.id)
	ck(K.nearest(rows,6)==sorted.slice(0,6),"bounded candidate selection exactly preserves full sort ordering")
	var tie_rows:Array=[]
	for i in range(480):tie_rows.append({"id":"r%03d"%posmod(i,97),"distance":posmod(i*37,23),"ordinal":i})
	var reference:=K.nearest(tie_rows,tie_rows.size(),false)
	ck(K.nearest(tie_rows,tie_rows.size())==reference,"full candidate order preserves exact stable ties and all rows")
	var slow_us:=0;var fast_us:=0
	for i in range(12):
		var stamp:=Time.get_ticks_usec();K.nearest(tie_rows,tie_rows.size(),false);slow_us+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec();K.nearest(tie_rows,tie_rows.size());fast_us+=Time.get_ticks_usec()-stamp
	print("COHORT_SORT_AB ",JSON.stringify({"rows":tie_rows.size(),"old_us":slow_us,"new_us":fast_us,"equal":K.nearest(tie_rows,tie_rows.size())==reference}))
	ck(K.steps_until(29.9,0.2,30.0)==1 and K.steps_until(30.0,0.2,30.0)==0,"urgent threshold is not postponed")
	var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(snapshot)))
	a=S.restore_native(id,JSON.parse_string(JSON.stringify(snapshot)))
	if a==null or b==null:quit(2);return
	a.set_meta("habitat_deadline_enabled",false)
	var old_us:=0;var new_us:=0
	for i in range(12):
		var goal:=S.clock(a)+480
		var start:=Time.get_ticks_usec()
		while not S.advance_remote_toward(a,goal,0,2):pass
		old_us+=Time.get_ticks_usec()-start;start=Time.get_ticks_usec()
		while not S.advance_remote_toward(b,goal,0,2):pass
		new_us+=Time.get_ticks_usec()-start
		if norm(a.snapshot())!=norm(b.snapshot()):
			var aa:=a.snapshot();var bb:=b.snapshot()
			for key in aa:
				if norm(aa[key])!=norm(bb[key]):
					print("KERNEL_DIFF ",i," ",key)
					if aa[key] is Dictionary and bb[key] is Dictionary:
						for k in aa[key]:
							if norm(aa[key][k])!=norm(bb[key].get(k)):print("KERNEL_FIRST_DIFF ",k," ",str(aa[key][k]).substr(0,800)," / ",str(bb[key].get(k)).substr(0,800));break
			ck(false,"paired native state identical at minute "+str(a.minute));break
		if i==11:ck(true,"paired native state identical for sixty simulated minutes")
	ck(b.habitat_admissions>0 and b.habitat_group_events>0 and b.habitat_record_updates>0 and not b.habitat_records.is_empty() and b.habitat_records.keys().all(func(uid):return not b.animals.has(uid)),"production habitat actually settles archived group rates without live motor bodies")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))!=null,"native restore accepts kernel result")
	print("COHORT_KERNEL_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"archived":b.habitat_records.size(),"group_events":b.habitat_group_events,"record_updates":b.habitat_record_updates,"old_ms":old_us/1000.0,"new_ms":new_us/1000.0}))
	quit(0 if failures.is_empty() else 1)
