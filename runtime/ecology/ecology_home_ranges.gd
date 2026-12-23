extends RefCounted
const RADIUS:=12
static func family(w,a:Dictionary)->String:
	return str(w.Profiles.get_profile(a).get("tribe_family",""))
static func initialize(w)->void:
	var groups:Dictionary={}
	for a in w.animals.values():
		var key:=family(w,a)
		if key=="": continue
		if not groups.has(key): groups[key]=[]
		groups[key].append(w.pos(a.cell))
	for key in groups:
		var pts:Array=groups[key]; var center:Vector2i=pts[0]
		var best:=INF
		for q in pts:
			var score:=0.0
			for other in pts: score+=q.distance_squared_to(other)
			if score<best: best=score; center=q
		w.home_ranges[key]={"center":w.xy(center),"radius":RADIUS,"occupied_hours":0,"last":w.minute,"claimed":false}
static func hourly(w)->void:
	var groups:Dictionary={}
	var single:Dictionary={}
	var residents:Array=w.animals.values()
	if w.has_method("total_population"):residents.append_array(w.habitat_records.values())
	for a in residents:
		if not a.alive or a.is_egg or a.has("underground"): continue
		var key:=family(w,a)
		if not w.home_ranges.has(key): continue
		if not groups.has(key): groups[key]=[]
		groups[key].append(w.pos(a.cell))
		single[key]=a
	for key in w.home_ranges:
		var row:Dictionary=w.home_ranges[key]; var center:Vector2i=w.pos(row.center)
		var pts:Array=groups.get(key,[])
		var local:=0
		for q in pts:
			if w.distance(q,center)<=int(row.radius): local+=1
		if local>=2 or (local==1 and pts.size()==1):
			row.occupied_hours=mini(24,int(row.occupied_hours)+1)
		else: row.occupied_hours=maxi(0,int(row.occupied_hours)-1)
		if not row.claimed and row.occupied_hours>=6:
			row.claimed=true
			w.event("home_range_claimed","",{"family":key,"center":row.center,"radius":row.radius})
		elif row.claimed and row.occupied_hours==0:
			row.claimed=false
			w.event("home_range_abandoned","",{"family":key,"center":row.center})
		# If most members genuinely settled elsewhere, move the anchor there
		# rather than teleporting the animals or assigning arbitrary ownership.
		if pts.size()==1 and local==0 and int(row.occupied_hours)==0 and w.expanded_formal_kanto:
			var actor:Dictionary=single[key]
			if w.FoodSearch.habitat_evidence(w,actor,w.pos(actor.cell)) and not w.Competition.avoids_home(w,actor,w.pos(actor.cell)):
				row.center=w.xy(w.pos(actor.cell));w.event("home_range_shifted","",{"family":key,"center":row.center,"members":1})
		if pts.size()>=2 and local*2<pts.size() and int(row.occupied_hours)==0:
			var best:Vector2i=pts[0]; var count:=0
			for q in pts:
				var near:=0
				for other in pts:
					if w.distance(q,other)<=RADIUS: near+=1
				if near>count: best=q; count=near
			if count*2>pts.size() and count>=2:
				row.center=w.xy(best)
				w.event("home_range_shifted","",{"family":key,"center":row.center,"members":count})
		row.last=w.minute
static func tick_actor(w,a:Dictionary)->bool:
	if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a) or a.attached!="" or a.hunger>=25 or a.thirst>=40 or a.energy<65 or a.sleep_pressure>=60 or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or w.Tribes.on_duty(w,a.uid) or w.Defense.active(a) or a.has("bird_hunt") or w.rampage_ids.has(a.uid): return false
	var row:Dictionary=w.home_ranges.get(family(w,a),{})
	var radius:int=int(w.Profiles.get_profile(a).get("range_radius",12))
	if w.Profiles.solitary(a):
		radius=6
		if not a.has("ecology_home"):
			if a.activity!="rest" or not w.Defense.grounded(a): return false
			a.ecology_home=w.xy(w.pos(a.cell))
			w.event("individual_range_settled",a.uid,{"center":a.ecology_home})
		elif (w.Competition.avoids_home(w,a,w.pos(a.ecology_home)) or w.Defense.hazard_memory(w,a,w.pos(a.ecology_home))) and not w.Competition.avoids_home(w,a,w.pos(a.cell)) and not w.Defense.hazard_memory(w,a,w.pos(a.cell)) and w.distance(w.pos(a.cell),w.pos(a.ecology_home))>=4 and a.activity=="rest" and w.Defense.grounded(a):
			var old:Array=a.ecology_home.duplicate()
			a.ecology_home=w.xy(w.pos(a.cell))
			w.event("individual_range_relocated",a.uid,{"from":old,"center":a.ecology_home})
		row={"center":a.ecology_home}
	elif radius==0: return false
	else:
		var group:String=w.Tribes.group_of(w,a.uid)
		if group!="" and w.tribes[group].has("territory"): row={"center":w.tribes[group].territory}
	if row.is_empty(): return false
	var here:Vector2i=w.pos(a.cell); var center:Vector2i=w.pos(row.center)
	if w.Competition.avoids_home(w,a,center) or w.Defense.hazard_memory(w,a,center) or w.distance(here,center)<=radius: return false
	var choices:Array=[]
	for d in w.DIRS:
		var q:Vector2i=center+d*3
		if w.walkable(q) and w.distance(q,center)<radius: choices.append(q)
	choices.sort_custom(func(x,y): return w.distance(here,x)<w.distance(here,y))
	for q in choices:
		var before:Vector3=w.Motor.point3(w,a)
		if w.approach(a,{"id":"","goal":q},"fly" if w.Profiles.flies(a) else "crawl"): return true
		if a.has("rt_walk") or a.has("rt_space") or w.Motor.point3(w,a).distance_to(before)>0.001: return true
	return false
static func settle_individual(w,a:Dictionary)->void:
	if not w.Profiles.solitary(a) or not w.Profiles.mobile(a) or not w.Profiles.stage(a,"adult") or w.Profiles.aquatic_resident(a) or a.custody!="wild" or a.has("underground") or not w.Defense.grounded(a) or w.Defense.active(a) or w.duel_of(a.uid)!="" or a.activity!="rest": return
	if a.has("ecology_home"):
		if w.expanded_formal_kanto and w.optional_due(a,60) and w.distance(w.pos(a.cell),w.pos(a.ecology_home))>12 and w.FoodSearch.habitat_evidence(w,a,w.pos(a.cell)) and not w.FoodSearch.habitat_evidence(w,a,w.pos(a.ecology_home)) and not w.Competition.avoids_home(w,a,w.pos(a.cell)):
			var old:Array=a.ecology_home.duplicate();a.ecology_home=w.xy(w.pos(a.cell));w.event("individual_range_relocated",a.uid,{"from":old,"center":a.ecology_home})
		return
	# A safe resting site is a real settlement even when hunger is 25–45.
	# Returning to it remains subordinate to food and water.
	a.ecology_home=w.xy(w.pos(a.cell))
	w.event("individual_range_settled",a.uid,{"center":a.ecology_home})
static func valid(w,rows:Variant,now:int)->bool:
	if not rows is Dictionary: return false
	for key in rows:
		if not key is String or key=="" or not w.Profiles.FAMILY.values().any(func(p):return p.get("tribe_family","")==key): return false
		var d:Variant=rows[key]
		if not d is Dictionary or not d.get("center") is Array or d.center.size()!=2 or not w.inside(w.pos(d.center)) or d.get("radius")!=RADIUS or not w.Combat.integral(d.get("occupied_hours")) or d.occupied_hours<0 or d.occupied_hours>24 or not d.get("claimed") is bool or not w.Combat.integral(d.get("last")) or d.last<0 or d.last>now: return false
	return true
