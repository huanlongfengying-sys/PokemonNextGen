extends RefCounted
## Persistent, in-memory group clock. Canonical UID records are checkpoints;
## elapsed quiet time belongs to the group until a deadline or access event.
## The canonical save is always projected to the current committed clock.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Kernel=preload("res://runtime/ecology/ecology_cohort_kernel.gd")
const Cohorts=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
const MAX_SPAN:=30

static func eligible(w,a:Dictionary,row:Dictionary)->bool:
	if not w.LiveArchive.can_archive(w,a) or a.activity!="rest" or a.target!="":return false
	var event_row:=row.duplicate(false);event_row.due=false
	if w.LiveArchive.requires_event(w,a,event_row):return false
	if Profiles.solitary(a) and not a.has("ecology_home"):return false
	var profile:=Profiles.get_profile(a)
	if str(a.get("family_guardian",""))!="" or int(a.get("digestive_residue",0))>=int(profile.metabolism.deposit_threshold) or a.held_item!="":return false
	if a.thirst>=54 or a.energy<34 or a.sleep_pressure>=60 or a.cleanliness<58 or a.social<30 or a.entertainment<56 or a.stress>48:return false
	if a.get("skill_clock",{}).get("delay",0)>0 or not a.get("skill_clock",{}).get("cooldowns",{}).is_empty():return false
	var thermal:Dictionary=Profiles.get_profile(a).thermal;var ideal:float=thermal.optimum
	var air:float=w.Entities.Thermal.ambient(w,a)
	return absf(float(a.get("body_temperature",ideal))-ideal)<float(thermal.tolerance)-1.0 and absf(air-ideal)*float(thermal.ambient_weight)<float(thermal.tolerance)-1.0

static func enrol(w,s:Dictionary)->void:
	if s.is_empty():return
	if w.cohort_clock_groups.is_empty():w.cohort_clock_through=w.minute
	for key in s.order:
		var row:Dictionary=s.groups[key];var ids:Array=[];var rate:Dictionary=row.rate;var steps:=int(MAX_SPAN/5)
		for uid in row.ids:
			if not s.members.has(uid) or w.cohort_clock_members.has(uid) or not w.animals.has(uid):continue
			var a:Dictionary=w.animals[uid]
			if not eligible(w,a,row):continue
			var ordinary:bool=row.diet in ["grass","tree","seed","flower","fruit"] and not Profiles.hunts(a) and not Profiles.aquatic_resident(a)
			var threshold:=65.0 if ordinary else 29.0
			if row.diet=="root_light":threshold=14.0
			elif row.diet in ["charge","gas","life_energy","mineral","waste"] or Profiles.hunts(a):threshold=24.0
			var thirst_limit:=19.0 if row.diet=="root_light" else 55.0
			var until:=mini(Kernel.steps_until(a.hunger,rate.hunger,threshold),Kernel.steps_until(a.thirst,rate.thirst,thirst_limit))
			# A shared habitat decision, not an arbitrary hunger threshold,
			# owns ordinary food allocation. Healthy residents may cross 30
			# before their next due bucket, but never the urgent limit.
			var bucket:=posmod(hash(key),3);var delay:=posmod(bucket-posmod(int(w.minute/5),3),3)
			if delay==0:delay=3
			if Profiles.bird(a) or Profiles.digs(a) or w.Caves.residence(a):until=mini(until,delay)
			elif ordinary:
				for t in range(delay,int(MAX_SPAN/5)+1,3):
					if float(a.hunger)+float(rate.hunger)*t>=30 or float(a.entertainment)-0.32*w.need_factor()*t<55:
						until=mini(until,t);break
			if Profiles.stage(a,"adult"):
				var p:=Profiles.get_profile(a);until=mini(until,maxi(0,floori((Profiles.adult_lifespan_minutes(a)*0.85-float(a[p.get("age_field","age")]))/5.0)))
			if Profiles.get_profile(a).has("evolution") and int(a.level)>=int(Profiles.get_profile(a).evolution_level):until=mini(until,maxi(0,ceili((1440.0-float(a.age))/5.0)))
			# Larval stage readiness is an actual per-individual transition.
			if Profiles.stage(a,"larva"):until=mini(until,3)
			if until<2:continue
			steps=mini(steps,until);ids.append(uid)
		if ids.is_empty():continue
		# A demographic or hourly transaction must see current records.
		var due:=mini(w.minute+steps*5,(int(w.minute/30)+1)*30)
		if due-w.minute<10:continue
		var id:String=key+"@"+str(w.minute);var center:Vector2i=row.habitat.center
		var g:Dictionary={"ids":{},"base":w.minute,"due":due,"rate":rate.duplicate(true),"center":center,"count":ids.size(),"hunger":0.0,"thirst":0.0,"factor":w.need_factor()}
		for uid in ids:
			var a:Dictionary=w.animals[uid];g.ids[uid]=true;g.hunger+=float(a.hunger);g.thirst+=float(a.thirst);w.cohort_clock_members[uid]=id
		w.cohort_clock_groups[id]=g
		w.task_calendar.schedule("quiet_physiology",id,due)

# One committed biology watermark, not one continuously advanced clock per group.
static func through(w,g:Dictionary)->int:
	return maxi(int(g.base),mini(w.cohort_clock_through,int(g.due)-5))

static func aggregate_hunger(w,g:Dictionary)->float:
	return float(g.hunger)+float(g.rate.hunger)*int((through(w,g)-int(g.base))/5)*int(g.count)

static func project(w,a:Dictionary,g:Dictionary)->void:
	var ticks:=int((through(w,g)-int(g.base))/5)
	if ticks<=0:return
	var n:=float(ticks);var rate:Dictionary=g.rate;var f:float=g.factor
	a.age=int(a.age)+ticks*5;a.stage_age=int(a.stage_age)+ticks*5
	a.hunger=minf(100.0,float(a.hunger)+float(rate.hunger)*n)
	a.thirst=minf(100.0,float(a.thirst)+float(rate.thirst)*n)
	var old_sleep:float=a.sleep_pressure
	a.sleep_pressure=minf(100.0,old_sleep+0.16*f*n)
	var mean_sleep:=old_sleep+0.16*f*(n+1.0)*0.5
	a.energy=clampf(float(a.energy)-float(rate.energy)*0.20*n+0.45*n*lerpf(1.0,0.25,mean_sleep/100.0),0.0,100.0)
	if a.hunger<60 and a.thirst<60:w.Vitals.change(a,2.0*n)
	a.cleanliness=maxf(0.0,float(a.cleanliness)-0.06*f*n);a.stress=maxf(0.0,float(a.stress)-0.25*n)
	a.entertainment=maxf(0.0,float(a.entertainment)-0.32*f*n)
	a.social=maxf(0.0,float(a.social)-(0.22+(w.Needs.sociability(a)-0.5)*0.12)*f*n*(0.20 if Profiles.solitary(a) else 1.0))
	for c in w.Leisure.CATEGORIES:a.activity_saturation[c]=snappedf(maxf(0.0,float(a.activity_saturation[c])-0.08*n),0.001)
	var thermal:Dictionary=Profiles.get_profile(a).thermal;var ideal:float=thermal.optimum
	var target:=lerpf(ideal,w.Entities.Thermal.ambient(w,a),float(thermal.ambient_weight))
	a.body_temperature=snappedf(lerpf(target,float(a.get("body_temperature",ideal)),pow(1.0-float(thermal.exchange),n)),0.001)
	w.Needs.normalize(a)

static func wake(w,uid:String,reason:String="native_access")->bool:
	if not w.cohort_clock_members.has(uid):return false
	var id:String=w.cohort_clock_members[uid];var g:Dictionary=w.cohort_clock_groups[id]
	if w.animals.has(uid):
		var a:Dictionary=w.animals[uid];g.hunger-=float(a.hunger);g.thirst-=float(a.thirst)
		project(w,a,g);w.cohort_clock_materialized+=1
	g.ids.erase(uid);g.count-=1;w.cohort_clock_members.erase(uid)
	if g.ids.is_empty():
		w.cohort_clock_groups.erase(id);w.task_calendar.cancel("quiet_physiology",id)
	var reasons:Dictionary=w.get_meta("cohort_clock_wake_reasons",{});reasons[reason]=int(reasons.get(reason,0))+1;w.set_meta("cohort_clock_wake_reasons",reasons)
	return true

static func wake_group(w,id:String,reason:String="deadline")->void:
	if not w.cohort_clock_groups.has(id):return
	for uid in w.cohort_clock_groups[id].ids.keys():wake(w,uid,reason)

static func focus(w)->void:
	var p:Vector2i=w.get_meta("lod_motion_focus",Vector2i(-1,-1));var radius:int=w.get_meta("lod_motion_radius",32)+24
	var token:=[p,radius,w.player_obstacle]
	if token==w.cohort_clock_focus:return
	w.cohort_clock_focus=token
	for id in w.cohort_clock_groups.keys():
		var g:Dictionary=w.cohort_clock_groups[id];var c:Vector2i=g.center
		if w.inside(p) and maxi(absi(p.x-c.x),absi(p.y-c.y))<=radius or w.inside(w.player_obstacle) and w.distance(w.player_obstacle,c)<=64:wake_group(w,id,"focus")

static func advance(w)->void:
	focus(w)
	var due:Dictionary=w.task_calendar.due("quiet_physiology",w.minute)
	var barrier:bool=not w.get_meta("live_archive_enabled",false) or not w.get_meta("cohort_clock_enabled",false) or not w.world_fields.is_empty() or not w.field_runners.is_empty() or not w.rampage_ids.is_empty()
	var discontinuity:bool=w.cohort_clock_through+5!=w.minute
	# Only real due events or a genuine interruption visit groups. In a
	# quiet step the elapsed-time watermark is the entire update.
	if barrier or discontinuity:
		for id in w.cohort_clock_groups.keys():
			wake_group(w,id,"deadline" if due.has(id) else "field_barrier" if barrier else "clock_discontinuity")
	else:
		for id in due:wake_group(w,id,"deadline")
	w.cohort_clock_through=w.minute
	w.cohort_clock_group_ticks+=w.cohort_clock_groups.size()
	w.cohort_clock_skipped+=w.cohort_clock_members.size()

static func project_snapshot(w,records:Dictionary)->void:
	for uid in w.cohort_clock_members:
		if records.has(uid):project(w,records[uid],w.cohort_clock_groups[w.cohort_clock_members[uid]])
