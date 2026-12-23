extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Persistent social groups. The registry is the sole membership owner;
## all actors keep their original UID and relationship records.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Strategy=preload("res://runtime/ecology/ecology_strategic_cognition.gd")
const Settlement=preload("res://runtime/ecology/ecology_human_settlement.gd")
const Diplomacy=preload("res://runtime/ecology/ecology_human_diplomacy.gd")
const CAPACITY:=20
const INTERVAL:=60
const CONFIRM_MINUTES:=120
const POLICY=Profiles.Registry.TRIBE_POLICIES
static func family(a:Dictionary)->String:
	return str(Profiles.get_profile(a).get("tribe_family",""))
static func living(a:Dictionary)->bool: return a.alive and a.custody=="wild" and POLICY.has(family(a))
static func mature(a:Dictionary)->bool:
	return living(a) and not Profiles.HumanSpecies.child(a) and not Profiles.solitary(a) and not a.is_egg and a.species_id in POLICY[family(a)].mature and (a.stage_age>=POLICY[family(a)].maturity or a.get("player_avatar",false) and a.species_id=="HUMAN")
static func candidate(a:Dictionary)->bool:
	return mature(a) and a.hp>0 and Vitals.percent(a)>=65 and not Injury.needs_rest(a)
# Derived only during a synchronous social pass; snapshots keep one registry.
# Transient UID buckets, never a second actor store. Exact range stays with caller.
static func index_contact(grid:Dictionary,uid:String,at:Vector2i,radius:int)->void:
	var key:=at/(radius+1)
	if not grid.has(key):grid[key]=[]
	grid[key].append(uid)

static func neighbors(grid:Dictionary,at:Vector2i,radius:int,reach:int=-1)->Array:
	var key:=at/(radius+1)
	var span:=1 if reach<=radius else ceili(float(reach)/(radius+1))
	var ids:Array=[]
	for y in range(-span,span+1):
		for x in range(-span,span+1):
			var cell:=key+Vector2i(x,y)
			if grid.has(cell):ids.append_array(grid[cell])
	return ids

static func membership(w)->Dictionary:
	var index:Dictionary={}
	for id in w.tribes:
		for uid in w.tribes[id].members:index[uid]=id
	return index

static func group_of(w,uid:String)->String:
	if w.has_meta("social_members"):return w.get_meta("social_members").get(uid,"")
	for id in w.tribes:
		if w.tribes[id].members.has(uid): return id
	return ""
static func on_duty(w,uid:String)->bool:
	# Native autonomous combat asks the ordinary duty admission gate.
	# Explicit trainer challenges are outside this scoped scheduler call.
	if w.get_meta("autonomous_combat_boundary",false) and w.HumanNPC.Adventure.reserved(w,w.animals.get(uid,{})):return true
	var id:=group_of(w,uid)
	return id!="" and w.tribes[id].get("mission",{}).get("slots",{}).has(uid)
static func bond(a:Dictionary,b:Dictionary,now:int)->bool:
	var r:Dictionary=a.relationships.get(b.uid,{})
	return int(r.get("contact_minutes",0))>=30 and int(r.get("trust",0))>=4 and int(r.get("affinity",0))>=10 and int(r.get("last_contact",-1))>=now-4320
static func compatible(w,a:Dictionary,b:Dictionary,negotiated:bool=false)->bool:
	return a.uid!=b.uid and mature(a) and mature(b) and family(a)==family(b) and w.distance(w.pos(a.cell),w.pos(b.cell))<=6 and (bond(a,b,w.minute) and bond(b,a,w.minute) or negotiated and Diplomacy.negotiated(a,b,w.minute)) and Traits.willing(a,b,"social") and Traits.willing(b,a,"social")
static func create(w,a:Dictionary,b:Dictionary,negotiated:bool=false)->String:
	if not compatible(w,a,b,negotiated) or group_of(w,a.uid)!="" or group_of(w,b.uid)!="": return ""
	var id:String="tribe:%06d"%w.next_tribe; w.next_tribe+=1
	w.tribes[id]={"id":id,"family":family(a),"created":w.minute,"members":{a.uid:w.minute,b.uid:w.minute},"leader":"","nominee":"","nominated_at":-1,"leader_since":-1,"last_invite":-1}
	if w.has_meta("social_members"):
		var index:Dictionary=w.get_meta("social_members")
		index[a.uid]=id;index[b.uid]=id
	w.event("tribe_formed",a.uid,{"tribe":id,"partner":b.uid}); w.event("tribe_joined",b.uid,{"tribe":id})
	return id
static func admit(w,id:String,a:Dictionary,kin:bool=false,negotiated:bool=false)->bool:
	if not w.tribes.has(id) or not living(a) or group_of(w,a.uid)!="": return false
	if Profiles.solitary(a) and Profiles.stage(a,"adult"): return false
	var g:Dictionary=w.tribes[id]
	if family(a)!=g.family or g.members.size()>=CAPACITY: return false
	var accepted:=false
	for uid in g.members:
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty():continue
		if kin and (uid in a.parents or a.get("family_guardian","")==uid) and b.alive: accepted=true; break
		if not kin and compatible(w,a,b,negotiated): accepted=true; break
	if not accepted: return false
	if g.get("mission",{}).get("kind","")=="migration": end_mission(w,g,"membership_changed")
	if w.has_meta("social_members"):w.get_meta("social_members")[a.uid]=id
	g.members[a.uid]=w.minute; w.event("tribe_joined",a.uid,{"tribe":id,"kin":kin}); return true
static func inherit(w,a:Dictionary)->void:
	if mature(a): return
	for parent in a.parents+([a.family_guardian] if a.has("family_guardian") else []):
		var id:=group_of(w,parent)
		if id!="" and admit(w,id,a,true): return
static func clear_leader(w,g:Dictionary,reason:String)->void:
	if g.leader!="": w.event("tribe_leader_left",g.leader,{"tribe":g.id,"reason":reason})
	if not g.get("mission",{}).is_empty(): end_mission(w,g,"leader_changed")
	g.leader=""; g.leader_since=-1; g.nominee=""; g.nominated_at=-1
	g.erase("strategy")
	# A leadership vacancy doesn't erase another member's paid labor.
	# A departing worker still loses their own assignment in leave().
	if g.members.size()<2:g.erase("human_work")
	if reason!="succession":g.erase("public_priority")
static func leave(w,uid:String,reason:String)->void:
	if reason=="death" and w.animals.get(uid,{}).get("species_id","")=="HUMAN":
		load("res://runtime/ecology/ecology_human_family.gd").succeed_facilities(w,w.animals[uid])
	var id:=group_of(w,uid)
	if id=="": return
	var g:Dictionary=w.tribes[id]
	resolve_challenge(w,g)
	if g.leader==uid: clear_leader(w,g,reason)
	if g.nominee==uid: g.nominee=""; g.nominated_at=-1
	if uid in g.get("split_members",[]): g.split_candidate=""; g.split_members=[]; g.split_since=-1
	if g.get("mission",{}).get("slots",{}).has(uid): end_mission(w,g,"member_left")
	if w.has_meta("social_members"):w.get_meta("social_members").erase(uid)
	g.members.erase(uid); w.event("tribe_left",uid,{"tribe":id,"reason":reason})
	if g.get("human_work",{}).get("worker","")==uid:
		var goal:String=g.human_work.goal
		g.erase("human_work")
		if g.leader!="" and g.members.size()>=2 and not g.has("public_priority"):g.public_priority=goal
	if g.members.size()<2: clear_leader(w,g,"too_few_members")
	if g.members.is_empty():
		if reason!="unification" and g.family=="human" and g.has("territory"):w.event("settlement_abandoned",uid,{"tribe":id,"cell":g.territory.duplicate(),"reason":reason})
		w.tribes.erase(id)
static func aptitude(w,a:Dictionary,g:Dictionary)->float:
	var stats:Dictionary=w.individual.stats(a); var strength:=0.0; var experience:=0.0
	for key in ["HP","ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]: strength+=float(stats[key])
	var own_strength:=strength; var max_strength:=maxf(1,strength); var trust:=0.0; var n:=0
	for uid in g.members:
		var b:Dictionary=w.animals[uid]
		if not mature(b): continue
		var bs:Dictionary=w.individual.stats(b); strength=0.0
		for key in bs: strength+=float(bs[key])
		max_strength=maxf(max_strength,strength)
		if uid==a.uid: continue
		trust+=float(b.relationships.get(a.uid,{}).get("trust",0))/100.0; n+=1
	experience=clampf(float(a.stage_age)/10080.0,0,1)
	var weights:Array=POLICY[g.family].weights
	return own_strength/max_strength*weights[0]+trust/maxi(1,n)*weights[1]+experience*weights[2]+float(Traits.derived(w,a).leadership)*weights[3]
static func resign(w,g:Dictionary,reason:String="retired")->bool:
	if g.leader=="": return false
	var uid:String=g.leader
	g.retired=uid; g.retired_until=w.minute+1440
	clear_leader(w,g,reason); return true
static func elect(w,g:Dictionary)->void:
	var ids:Array=g.members.keys(); ids.sort(); var voters:Array=[]; var candidates:Array=[]; var scores:Dictionary={}
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if mature(a): voters.append(uid)
		if candidate(a) and not (g.get("retired","")==uid and int(g.get("retired_until",0))>w.minute): candidates.append(uid); scores[uid]=aptitude(w,a,g)
	if g.leader!="" and g.leader not in candidates: clear_leader(w,g,"unfit")
	if voters.size()<2 or candidates.is_empty():
		clear_leader(w,g,"too_few_adults"); return
	var quorum:=floori(float(voters.size()-1)/2.0)+1
	var votes:Dictionary={}
	for uid in voters:
		var a:Dictionary=w.animals[uid]; var best:=""; var value:=-1.0
		for cid in candidates:
			if cid==uid: continue
			var b:Dictionary=w.animals[cid]
			if not bond(a,b,w.minute) or not Traits.willing(a,b,"social"): continue
			var r:Dictionary=a.relationships[cid]
			var v:float=float(r.trust)*0.005+float(r.affinity)*0.003+float(scores[cid])*0.2+(0.06 if cid==g.leader else 0.0)
			if v>value: best=cid; value=v
		if best!="": votes[best]=int(votes.get(best,0))+1
	var winner:=""; var best_votes:=0; var best_score:=-1.0
	for uid in candidates:
		var count:int=votes.get(uid,0)
		if count<quorum: continue
		if count>best_votes or (count==best_votes and float(scores[uid])>best_score): winner=uid; best_votes=count; best_score=scores[uid]
	if g.leader!="" and int(votes.get(g.leader,0))>=quorum:
		if winner=="" or best_votes<=int(votes.get(g.leader,0)): winner=g.leader
	if winner==g.leader: g.nominee=""; g.nominated_at=-1; return
	if g.nominee!=winner or g.nominated_at<0:
		g.nominee=winner; g.nominated_at=w.minute
		if winner!="": w.event("tribe_nominated",winner,{"tribe":g.id,"support":best_votes})
		return
	if g.nominated_at<0 or w.minute-int(g.nominated_at)<CONFIRM_MINUTES: return
	var old:String=g.leader
	clear_leader(w,g,"succession" if winner!="" else "lost_support")
	if winner!="":
		g.leader=winner; g.leader_since=w.minute
		w.event("tribe_leader_elected",winner,{"tribe":g.id,"previous":old,"support":best_votes,"voters":voters.size()})
static func organize(w,g:Dictionary)->void:
	if g.leader=="" or (g.last_invite>=0 and w.minute-int(g.last_invite)<360): return
	var a:Dictionary=w.animals[g.leader]
	if not candidate(a) or not Leisure.eligible(a) or a.leisure_id!="" or w.duel_of(a.uid)!="" or a.social>=75 or not g.get("mission",{}).is_empty(): return
	var ids:Array=g.members.keys(); ids.sort()
	for uid in ids:
		var b:Dictionary=w.animals[uid]
		if uid==a.uid or not Leisure.eligible(b) or b.leisure_id!="" or w.duel_of(uid)!="" or b.social>=85 or w.distance(w.pos(a.cell),w.pos(b.cell))>5 or not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social"): continue
		g.last_invite=w.minute
		var mode:="companion"
		if POLICY[g.family].formation and w.continuous_space_enabled and a.energy>=75 and b.energy>=75 and Leisure.Tasks.available(w,a,"formation_flight"): mode="formation_flight"
		if not Leisure.start(w,a,mode): return
		var session:Dictionary=w.activities[a.leisure_id]
		if not Leisure.join(w,session,b,"performer",Leisure.slot_for(w,session,b)): Leisure.remove(w,a); return
		w.event("tribe_gathering",a.uid,{"tribe":g.id,"session":session.id,"partner":uid}); return
static func territory(w,g:Dictionary)->Vector2i:
	if g.has("territory"): return w.pos(g.territory)
	var uid:String=g.leader
	if uid=="": return Vector2i(-1,-1)
	return w.pos(w.animals[uid].cell)
# A coordinated patrol represents the household's actual food and
# territory interest, not the individual's momentary hunger alone.
static func border_ready(w,a:Dictionary)->bool:
	return candidate(a) and not Profiles.aquatic_resident(a) and w.Defense.grounded(a) and w.Competition.ready(w,a) and w.Combat.can_continue(a,false,true) and a.energy>=50 and a.sleep_pressure<65 and not a.has("rt_walk") and not a.has("underground") and a.leisure_id==""
static func border_arrived(w,a:Dictionary)->bool:
	var id:=group_of(w,a.uid)
	if id=="":return false
	var m:Dictionary=w.tribes[id].get("mission",{})
	return m.get("kind")=="border_watch" and m.slots.has(a.uid) and not a.has("rt_walk") and not a.has("rt_space") and w.pos(a.cell)==w.pos(m.slots[a.uid]) and w.Defense.grounded(a)
static func border_home(w,g:Dictionary)->Vector2i:
	if g.has("territory"):return w.pos(g.territory)
	var range:Dictionary=w.home_ranges.get(g.family,{})
	if range.get("claimed",false):return w.pos(range.center)
	return territory(w,g)
static func border_radius(w,g:Dictionary)->int:
	return clampi(int(Profiles.get_profile(w.animals[g.leader]).get("range_radius",w.HomeRanges.RADIUS)),4,w.HomeRanges.RADIUS)
# Existing witnessed friction is shared information for planning. It
# decays after a day and never grants a hit or a hostility edge.
static func dispute_pressure(w,g:Dictionary,h:Dictionary,p:Vector2i)->float:
	var score:=0.0
	for uid in g.members:
		for e in w.animals[uid].memories:
			if w.minute-int(e.minute)>1440 or e.kind not in ["competition_warning","competition_warned","competition_yielded"] or not w.Competition.local_memory(w,e):continue
			if e.data.get("other","") not in h.members or w.distance(w.pos(e.data.center),p)>4:continue
			score+=2.0*(1.0-float(w.minute-int(e.minute))/1440.0)
	return minf(8.0,score)
static func border_claim(w,a:Dictionary,b:Dictionary)->Dictionary:
	if not border_arrived(w,a):return {}
	var id:=group_of(w,a.uid);var rival:=group_of(w,b.uid)
	if rival=="" or rival==id:return {}
	var g:Dictionary=w.tribes[id];var h:Dictionary=w.tribes[rival]
	if h.leader=="" or POLICY[g.family].food!=POLICY[h.family].food or Diplomacy.truce(w,g,h):return {}
	var m:Dictionary=g.mission;var p:Vector2i=w.pos(m.center)
	if not w.resources.has(m.resource) or w.resources[m.resource].stock<=0:return {}
	if w.distance(border_home(w,g),p)>border_radius(w,g) or w.distance(border_home(w,h),p)>border_radius(w,h) or w.distance(w.pos(b.cell),p)>3:return {}
	return {"kind":"territory","resource":"","center":m.center.duplicate()}
static func plan_border(w,g:Dictionary)->bool:
	if g.leader=="" or g.members.size()<2 or not g.get("mission",{}).is_empty() or w.minute-int(g.get("last_mission",-1440))<180:return false
	var a:Dictionary=w.animals[g.leader]
	if not border_ready(w,a):return false
	var ids:Array=[a.uid]
	for uid in g.members:
		if uid==a.uid or ids.size()>=3:continue
		var b:Dictionary=w.animals[uid]
		if border_ready(w,b) and bond(b,a,w.minute) and Traits.willing(b,a,"social"):ids.append(uid)
	if ids.size()<2:return false
	var home:=border_home(w,g);var options:Array=[]
	for id in w.tribes:
		if id==g.id:continue
		var h:Dictionary=w.tribes[id]
		if remote_owned(w,h):continue
		if h.leader=="" or h.members.size()<2 or POLICY[h.family].food!=POLICY[g.family].food or Diplomacy.truce(w,g,h):continue
		var other:=border_home(w,h)
		if w.distance(home,other)>border_radius(w,g)+border_radius(w,h):continue
		for rid in w.indexed_resource_ids(POLICY[g.family].food,home,border_radius(w,g)):
			var r:Dictionary=w.resources[rid]
			if r.stock<=0:continue
			var p:Vector2i=w.pos(r.cell)
			if w.distance(home,p)>border_radius(w,g) or w.distance(other,p)>border_radius(w,h) or w.distance(w.pos(a.cell),p)>16:continue
			# Prefer the most useful shared patch; scarcity increases the
			# reason to inspect, but stock is never altered by planning.
			var distance:int=w.distance(home,p)+w.distance(other,p)
			var score:float=float(r.stock)/maxf(1.0,float(r.capacity))*8.0-float(distance)+dispute_pressure(w,g,h,p)
			options.append({"id":r.id,"score":score,"p":p})
	if options.is_empty():return false
	options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
	for opt in options.slice(0,3):
		if start_mission(w,g,"border_watch",opt.id,ids,opt.p):
			if not g.has("territory"):g.territory=w.xy(home)
			return true
	return false
static func available(w,a:Dictionary)->bool:
	return not Profiles.aquatic_resident(a) and Leisure.eligible(a) and a.leisure_id=="" and w.duel_of(a.uid)=="" and a.energy>=65 and a.hunger<30 and a.thirst<40 and a.invitation_retry<=w.minute
static func food_score(w,center:Vector2i,family_id:String="caterpie")->float:
	var food:=0.0; var trees:=0.0; var water:=999
	var food_kind:String=POLICY[family_id].food
	var keys:Array=w.indexed_resource_ids(food_kind,center,8).duplicate()
	if food_kind!="tree":keys.append_array(w.indexed_resource_ids("tree",center,8))
	var seen:Dictionary={}
	for id in keys:
		if seen.has(id):continue
		seen[id]=true
		var r:Dictionary=w.resources[id]
		if w.distance(center,w.pos(r.cell))>8: continue
		if r.kind==food_kind: food+=float(r.stock)
		elif r.kind=="tree": trees+=float(r.stock)/float(POLICY[family_id].tree_divisor)
	for b in w.indexed_banks(center,24): water=mini(water,w.distance(center,b))
	return food+trees-maxf(0.0,float(water-8))*3.0
static func choose_slots(w,ids:Array,center:Vector2i,radius:int=4,reserve:bool=false)->Dictionary:
	var slots:Dictionary={}; var virtual_group:Dictionary={"center":w.xy(center),"mode":"companion","members":{}}
	if reserve:
		for g in w.tribes.values():
			for uid in g.get("mission",{}).get("slots",{}):
				if uid not in ids:virtual_group.members[uid]={"slot":g.mission.slots[uid]}
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		var candidates:Array=[]
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if absi(x)+absi(y)>radius: continue
				var dest:=center+Vector2i(x,y)
				if dest==w.player_obstacle or not w.walkable(dest) or not Leisure.slot_clear(w,virtual_group,a,dest): continue
				if w.spatial_motion_enabled and not w.SpatialMotion.landing_clear(w,a,dest): continue
				var path:Array=w.route(w.pos(a.cell),dest,Profiles.flies(a))
				if path.is_empty() and w.pos(a.cell)!=dest: continue
				candidates.append({"p":dest,"cost":path.size()+w.distance(center,dest)*0.5})
		if candidates.is_empty(): return {}
		candidates.sort_custom(func(a,b):return a.cost<b.cost if a.cost!=b.cost else w.key(a.p)<w.key(b.p))
		var slot:Array=w.xy(candidates[0].p)
		slots[uid]=slot; virtual_group.members[uid]={"slot":slot}
	return slots
static func start_mission(w,g:Dictionary,kind:String,resource:String,ids:Array,center:Vector2i)->bool:
	if not g.get("mission",{}).is_empty() or g.leader=="" or g.leader not in ids or ids.is_empty() or ids.size()>CAPACITY or not w.resources.has(resource): return false
	if not w.inside(center) or w.distance(center,w.pos(w.resources[resource].cell))>1: return false
	var seen:Dictionary={}; var leader:Dictionary=w.animals[g.leader]
	for uid in ids:
		if seen.has(uid) or not g.members.has(uid) or not (border_ready(w,w.animals[uid]) if kind=="border_watch" else available(w,w.animals[uid])): return false
		if uid!=g.leader and (not bond(w.animals[uid],leader,w.minute) or not Traits.willing(w.animals[uid],leader,"social")): return false
		seen[uid]=true
	if kind=="migration" and (ids.size()!=g.members.size() or ids.size()<2): return false
	if kind not in ["migration","patrol","nursery_watch","border_watch"]: return false
	if kind=="border_watch" and ids.size()<2:return false
	if kind=="nursery_watch":
		var egg:String=w.resources[resource].get("nest",{}).get("egg","")
		if not g.members.has(egg) or not w.animals[egg].is_egg or not w.animals[egg].alive: return false
	var slots:=choose_slots(w,ids,center,4 if kind=="migration" else 1 if kind=="border_watch" else 2,kind=="border_watch")
	if slots.is_empty(): return false
	g.mission={"kind":kind,"resource":resource,"center":w.xy(center),"slots":slots,"started":w.minute,"watch":0,"leader":g.leader}
	g.last_mission=w.minute
	w.event("tribe_mission_started",g.leader,{"tribe":g.id,"kind":kind,"resource":resource,"members":ids.duplicate()}); return true
static func end_mission(w,g:Dictionary,result:String)->void:
	var m:Dictionary=g.get("mission",{})
	if m.is_empty(): return
	if result!="complete" and w.continuous_space_enabled:
		for uid in m.slots:
			if not w.animals.has(uid): continue
			var actor:Dictionary=w.animals[uid]
			# Cancel only this mission's owned route. A newer urgent
			# resource journey belongs to the survival controller.
			if actor.target==g.id: w.Motor.cancel_navigation(actor)
	if result=="complete" and m.kind=="migration": g.territory=m.center.duplicate()
	if result=="complete" and m.kind=="patrol" and int(m.watch)>=15 and POLICY[g.family].patrol_record and w.animals.has(m.leader): w.animals[m.leader].bird_last_patrol=w.minute
	if w.animals.has(m.leader) and result not in ["leader_changed","member_left","membership_changed"]:
		Strategy.feedback(w.animals[m.leader],m.kind,result=="complete")
	w.event("tribe_mission_finished" if result=="complete" else "tribe_mission_cancelled",m.leader,{"tribe":g.id,"kind":m.kind,"resource":m.resource,"result":result,"watch":m.watch})
	g.mission={}
static func advance_mission(w,g:Dictionary)->void:
	var m:Dictionary=g.get("mission",{})
	if m.is_empty(): return
	if g.leader!=m.leader or w.minute-int(m.started)>120 or not w.resources.has(m.resource): end_mission(w,g,"timeout_or_invalid"); return
	if m.kind=="migration" and m.slots.size()!=g.members.size(): end_mission(w,g,"membership_changed"); return
	if m.kind=="nursery_watch":
		var egg:String=w.resources[m.resource].get("nest",{}).get("egg","")
		if not g.members.has(egg) or not w.animals[egg].is_egg or not w.animals[egg].alive: end_mission(w,g,"nursery_changed"); return
	var ids:Array=m.slots.keys(); ids.sort(); var arrived:=true
	for uid in ids:
		if not g.members.has(uid) or not w.animals.has(uid): end_mission(w,g,"missing_member"); return
		var a:Dictionary=w.animals[uid]
		var bird_travel:bool=Profiles.bird(a) and Profiles.mobile(a) and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and w.duel_of(uid)=="" and not w.Defense.active(a) and not a.has("rt_air") and not a.has("bird_hunt") and not a.has("bird_carry") and a.energy>=35 and a.hunger<50 and a.thirst<55
		if m.kind=="border_watch":
			if not candidate(a) or not w.Combat.can_continue(a,false,true) or w.duel_of(uid)!="" or w.Defense.active(a) or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty():end_mission(w,g,"needs_or_other_action");return
			continue
		if not available(w,a) and not bird_travel and not (w.continuous_space_enabled and Leisure.eligible(a,true) and a.leisure_id=="" and w.duel_of(uid)=="" and a.energy>=35 and a.hunger<50 and a.thirst<55): end_mission(w,g,"needs_or_other_action"); return
	for uid in ids:
		var a:Dictionary=w.animals[uid]; var goal:Vector2i=w.pos(m.slots[uid])
		if a.has("rt_space") or a.has("rt_walk"): arrived=false; continue
		if w.pos(a.cell)!=goal:
			w.approach(a,{"id":g.id,"goal":goal},"fly" if Profiles.flies(a) else "seek_play"); arrived=false
		elif w.spatial_motion_enabled and not w.SpatialMotion.arrive(w,a,goal): arrived=false
		else:
			a.activity="observe"; a.target=m.resource
			var delta:Vector2i=w.pos(w.resources[m.resource].cell)-w.pos(a.cell)
			if delta!=Vector2i.ZERO: a.direction=6 if delta.x>0 and absi(delta.x)>absi(delta.y) else 4 if delta.x<0 and absi(delta.x)>absi(delta.y) else 2 if delta.y>0 else 8
	if not arrived: m.watch=0; return
	m.watch=int(m.watch)+5
	if m.watch>=(60 if m.kind=="border_watch" else 15): end_mission(w,g,"complete")
static func protected_nursery(w,p:Vector2i)->bool:
	# A guard's physical presence discourages friendly sparring near the
	# nursery. No invented predator, damage, or invulnerable egg.
	for g in w.tribes.values():
		var m:Dictionary=g.get("mission",{})
		if m.get("kind","")!="nursery_watch" or int(m.get("watch",0))<=0 or not w.resources.has(m.resource): continue
		var r:Dictionary=w.resources[m.resource]
		if w.distance(p,w.pos(r.cell))>3: continue
		for uid in m.slots:
			var a:Dictionary=w.animals[uid]
			if a.alive and a.activity in ["rest","observe"] and a.hunger<30 and a.thirst<40 and w.pos(a.cell)==w.pos(m.slots[uid]) and w.distance(w.pos(a.cell),w.pos(r.cell))<=3: return true
	return false
static func plan_duty(w,g:Dictionary,goal:String="")->void:
	if g.leader=="" or not g.get("mission",{}).is_empty() or w.minute-int(g.get("last_mission",-1440))<480: return
	var leader:Dictionary=w.animals[g.leader]
	if not available(w,leader): return
	var home:=territory(w,g)
	if not g.has("territory"): g.territory=w.xy(home)
	var ids:Array=g.members.keys(); ids.sort()
	# Existing egg on an actual tree: a healthy willing adult may watch it.
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if goal in ["","nursery_watch"] and a.is_egg and a.attached!="" and w.resources.has(a.attached) and w.distance(w.pos(leader.cell),w.pos(a.cell))<=8:
			if start_mission(w,g,"nursery_watch",a.attached,[leader.uid],w.pos(a.cell)): return
	var threatened:bool=w.Defense.hazard_memory(w,leader,home)
	var here:=food_score(w,home,g.family); var best:Dictionary={}; var best_score:=0.0 if threatened else here+20.0
	if threatened:goal="migration"
	var patrol:Dictionary={}; var patrol_cost:=999
	var keys:Array=w.indexed_resource_ids(POLICY[g.family].food,w.pos(leader.cell),12).duplicate(); keys.sort()
	var strategic_target:String=g.get("strategy",{}).get("target","")
	if goal=="migration" and w.resources.has(strategic_target):
		var r:Dictionary=w.resources[strategic_target]
		if r.stock>0 and not w.Defense.hazard_memory(w,leader,w.pos(r.cell)) and w.distance(home,w.pos(r.cell))>=6 and start_mission(w,g,"migration",r.id,ids,w.pos(r.cell)):return
	for id in keys:
		var r:Dictionary=w.resources[id]
		if r.kind!=POLICY[g.family].food or r.stock<=0: continue
		var p:Vector2i=w.pos(r.cell); var d:int=w.distance(w.pos(leader.cell),p)
		if d<3 or d>12: continue
		if goal in ["","migration"] and w.distance(home,p)>=6 and not w.Defense.hazard_memory(w,leader,p):
			var score:=food_score(w,p,g.family)
			if score>best_score: best_score=score; best=r
		if d<patrol_cost and w.distance(home,p)<=8: patrol=r; patrol_cost=d
	# Migration only with every member able and willing to travel; never
	# abandon immobile eggs or pupae and then call it a whole-group migration.
	if goal in ["","migration"] and not best.is_empty() and (here<65.0 or goal=="migration") and start_mission(w,g,"migration",best.id,ids,w.pos(best.cell)): return
	if not patrol.is_empty(): start_mission(w,g,"patrol",patrol.id,[leader.uid],w.pos(patrol.cell))
static func challenge(w,g:Dictionary,uid:String)->bool:
	if g.leader=="" or uid==g.leader or not g.members.has(uid) or not g.get("challenge",{}).is_empty() or w.minute-int(g.get("last_challenge",-1440))<1440: return false
	var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[g.leader]
	if not candidate(a) or not candidate(b) or w.HumanNPC.Adventure.reserved(w,a) or w.HumanNPC.Adventure.reserved(w,b) or aptitude(w,a,g)<aptitude(w,b,g)*0.85: return false
	if not w.Combat.start(w,uid,b.uid): return false
	g.challenge={"session":w.duel_of(uid),"challenger":uid,"incumbent":b.uid}; g.last_challenge=w.minute
	w.event("tribe_challenge",uid,{"tribe":g.id,"leader":b.uid,"session":g.challenge.session}); return true
static func resolve_challenge(w,g:Dictionary)->void:
	var c:Dictionary=g.get("challenge",{})
	if c.is_empty() or w.duels.has(c.session): return
	var result:="interrupted"; var winner:=""
	for e in w.events:
		if e.kind=="spar_finished" and e.data.get("session","")==c.session: result=e.data.result
	if result in ["knockout","round_limit"] and w.animals.has(c.challenger) and w.animals.has(c.incumbent):
		var a:Dictionary=w.animals[c.challenger]; var b:Dictionary=w.animals[c.incumbent]
		var ap:float=float(a.hp)/float(w.individual.stats(a).HP); var bp:float=float(b.hp)/float(w.individual.stats(b).HP)
		if ap!=bp: winner=a.uid if ap>bp else b.uid
	w.event("tribe_challenge_resolved",c.challenger,{"tribe":g.id,"session":c.session,"result":result,"winner":winner})
	g.challenge={}
	# Victory is evidence, never a forced transfer or artificial trust bonus.
static func split(w,g:Dictionary)->bool:
	if g.leader=="" or g.members.size()<4 or not g.get("mission",{}).is_empty() or not g.get("challenge",{}).is_empty(): return false
	var ids:Array=g.members.keys(); ids.sort()
	var old:Dictionary=w.animals[g.leader]; var faction:Array=[]; var chosen:=""
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if uid==g.leader or not candidate(a): continue
		var followers:Array=[uid]
		for other in ids:
			var b:Dictionary=w.animals[other]
			if other in [uid,g.leader] or not mature(b) or not compatible(w,a,b): continue
			if float(b.relationships[uid].trust)>=float(b.relationships.get(old.uid,{}).get("trust",0))+25.0 and not bond(b,old,w.minute): followers.append(other)
		if followers.size()>faction.size() and followers.size()<=g.members.size()-2: faction=followers; chosen=uid
	if faction.size()<2: g.split_candidate=""; g.split_since=-1; return false
	if g.get("split_candidate","")!=chosen or g.get("split_members",[])!=faction:
		g.split_candidate=chosen; g.split_members=faction; g.split_since=w.minute; return false
	if w.minute-int(g.split_since)<1440: return false
	if g.get("human_work",{}).has("progress") and g.human_work.worker in faction:return false
	# No parent is taken from a dependent egg or pupa in this initial policy.
	for uid in g.members:
		if not mature(w.animals[uid]) and w.animals[uid].parents.any(func(p):return p in faction): return false
	var new_id:String="tribe:%06d"%w.next_tribe; w.next_tribe+=1
	var members:Dictionary={}
	for uid in faction:
		leave(w,uid,"fission"); members[uid]=w.minute
	w.tribes[new_id]={"id":new_id,"family":g.family,"created":w.minute,"members":members,"leader":"","nominee":"","nominated_at":-1,"leader_since":-1,"last_invite":-1}
	g.split_candidate=""; g.split_since=-1; g.split_members=[]
	if w.has_meta("social_members"):
		for uid in faction:w.get_meta("social_members")[uid]=new_id
	w.event("tribe_split",chosen,{"tribe":g.id,"new_tribe":new_id,"members":faction}); return true
static func remote_owned(w,g:Dictionary)->bool:
	return "habitat_records" in w and not g.members.is_empty() and g.members.keys().all(func(uid):return w.habitat_records.has(uid))

# One ordinary paid exchange on the existing hourly social event. A
# challenge is evidence of strength, not automatic succession. Complex
# cave/air/active transactions still belong to their real native owner.
static func cohort_challenge(w,g:Dictionary,uid:String,budgets:Dictionary)->bool:
	if g.leader=="" or g.leader==uid or not g.members.has(uid) or not g.get("challenge",{}).is_empty() or not g.get("mission",{}).is_empty() or w.minute-int(g.get("last_challenge",-1440))<1440:return false
	var a:Dictionary=w.animals.get(uid,{});var b:Dictionary=w.animals.get(g.leader,{})
	if a.is_empty() or b.is_empty() or not candidate(a) or not candidate(b) or aptitude(w,a,g)<aptitude(w,b,g)*0.85:return false
	if not Strategy.same_medium(a,b) or a.has("underground") or Profiles.aquatic_resident(a):return false
	for actor in [a,b]:
		if not Strategy.contest_ready(w,actor,budgets,true) or int(budgets.get(actor.uid,0))<10 or not w.Combat.can_continue(actor,false,true) or Vitals.percent(actor)<85:return false
	var from:Vector2i=w.pos(a.cell);var to:Vector2i=w.pos(b.cell)
	if w.distance(from,to)>3 or from==to:return false
	var shape:Array=w.SpatialMotion.cached_shape(w,a)
	if not w.SpatialMotion.solid_clear(w,a,Vector3(from.x*32.0,from.y*32.0,0.0),Vector3(to.x*32.0,to.y*32.0,0.0),shape):return false
	var exchange=w.Combat.CohortConflict
	var pa:Dictionary=exchange.choice(w,a,b);var pb:Dictionary=exchange.choice(w,b,a)
	if pa.is_empty() or pb.is_empty():return false
	var la:int=a.level;var lb:int=b.level;var ca:int=Vitals.maximum(a);var cb:int=Vitals.maximum(b)
	var id:String="tribe_challenge:"+g.id+":"+str(w.minute)
	var da:=0;var db:=0;var actions:=0
	var first:bool=w.individual.stats(a).SPEED>=w.individual.stats(b).SPEED
	if first:
		var n:int=exchange.attack(w,a,b,pa,id);da=maxi(0,n);actions+=int(n>=0)
		if b.hp>0:
			n=exchange.attack(w,b,a,pb,id);db=maxi(0,n);actions+=int(n>=0)
	else:
		var n:int=exchange.attack(w,b,a,pb,id);db=maxi(0,n);actions+=int(n>=0)
		if a.hp>0:
			n=exchange.attack(w,a,b,pa,id);da=maxi(0,n);actions+=int(n>=0)
	if actions==0:return false
	for actor in [a,b]:
		budgets[actor.uid]-=10;actor.spar_retry=w.minute+INTERVAL
		var foe:Dictionary=b if actor.uid==a.uid else a
		var amount:int=da if actor.uid==a.uid else db
		var level:int=lb if actor.uid==a.uid else la
		var cap:int=cb if actor.uid==a.uid else ca
		if amount>0:
			var base:float=float(w.individual.species(foe).base_exp)*float(level)/5.0*0.35*minf(1.0,float(amount)/maxf(1.0,cap))*0.65*w.Experience.repetition(w,actor,"spar")
			w.Experience.grant(w,actor,level,base,"battle_practice",false,{"cohort_event":id,"enemy":foe.uid,"damage":amount})
	var ap:float=float(a.hp)/maxf(1.0,ca);var bp:float=float(b.hp)/maxf(1.0,cb)
	var winner:String=a.uid if ap>bp else b.uid if bp>ap else ""
	g.last_challenge=w.minute
	w.event("remote_tribe_challenge_resolved",uid,{"tribe":g.id,"incumbent":b.uid,"winner":winner,"event":id,"damage":[da,db],"actions":actions,"minutes":10})
	return true

# Ordinary social contacts and governance run on population events. Active
# missions/challenges are never approximated here; admission keeps them native.
static func refresh_members(w,g:Dictionary)->void:
	for uid in g.members.keys():
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not living(a):leave(w,uid,"unavailable");continue
		if Profiles.solitary(a) and Profiles.stage(a,"adult"):leave(w,uid,"solitary");continue
		if not mature(a) or w.minute-int(g.members[uid])<4320:continue
		var connected:=false
		for other in g.members:
			if other==uid:continue
			var b:Dictionary=w.animals.get(other,{})
			if b.is_empty() or not living(b):continue
			if w.distance(w.pos(a.cell),w.pos(b.cell))<=8 or bond(a,b,w.minute):
				connected=true;break
		if not connected:leave(w,uid,"separated")

static func recruit(w,a:Dictionary,b:Dictionary)->bool:
	var human:bool=a.species_id=="HUMAN" and b.species_id=="HUMAN"
	if human and (a.get("player_avatar",false) or b.get("player_avatar",false)):return false
	if not compatible(w,a,b,human):return false
	var first:=group_of(w,a.uid);var second:=group_of(w,b.uid)
	if first=="" and second=="":return create(w,a,b,human)!=""
	if first=="":return admit(w,second,a,false,human)
	if second=="":return admit(w,first,b,false,human)
	return false

static func leadership(w,g:Dictionary,budgets:Variant=null)->void:
	if g.leader!="":
		var leader:Dictionary=w.animals[g.leader]
		if Vitals.percent(leader)<70 and leader.stage_age>Profiles.adult_lifespan_minutes(leader)*0.85:resign(w,g,"old_age")
	elect(w,g)
	if g.family=="human" or g.leader=="" or g.nominee=="" or g.nominee==g.leader:return
	if float(Traits.traits(w.animals[g.nominee]).courage)<=0.65:return
	if budgets==null:challenge(w,g,g.nominee)
	else:cohort_challenge(w,g,g.nominee,budgets)

static func cohort_tick(w,budgets:Dictionary)->void:
	if not w.load_identity():return
	w.set_meta("social_members",membership(w))
	var groups:Array=w.tribes.keys();groups.sort()
	for id in groups:
		if not w.tribes.has(id):continue
		var g:Dictionary=w.tribes[id]
		if not g.get("mission",{}).is_empty() or not g.get("challenge",{}).is_empty() or not g.members.keys().all(func(uid):return w.animals.has(uid)):continue
		refresh_members(w,g)
	# Bucket boundaries are not social barriers. Rank actual reachable contacts.
	var buckets:Dictionary={}
	var centers:Dictionary={}
	for uid in budgets:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not mature(a) or a.hp<=0 or a.hunger>=40 or a.thirst>=48 or a.energy<45 or a.has("region_journey") or a.has("underground") or a.attached!="" or int(budgets[uid])<10:continue
		var key:String=family(a)
		var sector:Vector2i=w.pos(a.cell)
		if not buckets.has(key):buckets[key]={}
		index_contact(buckets[key],uid,sector,6);centers[uid]=sector
	var ids:Array=centers.keys();ids.sort()
	var matched:Dictionary={}
	for uid in ids:
		if matched.has(uid):continue
		var a:Dictionary=w.animals[uid];var best:="";var score:=-INF
		var cells:Dictionary=buckets[family(a)]
		for other in neighbors(cells,centers[uid],6):
			if other==uid or matched.has(other):continue
			var b:Dictionary=w.animals[other];var distance:int=w.distance(w.pos(a.cell),w.pos(b.cell))
			if distance>6 or not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social"):continue
			var value:float=float(Relations.affinity(a,other))-float(distance)
			if value>score or value==score and other<best:best=other;score=value
		if best=="":continue
		var b:Dictionary=w.animals[best]
		matched[uid]=true;matched[best]=true
		for member in [a,b]:
			Profiles.Size.pay_energy(member,maxf(0.0,float(member.energy)-0.5));member.social=minf(100.0,float(member.social)+2.0)
			budgets[member.uid]=int(budgets[member.uid])-10
		Relations.contact(a,b.uid,10,w.minute,true);Relations.contact(b,a.uid,10,w.minute,true)
		w.event("remote_tribe_contact",uid,{"partner":best,"minutes":10})
		var first:=group_of(w,uid);var second:=group_of(w,best)
		if first=="" or second=="":recruit(w,a,b)
		elif first!=second and a.species_id=="HUMAN" and b.species_id=="HUMAN":
			if w.tribes[first].leader==uid and w.tribes[second].leader==best:
				Diplomacy.autonomous_union(w,a,b)
	for uid in budgets:
		var a:Dictionary=w.animals.get(uid,{})
		if not a.is_empty() and living(a) and group_of(w,uid)=="":inherit(w,a)
	groups=w.tribes.keys();groups.sort()
	for id in groups:
		var g:Dictionary=w.tribes[id]
		if g.members.size()<2 or not g.members.keys().all(func(uid):return w.animals.has(uid)) or not g.get("mission",{}).is_empty() or not g.get("challenge",{}).is_empty():continue
		leadership(w,g,budgets)
		split(w,g)
		if g.leader!="":
			var leader:Dictionary=w.animals[g.leader]
			if not g.has("territory"):g.territory=leader.cell.duplicate()
			if g.family!="human":Strategy.plan_group(w,g,str(POLICY[g.family].food))
			w.event("remote_tribe_hour",g.leader,{"tribe":id,"members":g.members.size(),"territory":g.territory})

	w.remove_meta("social_members")

static func tick(w)->void:
	var live_groups:Array=w.tribes.keys().filter(func(id):return not remote_owned(w,w.tribes[id])); live_groups.sort()
	for id in live_groups:
		advance_mission(w,w.tribes[id]); resolve_challenge(w,w.tribes[id])
	if w.minute%INTERVAL!=0: return
	w.set_meta("social_members",membership(w))
	var groups:Array=w.tribes.keys().filter(func(id):return not remote_owned(w,w.tribes[id])); groups.sort()
	for id in groups:
		var g:Dictionary=w.tribes[id]
		refresh_members(w,g)
	var ids:Array=w.animals.keys(); ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not living(a) or group_of(w,uid)!="": continue
		inherit(w,a)
		if group_of(w,uid)!="" or not mature(a): continue
		# Both bond and negotiated membership require an actual relationship.
		var known:Array=a.relationships.keys();known.sort()
		for other in known:
			if w.animals.has(other) and recruit(w,a,w.animals[other]):break
	groups=w.tribes.keys().filter(func(id):return not remote_owned(w,w.tribes[id])); groups.sort()
	for id in groups:
		var g:Dictionary=w.tribes[id]
		if g.members.size()<2: continue
		leadership(w,g)
		if g.leader!="" and g.family!="human":
			var goal:=Strategy.plan_group(w,g,str(POLICY[g.family].food))
			if w.Defense.hazard_memory(w,w.animals[g.leader],territory(w,g)):goal="migration"
			if goal=="gather":organize(w,g)
			elif goal=="border_watch":
				if not plan_border(w,g):plan_duty(w,g,"patrol")
			elif goal!="recover":plan_duty(w,g,goal)
		split(w,g)
	w.remove_meta("social_members")
	Strategy.contests(w,{},false,func(a,b):return Strategy.native_cave_withdraw(w,a,b))
static func integral(v:Variant)->bool: return (v is int or v is float) and is_finite(float(v)) and v==floor(float(v))
static func valid(groups:Variant,actors:Dictionary,now:int,next:Variant,bounds:Vector2i=Vector2i(64,48))->bool:
	if not groups is Dictionary or not integral(next) or next<1: return false
	var seen:Dictionary={}
	for id in groups:
		var g:Variant=groups[id]
		if not id is String or not id.begins_with("tribe:") or not id.get_slice(":",1).is_valid_int() or int(id.get_slice(":",1))<1 or int(id.get_slice(":",1))>=next or id!="tribe:%06d"%int(id.get_slice(":",1)): return false
		if not g is Dictionary or g.get("id")!=id or not POLICY.has(g.get("family")) or not g.get("members") is Dictionary or g.members.is_empty() or g.members.size()>CAPACITY: return false
		for key in ["created","nominated_at","leader_since","last_invite"]:
			if not integral(g.get(key)) or g[key]< -1 or g[key]>now: return false
		if g.created<0: return false
		for uid in g.members:
			if seen.has(uid) or not actors.has(uid) or not living(actors[uid]) or family(actors[uid])!=g.family or not integral(g.members[uid]) or g.members[uid]<g.created or g.members[uid]>now: return false
			seen[uid]=true
		for key in ["leader","nominee"]:
			var uid:Variant=g.get(key)
			if not uid is String or (uid!="" and (not g.members.has(uid) or not mature(actors[uid]))): return false
		if (g.leader=="")!=(g.leader_since==-1) or (g.leader!="" and g.leader_since<g.created): return false
		if g.nominee!="" and (g.nominated_at<g.created or g.nominee==g.leader): return false
		if g.has("territory") and not valid_cell(g.territory,bounds): return false
		if not Strategy.valid_group(g,now,bounds):return false
		if not Settlement.valid_work(g,now,bounds):return false
		for field in ["last_mission","last_challenge","retired_until","split_since","last_strategy_work"]:
			if g.has(field) and (not integral(g[field]) or g[field]< -1 or g[field]>now+(1440 if field=="retired_until" else 0)): return false
		if g.has("retired") and (not g.retired is String or not actors.has(g.retired)): return false
		var m:Variant=g.get("mission",{})
		if not m is Dictionary: return false
		if not m.is_empty():
			if m.get("kind") not in ["migration","patrol","nursery_watch","border_watch"] or m.get("leader")!=g.leader or g.leader=="" or not m.get("resource") is String or not valid_cell(m.get("center"),bounds) or not m.get("slots") is Dictionary or not m.slots.has(g.leader): return false
			if not integral(m.get("started")) or m.started<g.created or m.started>now or not integral(m.get("watch")) or (int(m.watch)%5!=0 or m.watch<0 or m.watch>=(60 if m.kind=="border_watch" else 15)): return false
			if m.kind=="migration" and m.slots.size()!=g.members.size(): return false
			if m.kind=="border_watch" and (m.slots.size()<2 or m.slots.size()>3):return false
			var slots:Array=[]
			for uid in m.slots:
				if not g.members.has(uid) or not valid_cell(m.slots[uid],bounds) or m.slots[uid] in slots: return false
				slots.append(m.slots[uid])
		var c:Variant=g.get("challenge",{})
		if not c is Dictionary: return false
		if not c.is_empty():
			if not c.get("session") is String or not c.get("challenger") is String or not c.get("incumbent") is String or c.challenger==c.incumbent or not actors.has(c.challenger) or not actors.has(c.incumbent): return false
		if g.has("split_members"):
			if not g.split_members is Array or g.split_members.size()>CAPACITY: return false
			var split_seen:Dictionary={}
			for uid in g.split_members:
				if not uid is String or not actors.has(uid) or split_seen.has(uid): return false
				split_seen[uid]=true
	return true
static func valid_cell(p:Variant,bounds:Vector2i=Vector2i(64,48))->bool:
	return p is Array and p.size()==2 and integral(p[0]) and integral(p[1]) and p[0]>=0 and p[0]<bounds.x and p[1]>=0 and p[1]<bounds.y
