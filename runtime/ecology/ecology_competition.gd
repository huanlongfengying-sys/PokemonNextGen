extends RefCounted
const RegionAtlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
## Shared ecological conflict policy. No separate combat or inventory owner.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Strategy=preload("res://runtime/ecology/ecology_strategic_cognition.gd")
const COOLDOWN=180
static func recent(a:Dictionary,kind:String,other:String,now:int,minutes:int)->Dictionary:
	for i in range(a.memories.size()-1,-1,-1):
		var e:Dictionary=a.memories[i]
		if now-int(e.minute)>minutes: break
		if e.kind==kind and e.data.get("other","")==other: return e
	return {}
static func remember(w,a:Dictionary,kind:String,d:Dictionary)->void:
	w.event(kind,a.uid,d)
	Relations.remember(a,{"kind":kind,"minute":w.minute,"uid":a.uid,"data":d})
static func ready(w,a:Dictionary)->bool:
	return Profiles.stage(a,"adult") and Profiles.mobile(a) and a.custody=="wild" and not Profiles.aquatic_resident(a) and a.attached=="" and not a.get("space_airborne",false) and not a.has("rt_air") and not a.has("rt_space") and not w.Defense.active(a) and w.duel_of(a.uid)=="" and (not w.Tribes.on_duty(w,a.uid) or w.Tribes.border_arrived(w,a)) and not w.Birds.dependent(a) and not a.has("bird_hunt") and not a.has("caught_by") and a.courtship.is_empty() and a.leisure_id=="" and a.play_partner=="" and a.energy>=25 and a.hunger<75 and a.thirst<75 and a.sleep_pressure<90 and a.stress<70 and Vitals.percent(a)>=75 and int(a.get("spar_retry",0))<=w.minute
static func near(w,a:Dictionary,b:Dictionary)->bool:
	return w.region_id(w.pos(a.cell))==w.region_id(w.pos(b.cell)) and Motor.point(a).distance_to(Motor.point(b))<=96.0 and w.Habitat.sight_clear(w,Motor.point3(w,a)+Vector3(0,0,8),Motor.point3(w,b)+Vector3(0,0,8))
static func encounter_spacing(w,a:Dictionary,b:Dictionary)->bool:
	if not w.Defense.grounded(a) or not w.Defense.grounded(b): return false
	var p:=Motor.point(a); var q:=Motor.point(b)
	return p.distance_to(q)>0.01 and p.distance_to(q)<=96.0 and Motor.clear(w,a,p,p) and Motor.clear(w,b,q,q)
static func valid_slots(w,s:Dictionary)->bool:
	var p:Vector2i=w.pos(s.slots[0]); var q:Vector2i=w.pos(s.slots[1])
	# Rounded logical cells can differ from the original fractional positions.
	# The start journal is checked separately by restore.
	return w.region_id(p)==w.region_id(q) and Vector2(p-q).length()<=4.5
static func same_claim(a:Dictionary,b:Dictionary)->bool:
	if a.get("kind")!=b.get("kind") or a.get("resource")!=b.get("resource"): return false
	return a.get("center")==b.get("center") or (a.kind=="resource" and Vector2(a.center[0]-b.center[0],a.center[1]-b.center[1]).length()<=2)
static func flank(w,a:Dictionary,b:Dictionary)->Vector2:
	var p:=Motor.point(a); var q:=Motor.point(b); var delta:=q-p
	if absf(delta.x)<=1.5 or absf(delta.y)<=1.5 or delta.length()>96.0: return Vector2.ZERO
	# The body motor also protects projected sprite volume. Find an actual
	# unobstructed horizontal/vertical approach rather than repeatedly
	# paying for a diagonal dash whose body cannot reach contact.
	var choices:Array[Vector2]=[Vector2(p.x,q.y),Vector2(q.x,p.y)]
	choices.sort_custom(func(x,y):return p.distance_to(x)<p.distance_to(y))
	for goal in choices:
		if Motor.clear(w,a,p,goal): return goal-p
	return Vector2.ZERO
static func allies(w,a:Dictionary,b:Dictionary)->bool:
	var g:String=w.Tribes.group_of(w,a.uid)
	return (g!="" and g==w.Tribes.group_of(w,b.uid)) or a.uid in b.parents or b.uid in a.parents or w.PopulationLimit.guardian_pair(a,b) or int(a.relationships.get(b.uid,{}).get("trust",0))>=55 or int(b.relationships.get(a.uid,{}).get("trust",0))>=55
static func center(w,a:Dictionary)->Variant:
	if Profiles.solitary(a) and a.has("ecology_home"): return w.pos(a.ecology_home)
	var g:String=w.Tribes.group_of(w,a.uid)
	if g!="" and w.tribes[g].has("territory"): return w.pos(w.tribes[g].territory)
	var row:Dictionary=w.home_ranges.get(w.HomeRanges.family(w,a),{})
	if not Profiles.solitary(a) and row.get("claimed",false): return w.pos(row.center)
	return null
static func resource(w,a:Dictionary)->String:
	if w.resources.has(a.get("attached","")): return a.attached
	if w.resources.has(a.get("target","")) and a.activity in ["crawl","fly","drink","eat_leaf","eat_seed","nectar","sleep","rest","search_failed","graze","climb"]: return a.target
	var search:Dictionary=a.get("forage_search",{})
	var id:String=search.get("resource","")
	if int(search.get("until",-1))>w.minute and w.resources.has(id) and a.hunger>=20 and not search.get("patrol",false):return id
	return ""
const Berries=preload("res://runtime/ecology/ecology_berries.gd")
static func fruit_stock(r:Dictionary)->int:
	if r.kind=="berry":return int(r.stock) if Berries.wild_food(Berries.id_of(r)) else 0
	if Berries.is_plant(r) and Berries.wild_food(Berries.id_of(r)):return int(r.environment.products.fruit)
	return -1
static func demand(a:Dictionary,r:Dictionary)->bool:
	if r.kind=="water": return a.thirst>=25
	var fruit:=fruit_stock(r)
	if fruit>=0:return fruit>0 and a.hunger>=20
	if r.kind in ["tree","shrub","grass","reed","moss","litter"] and (a.sleep_pressure>=25 or a.activity in ["sleep","climb"]): return true
	var diet:String=Profiles.get_profile(a).get("diet","")
	return a.hunger>=20 and (r.kind==diet or (diet=="tree" and r.kind=="leaf"))
static func local_resource_center(w,a:Dictionary,b:Dictionary,r:Dictionary)->Variant:
	var pa:Vector2i=w.pos(a.cell); var pb:Vector2i=w.pos(b.cell)
	if r.kind!="water":
		var p:Vector2i=w.pos(r.cell)
		return p if w.distance(pa,p)<=3 and w.distance(pb,p)<=3 else null
	var best:Variant=null; var score:=999
	for y in range(-3,4):
		for x in range(-3,4):
			var p:=pa+Vector2i(x,y)
			var distance:int=w.distance(pa,p)+w.distance(pb,p)
			if w.distance(pa,p)>3 or w.distance(pb,p)>3 or distance>=score or not w.walkable(p): continue
			if not w.DIRS.any(func(d):return w.Entities.potable_at(w,p+d)): continue
			best=p; score=distance
	return best
static func rival_groups(w,a:Dictionary,b:Dictionary)->bool:
	var g:String=w.Tribes.group_of(w,a.uid);var h:String=w.Tribes.group_of(w,b.uid)
	return g!="" and h!="" and g!=h
static func contested(w,a:Dictionary,b:Dictionary)->Dictionary:
	var border:Dictionary=w.Tribes.border_claim(w,a,b)
	if not border.is_empty():return border
	var id:=resource(w,a)
	if id!="" and id==resource(w,b):
		var r:Dictionary=w.resources[id]
		var local:Variant=local_resource_center(w,a,b,r)
		var fruit:=fruit_stock(r)
		if local!=null and (fruit>0 if fruit>=0 else r.stock>0) and demand(a,r) and demand(b,r):
			var scarce:bool=fruit<=2 if fruit>=0 else float(r.stock)<=maxf(2.0,float(r.capacity)*0.45)
			if r.kind=="tree": scarce=scarce or r.occupants.size()>=maxi(1,w.Entities.tree_slots(r)-1)
			if scarce: return {"kind":"resource","resource":id,"center":w.xy(local)}
	if a.species_id=="HUMAN" and b.species_id=="HUMAN":
		var ours:String=w.Tribes.group_of(w,a.uid);var theirs:String=w.Tribes.group_of(w,b.uid)
		if ours!="" and theirs!="" and w.Tribes.Diplomacy.truce(w,w.tribes[ours],w.tribes[theirs]):return {}
	var home:Variant=center(w,a)
	var intent:=Strategy.region_goal(w,a)
	if home!=null and intent not in ["avoid","recover"] and (Profiles.territoriality(a)>=0.65 or rival_groups(w,a,b) and Profiles.territoriality(a)>=0.30 or intent=="expand") and w.Defense.grounded(a) and w.Defense.grounded(b) and a.energy>=50 and a.sleep_pressure<65 and w.distance(w.pos(a.cell),home)<=(6 if intent=="expand" else 4) and w.distance(w.pos(b.cell),home)<=(5 if intent=="expand" else 3):
		return {"kind":"territory","resource":"","center":w.xy(home)}
	return {}
static func power(w,a:Dictionary,b:Dictionary)->float:
	var s:Dictionary=w.individual.stats(a)
	var own:float=(float(a.hp)+float(s.ATTACK)+float(s.DEFENSE)+float(s.SPECIAL_ATTACK)*0.5)*float(a.energy)/100.0
	var g:String=w.Tribes.group_of(w,a.uid)
	if g!="":
		for uid in w.tribes[g].members:
			if uid!=a.uid and w.animals.has(uid) and ready(w,w.animals[uid]) and near(w,a,w.animals[uid]): own+=float(w.animals[uid].hp)*0.35
	return own*(0.75+float(Traits.traits(a).courage)*0.5)
static func valid_claim(w,d:Variant,resources:Dictionary)->bool:
	return d is Dictionary and d.get("kind") in ["resource","territory"] and d.get("resource") is String and d.get("center") is Array and d.center.size()==2 and w.Combat.integral(d.center[0]) and w.Combat.integral(d.center[1]) and w.inside(w.pos(d.center)) and (d.resource=="" if d.kind=="territory" else resources.has(d.resource) and (resources[d.resource].kind=="water" or resources[d.resource].cell==d.center))
static func avoids_home(w,a:Dictionary,p:Vector2i)->bool:
	for e in a.memories:
		if e.kind=="competition_yielded" and local_memory(w,e) and w.minute-int(e.minute)<COOLDOWN and w.distance(w.pos(e.data.center),p)<=4: return true
	return false
static func valid_memories(w,a:Dictionary,actors:Dictionary)->bool:
	for e in a.memories:
		if e.kind not in ["competition_warning","competition_warned","competition_yielded"]: continue
		var d:Dictionary=e.data
		if not d.get("other") is String or d.other==a.uid or not actors.has(d.other) or d.get("kind") not in ["resource","territory"] or not d.get("resource") is String or not d.get("center") is Array or d.center.size()!=2 or not w.Combat.integral(d.center[0]) or not w.Combat.integral(d.center[1]) or not memory_cell(w,d): return false
		if (d.kind=="territory")!=(d.resource==""): return false
	return true
static func hold_standoff(w,a:Dictionary)->bool:
	if not ready(w,a) or not w.Defense.grounded(a) or a.hunger>=35 or a.thirst>=45 or a.energy<65 or a.sleep_pressure>=55: return false
	for i in range(a.memories.size()-1,-1,-1):
		var e:Dictionary=a.memories[i]
		if w.minute-int(e.minute)>5: break
		if e.kind not in ["competition_warning","competition_warned"] or not local_memory(w,e) or w.minute-int(e.minute)!=5 or e.data.kind!="territory": continue
		var b:Dictionary=w.animals.get(e.data.other,{})
		if b.is_empty() or not ready(w,b) or not near(w,a,b) or allies(w,a,b): continue
		var claim:=contested(w,a,b) if e.kind=="competition_warning" else contested(w,b,a)
		if not same_claim(e.data,claim): continue
		w.Social.face(w,a,b)
		a.activity="observe"
		return true
	return false
static func avoidance_cost(w,a:Dictionary,id:String,goal:Variant=null)->int:
	if a.hunger>=75 or a.thirst>=75 or a.sleep_pressure>=75: return 0
	for e in a.memories:
		if e.kind=="competition_yielded" and local_memory(w,e) and w.minute-int(e.minute)<COOLDOWN and e.data.get("resource","")==id:
			if goal!=null and w.resources.get(id,{}).get("kind")=="water" and w.distance(w.pos(e.data.center),goal)>4: continue
			return 12
	return 0
static func relationship_loss(w,a:Dictionary,b:Dictionary)->void:
	Relations.contact(a,b.uid,0,w.minute)
	var r:Dictionary=a.relationships[b.uid]
	r.affinity=maxi(0,int(r.affinity)-8); r.trust=maxi(0,int(r.trust)-5)
static func yield_to(w,loser:Dictionary,winner:Dictionary,claim:Dictionary)->void:
	var d:=claim.duplicate(true); d.other=winner.uid
	remember(w,loser,"competition_yielded",d)
	Strategy.record(w,winner,loser,claim)
	loser.spar_retry=maxi(int(loser.get("spar_retry",0)),w.minute+COOLDOWN)
	relationship_loss(w,loser,winner)
	if loser.hp>0 and loser.alive:
		w.SpatialMotion.release(loser)
		if claim.kind=="resource" and fruit_stock(w.resources.get(claim.resource,{"kind":""}))>=0:
			w.FoodSearch.reject(w,loser,claim.resource,w.pos(claim.center),"competition_yielded")
		w.FoodSearch.abandon(loser)
		w.Defense.alert(w,loser,winner.uid,w.pos(winner.cell),"competition")
		if w.Defense.active(loser):
			var goal:Vector2i=w.Defense.escape_goal(w,loser,w.pos(winner.cell))
			if goal!=w.pos(loser.cell): w.approach(loser,{"id":"","goal":goal},"crawl")
static func tick(w)->void:
	var state:Dictionary={}
	while not advance_tick(w,state):pass

# One ordered actor admission per unit of biological work. All state
# remains inside the current logical tick; no save or new fixed step
# can observe a partially completed competition transaction.
static func advance_tick(w,state:Dictionary)->bool:
	if state.is_empty():
		if not w.kanto_test_profile or not w.realtime_combat_enabled or w.minute%5!=0: return true
		var bins:Dictionary={}; var ids:Array=w.animals.keys(); ids.sort();var eligible:Array=[]
		for uid in ids:
			var a:Dictionary=w.animals[uid]
			if not ready(w,a): continue
			eligible.append(uid)
			var p:Vector2i=w.pos(a.cell); var k:=Vector2i(floori(p.x/4.0),floori(p.y/4.0))
			if not bins.has(k): bins[k]=[]
			bins[k].append(uid)
		# A bounded rotating admission queue, following the existing stable-UID
		# tick buckets. Independent regions must not starve behind early UIDs.
		var regional_counts:Dictionary={}; var handled:Dictionary={}
		var offset:int=posmod(int(w.minute/5),eligible.size()) if eligible.size()>6 else 0
		state.merge({"bins":bins,"eligible":eligible,"offset":offset,"regional_counts":regional_counts,"handled":handled,"cursor":0})
	var eligible:Array=state.eligible
	var i:int=int(state.cursor)
	if i>=eligible.size():return true
	state.cursor=i+1
	var offset:int=state.offset
	var bins:Dictionary=state.bins
	var regional_counts:Dictionary=state.regional_counts
	var handled:Dictionary=state.handled
	var uid:String=eligible[(offset+i)%eligible.size()]
	var a:Dictionary=w.animals[uid]
	if handled.has(uid) or not ready(w,a): return int(state.cursor)>=eligible.size()
	var p:Vector2i=w.pos(a.cell); var k:=Vector2i(floori(p.x/4.0),floori(p.y/4.0))
	var region:int=w.region_id(p)
	if int(regional_counts.get(region,0))>=3: return int(state.cursor)>=eligible.size()
	var candidates:Array=[]
	for y in range(-1,2):
		for x in range(-1,2): candidates.append_array(bins.get(k+Vector2i(x,y),[]))
	candidates.sort()
	for other in candidates:
		if uid==other or handled.has(other): continue
		var b:Dictionary=w.animals[other]
		if not ready(w,b) or allies(w,a,b) or Profiles.prey_for(a,b) or Profiles.prey_for(b,a) or not near(w,a,b): continue
		if Profiles.territoriality(a)<0.30 and Profiles.territoriality(b)<0.30 and Profiles.same_family(a,b): continue
		if not recent(a,"competition_yielded",b.uid,w.minute,COOLDOWN).is_empty() or not recent(b,"competition_yielded",a.uid,w.minute,COOLDOWN).is_empty(): continue
		var claim:=contested(w,a,b)
		if claim.is_empty(): continue
		if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid);w.wake_cohort_actor(b.uid)
		if not ready(w,a) or not ready(w,b) or claim!=contested(w,a,b):continue
		var warning:=recent(a,"competition_warning",b.uid,w.minute,30)
		if warning.is_empty() or not same_claim(warning.data,claim):
			if not recent(b,"competition_warning",a.uid,w.minute,30).is_empty(): continue
			var d:=claim.duplicate(true); d.other=b.uid
			w.Social.face(w,a,b); w.Social.face(w,b,a)
			remember(w,a,"competition_warning",d)
			var observed:=claim.duplicate(true); observed.other=a.uid
			Relations.remember(b,{"kind":"competition_warned","minute":w.minute,"uid":b.uid,"data":observed})
			if claim.kind=="territory":
				for actor in [a,b]:
					if w.Defense.grounded(actor) and actor.activity=="rest" and actor.hunger<35 and actor.thirst<45 and actor.energy>=65 and actor.sleep_pressure<55:
						actor.activity="observe"
			relationship_loss(w,a,b); relationship_loss(w,b,a)
		elif w.minute>int(warning.minute):
			var ratio:=power(w,a,b)/maxf(1.0,power(w,b,a))
			if Strategy.known_loss(w,b,a) and ratio>=0.85:yield_to(w,b,a,claim)
			elif Strategy.known_loss(w,a,b) and ratio<=1.15:yield_to(w,a,b,claim)
			elif ratio>1.35 or float(Traits.traits(b).courage)<0.30: yield_to(w,b,a,claim)
			elif ratio<0.72 or float(Traits.traits(a).courage)<0.30: yield_to(w,a,b,claim)
			elif start_group_contest(w,a,b,claim,warning):pass
			elif rival_groups(w,a,b) and (w.Tribes.border_arrived(w,a) or w.Tribes.border_arrived(w,b)) and w.minute-int(warning.minute)<20:continue
			elif w.Combat.start_competition(w,a,b,claim): pass
			elif claim.kind=="resource" and (not w.Combat.can_continue(a,false,true) or not w.Combat.can_continue(b,false,true)):
				# Critical biological priority can resolve a standoff without
				# granting stock or forcing another exhausting fight.
				if maxf(a.hunger,a.thirst)>maxf(b.hunger,b.thirst)+8: yield_to(w,b,a,claim)
				elif maxf(b.hunger,b.thirst)>maxf(a.hunger,a.thirst)+8: yield_to(w,a,b,claim)
				else: continue
			else: continue
		else: continue
		handled[uid]=true; handled[other]=true
		regional_counts[region]=int(regional_counts.get(region,0))+1
		break
	return int(state.cursor)>=eligible.size()
## Only present, ready and motivated members may escalate a prior local
## warning. Existing group combat owns all physical damage and stamina.
static func start_group_contest(w,a:Dictionary,b:Dictionary,claim:Dictionary,warning:Dictionary)->bool:
	if not rival_groups(w,a,b) or warning!=recent(a,"competition_warning",b.uid,w.minute,30) or warning.is_empty() or warning.minute>=w.minute or w.minute-int(warning.minute)>30 or not same_claim(warning.data,claim) or claim!=contested(w,a,b):return false
	if not ready(w,a) or not ready(w,b) or allies(w,a,b) or not near(w,a,b):return false
	var sides:Array=[]
	for root in [a,b]:
		var group:String=w.Tribes.group_of(w,root.uid)
		var members:Array=[root.uid]
		var ids:Array=w.tribes[group].members.keys();ids.sort()
		for uid in ids:
			if uid==root.uid or members.size()>=3:continue
			var c:Dictionary=w.animals[uid]
			if not ready(w,c) or not near(w,root,c) or not w.Realtime.native_ready(c) or not w.Defense.grounded(c) or c.energy<50 or c.sleep_pressure>=65 or not w.Combat.can_continue(c,false,true):continue
			if claim.kind=="resource" and (resource(w,c)!=claim.resource or not demand(c,w.resources[claim.resource])):continue
			if claim.kind=="territory" and w.distance(w.pos(c.cell),w.pos(claim.center))>4:continue
			members.append(uid)
		sides.append(members)
	if sides[0].size()<2 or sides[1].size()<2:return false
	var ids:Array=sides[0]+sides[1]
	if not w.admit_combat(ids,true):return false
	var token:String="spar:%08d"%w.next_duel;var edges:Array=[]
	for x in sides[0]:
		for y in sides[1]:
			var c:Dictionary=w.animals[x];var d:Dictionary=w.animals[y]
			if not allies(w,c,d) and near(w,c,d) and encounter_spacing(w,c,d) and not Profiles.prey_for(c,d) and not Profiles.prey_for(d,c):edges.append({"source":x,"target":y,"contest":token})
	if not w.Realtime.Group.connected(ids,edges):return false
	for uid in ids:
		var c:Dictionary=w.animals[uid]
		if not w.Realtime.Group.live_member(w,c) or not Motor.clear(w,c,Motor.point(c),Motor.point(c)) or c.energy<50 or c.sleep_pressure>=65 or not w.Realtime.native_ready(c) or not w.Combat.can_continue(c,false,true):return false
	# No manufactured hit: the original warning and the current resource
	# claim are the authority for this specific contact graph.
	var evidence:Dictionary={"session":token,"sides":sides,"tribes":[w.Tribes.group_of(w,a.uid),w.Tribes.group_of(w,b.uid)],"claim":claim.duplicate(true),"warning_minute":int(warning.minute),"edges":edges.duplicate(true)}
	w.event("tribe_conflict_intent",a.uid,evidence)
	if not w.Realtime.Group.start(w,ids,true,edges):return false
	for group in evidence.tribes:
		if w.tribes[group].get("mission",{}).get("kind")=="border_watch":w.Tribes.end_mission(w,w.tribes[group],"contested")
	return true
static func group_claim(w,s:Dictionary)->Dictionary:
	for e in w.recent_events("tribe_conflict_intent"):
		if e.data.session==s.id:return e.data
	return {}
# The original claim remains immutable. Outsiders only lend real
# combat support; they never become tribal members or own the resource.
static func contest_sides(w,s:Dictionary)->Array:
	var claim:=group_claim(w,s)
	if claim.is_empty():return []
	var sides:Array=claim.sides.duplicate(true)
	for e in w.recent_events("group_member_joined"):
		if e.data.get("session")==s.id and e.uid in s.ids and int(e.data.side) in [0,1] and e.uid not in sides[int(e.data.side)]:sides[int(e.data.side)].append(e.uid)
	return sides
static func support_edges(w,s:Dictionary,actor:Dictionary,side:int)->Array:
	if side not in [0,1] or actor.is_empty() or actor.species_id!="HUMAN" or w.duel_of(actor.uid)!="" or not w.Realtime.Group.live_member(w,actor) or not w.Realtime.native_ready(actor) or s.rt.ending!="":return []
	var sides:=contest_sides(w,s)
	if sides.size()!=2:return []
	var who:String=w.HumanNPC.owner(actor);var at:Vector2i=w.pos(actor.cell)
	var nearby:=false
	for uid in sides[side]:
		var ally:Dictionary=w.animals[uid]
		if not ally.alive or ally.hp<=0 or s.rt.get("retired",{}).has(uid):continue
		if ally.species_id=="HUMAN" and w.HumanNPC.owner(ally)==who:continue
		# No guaranteed safe side for an unfamiliar human, even when the
		# player attacks that side's rival.
		if int(w.Trainer.relation(ally,who).trust)<8 or w.Relations.interaction_attitude(ally,who,w.minute)<=0:return []
		if w.Trainer.physical_contact(w,at,ally,5):nearby=true
	if not nearby:return []
	var edges:Array=[]
	for uid in sides[1-side]:
		var enemy:Dictionary=w.animals[uid]
		if not enemy.alive or enemy.hp<=0 or s.rt.get("retired",{}).has(uid):continue
		if w.Trainer.physical_contact(w,at,enemy,5) and w.Realtime.connected_pair(w,actor,enemy):edges.append({"source":actor.uid,"target":uid,"self_intent":true})
	return edges
static func support_side(w,s:Dictionary,target:String)->int:
	var sides:=contest_sides(w,s)
	if sides.size()!=2:return -1
	for i in range(2):
		if target in sides[i]:return 1-i
	return -1
static func settle_group(w,s:Dictionary,result:String)->void:
	var row:=group_claim(w,s)
	if row.is_empty():return
	var sides:=contest_sides(w,s)
	var damage:Array=[0,0];var actual:=0
	for e in w.recent_events("hit"):
		if e.data.get("session","")!=s.id:continue
		for i in range(2):
			if e.data.attacker in sides[i] and e.uid in sides[1-i]:
				damage[i]+=int(e.data.amount);actual+=1
	var winner:=-1
	if result in ["knockout","round_limit"] and actual>0:
		var standing:Array=[0,0]
		for i in range(2):
			for uid in sides[i]:
				if w.animals[uid].hp>0 and w.animals[uid].alive and not s.rt.get("retired",{}).has(uid):standing[i]+=1
		if standing[0]>0 and standing[1]==0 and damage[0]>0:winner=0
		elif standing[1]>0 and standing[0]==0 and damage[1]>0:winner=1
		elif result=="round_limit":
			if damage[0]>damage[1]*1.25:winner=0
			elif damage[1]>damage[0]*1.25:winner=1
		if winner>=0:
			var standing_ids:Array=row.sides[winner].filter(func(uid):return w.animals[uid].alive and w.animals[uid].hp>0)
			var leader:Dictionary=w.animals[standing_ids[0]] if not standing_ids.is_empty() else {}
			for uid in row.sides[1-winner]:
				var loser:Dictionary=w.animals[uid]
				if not leader.is_empty() and loser.alive and loser.hp>0 and w.duel_of(uid)=="":yield_to(w,loser,leader,row.claim)
	var receipt:Dictionary={"session":s.id,"sides":row.sides,"claim":row.claim,"damage":damage,"winner":winner,"result":result}
	if sides!=row.sides:receipt.participants=sides
	w.event("tribe_conflict_ended",s.ids[0],receipt)
	if winner>=0 and row.claim.kind=="territory":
		w.event("territory_victory",row.sides[winner][0],{"tribe":row.tribes[winner],"other":row.tribes[1-winner],"cell":row.claim.center.duplicate(),"amount":damage[winner]})
static func settle(w,s:Dictionary,result:String)->void:
	var a:Dictionary=w.animals[s.ids[0]]; var b:Dictionary=w.animals[s.ids[1]]
	for p in [a,b]:
		p.spar_retry=w.minute+COOLDOWN
		p.activity="rest"
	var damage:Dictionary={a.uid:0,b.uid:0}
	for e in w.events:
		if e.kind=="hit" and e.data.get("session","")==s.id and damage.has(e.data.get("attacker","")):
			damage[e.data.attacker]+=int(e.data.amount)
	var winner:Dictionary={}; var loser:Dictionary={}
	if damage[a.uid]>0 and (b.hp==0 or (result=="round_limit" and damage[a.uid]>damage[b.uid]*1.25)): winner=a; loser=b
	elif damage[b.uid]>0 and (a.hp==0 or (result=="round_limit" and damage[b.uid]>damage[a.uid]*1.25)): winner=b; loser=a
	if not winner.is_empty(): yield_to(w,loser,winner,s.competition)
	w.event("competition_ended",a.uid,{"session":s.id,"other":b.uid,"winner":winner.get("uid",""),"result":result,"actions":s.turn,"damage":damage})

static func local_memory(w,e:Dictionary)->bool:
	return e.data.get("region",w.get_meta("region_id",RegionAtlas.ANCHOR))==w.get_meta("region_id",RegionAtlas.ANCHOR)
static func memory_cell(w,d:Dictionary)->bool:
	if not d.has("region"):return w.inside(w.pos(d.center))
	if not w.has_meta("region_id") or not RegionAtlas.valid_id(d.region):return false
	return Rect2i(Vector2i.ZERO,RegionAtlas.dimensions(d.region)).has_point(w.pos(d.center))
