extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const Reproduction=preload("res://runtime/ecology/ecology_reproduction.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Real rendezvous at a free tree, mutual eligibility, contact time and one egg.
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Nests=preload("res://runtime/ecology/ecology_nests.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
static func defaults(a:Dictionary)->void:
	if not a.has("courtship"): a.courtship={}
	if not a.has("courtship_retry"): a.courtship_retry=0
static func ready(w,a:Dictionary)->bool:
	return not a.has("underground") and Reproduction.ready(w,a)
static func related(a:Dictionary,b:Dictionary)->bool:
	if a.uid in b.parents or b.uid in a.parents or a.get("family_guardian","")==b.uid or b.get("family_guardian","")==a.uid: return true
	for p in a.parents:
		if p in b.parents: return true
	return false
static func cancel(w,a:Dictionary,reason:String="interrupted")->void:
	if a.courtship.is_empty(): return
	var partner:String=a.courtship.partner; w.Motor.cancel_navigation(a); a.courtship={}; a.courtship_retry=w.minute+60
	if w.spatial_motion_enabled:
		var counts:Dictionary=w.totals.get("courtship_end_reasons",{})
		counts[reason]=int(counts.get(reason,0))+1
		w.totals.courtship_end_reasons=counts
	if w.animals.has(partner):
		var b:Dictionary=w.animals[partner]
		if b.courtship.get("partner","")==a.uid: w.Motor.cancel_navigation(b); b.courtship={}; b.courtship_retry=w.minute+60
static func tree_reserved(w,tree:String,uid:String,query:Dictionary={})->bool:
	# The pair's own live rendezvous is the reservation; no duplicated
	# stock or invisible occupancy. Death/cancellation releases it.
	# Only an explicitly read-only search may group its existing claims.
	if not query.is_empty() and w.expanded_formal_kanto and w.get_meta("exact_job_prune",true):
		if not query.has("reserved_tree_uid") or query.reserved_tree_uid!=uid:
			var reserved:Dictionary={}
			for a in w.animals.values():
				var id:String=a.courtship.get("tree","")
				if id!="" and a.alive and a.uid!=uid and a.courtship.get("partner","")!=uid:reserved[id]=true
			query.reserved_tree_uid=uid;query.reserved_trees=reserved
		return query.reserved_trees.has(tree)
	for a in w.animals.values():
		if a.alive and a.courtship.get("tree","")==tree and a.uid!=uid and a.courtship.get("partner","")!=uid:
			return true
	return false
static func plan(w,a:Dictionary,b:Dictionary)->bool:
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid);w.wake_cohort_actor(b.uid)
	if not w.Profiles.same_family(a,b): return false
	var best:Dictionary={}; var best_cost:=99999
	for r in w.resources.values():
		if r.kind!="tree" or r.stock<60 or not Nests.can_accept(w,r): continue
		if not r.occupants.is_empty():
			if not w.spatial_motion_enabled or r.occupants.any(func(uid):return uid not in [a.uid,b.uid] and (not Nests.multi(w,r) or not (w.animals[uid].is_egg or w.Birds.dependent(w.animals[uid])) or w.branch_slot(w.animals[uid])<2)): continue
		if r.occupants.size()+int(a.uid not in r.occupants)+int(b.uid not in r.occupants)>=w.Entities.tree_slots(r): continue
		if w.spatial_motion_enabled and w.animals.values().any(func(p):return p.uid not in [a.uid,b.uid] and p.courtship.get("tree","")==r.id): continue
		var slots:Array=w.available_cells(r,false)
		if w.spatial_motion_enabled:
			# Approach from opposite sides of the actual canopy instead of
			# sending both adults through the same landing corridor.
			var root:Vector2i=w.pos(r.cell)
			var left:=root+Vector2i.LEFT; var right:=root+Vector2i.RIGHT
			if left not in slots or right not in slots: continue
			slots=[left,right]
		if slots.size()<2: continue
		for x in slots:
			for y in slots:
				if x==y: continue
				var cost:int=w.distance(w.pos(a.cell),x)+w.distance(w.pos(b.cell),y)
				var left_branch:=0 if x.x<w.pos(r.cell).x else 1
				var right_branch:=1-left_branch
				if w.spatial_motion_enabled:
					# A rendezvous owns two distinct outer branches from the
					# beginning. A previously attached participant can stay.
					if a.attached==r.id and w.branch_slot(a)!=left_branch: continue
					if b.attached==r.id and w.branch_slot(b)!=right_branch: continue
					if not Space.branch_load_clear(w,a,r,left_branch,w.Profiles.Size.mass_kg(w,b) if b.uid not in r.occupants else 0.0): continue
					if not Space.branch_load_clear(w,b,r,right_branch,w.Profiles.Size.mass_kg(w,a) if a.uid not in r.occupants else 0.0): continue
					if Space.overlaps(a,Space.branch_position(w,r,left_branch),b,Space.branch_position(w,r,right_branch)) or Space.projected_overlap(a,Space.branch_position(w,r,left_branch),b,Space.branch_position(w,r,right_branch)): continue
					if Space.collision_count(w,a,Space.branch_position(w,r,left_branch),true)>0: continue
					if Space.collision_count(w,b,Space.branch_position(w,r,right_branch),true)>0: continue
					var nest:=Nests.choose(w,r)
					var preferred:int=int(nest.get("slot",-1))
					if Nests.egg_slot(w,r,a,b,left_branch,right_branch,preferred)<0: continue
					# Prefer a usable existing nursery over unnecessary fresh
					# construction, without bypassing mutual willingness.
					if Nests.usable(r): cost-=3
				if cost<best_cost: best_cost=cost; best={"tree":r.id,"a":w.xy(x),"b":w.xy(y),"a_branch":left_branch,"b_branch":right_branch}
	if best.is_empty() or best_cost>24: return false
	for p in [a,b]:
		Leisure.remove(w,p)
		if not w.spatial_motion_enabled: w.detach(p)
	a.courtship={"partner":b.uid,"tree":best.tree,"slot":best.a,"minutes":0,"started":w.minute}
	b.courtship={"partner":a.uid,"tree":best.tree,"slot":best.b,"minutes":0,"started":w.minute}
	if w.spatial_motion_enabled:
		a.courtship.branch=best.a_branch; b.courtship.branch=best.b_branch
		w.totals.courtship_planned=int(w.totals.get("courtship_planned",0))+1
	w.event("courtship_started",a.uid,{"partner":b.uid,"tree":best.tree}); return true
static func tick(w)->void:
	if w.kanto_test_profile: kanto_tick(w)
	var ids:Array=w.animals.keys(); ids.sort(); var handled:Dictionary={}
	for id in ids:
		var a:Dictionary=w.animals[id]
		if a.courtship.is_empty() or handled.has(id): continue
		if a.courtship.get("mode","")=="kanto": continue
		var c:Dictionary=a.courtship
		if not w.animals.has(c.partner): cancel(w,a); continue
		var b:Dictionary=w.animals[c.partner]; handled[id]=true; handled[b.uid]=true
		if not ready(w,a) or not ready(w,b): cancel(w,a,"needs"); continue
		if b.courtship.get("partner","")!=id or not w.resources.has(c.tree): cancel(w,a,"invalid"); continue
		if w.minute-int(c.started)>120: cancel(w,a,"timeout"); continue
		if (not w.continuous_space_enabled and (a.activity not in ["rest","courtship","nest_build"] or b.activity not in ["rest","courtship","nest_build"])) or w.Defense.active(a) or w.Defense.active(b): cancel(w,a,"priority"); continue
		var arrived:=true
		for p in [a,b]:
			var goal:Vector2i=w.pos(p.courtship.slot)
			if p.has("rt_walk") or p.has("rt_space") or p.has("rt_air"): arrived=false; continue
			if w.pos(p.cell)!=goal:
				w.approach(p,{"id":c.tree,"goal":goal},"fly"); arrived=false
		if not arrived: continue
		var r:Dictionary=w.resources[c.tree]
		if r.occupants.size()>2 and not Nests.multi(w,r): cancel(w,a); continue
		if w.spatial_motion_enabled:
			var on_branches:=true
			for p in [a,b]:
				if w.attach(p,c.tree): continue
				on_branches=false
				if not Space.branch_reposition(w,p,r,int(p.courtship.get("branch",-1))) and int(p.get("space_wait",0))>=4:
					# Select another real adjacent approach on this tree.
					# The reserved physical branch stays fixed.
					var peer:Dictionary=b if p.uid==a.uid else a
					for q in w.available_cells(r,false):
						if q==w.pos(p.cell) or q==w.pos(peer.courtship.slot) or q==w.player_obstacle: continue
						if w.route(w.pos(p.cell),q,true).is_empty(): continue
						p.courtship.slot=w.xy(q); p.space_wait=0; break
			if not on_branches: continue
		elif not w.attach(a,c.tree) or not w.attach(b,c.tree):
			cancel(w,a,"branch_blocked"); continue
		for p in [a,b]:
			p.activity="courtship"; p.target=c.tree; p.courtship.minutes=mini(20,int(p.courtship.minutes)+5); NutritionSize.pay_energy(p,maxf(0,float(p.energy)-0.8))
		Relations.contact(a,b.uid,5,w.minute); Relations.contact(b,a.uid,5,w.minute)
		if int(c.minutes)>=20:
			var mother:Dictionary=a if a.gender=="FEMALE" else b; var father:Dictionary=b if a.gender=="FEMALE" else a
			if not Traits.willing(a,b,"courtship") or not Traits.willing(b,a,"courtship"):
				w.event("courtship_declined",a.uid,{"partner":b.uid,"tree":c.tree}); cancel(w,a,"declined"); continue
			if Nests.ready_nest(w,r,Nests.required_for_pair(w,a,b)).is_empty():
				if r.stock<2 or not Nests.can_accept(w,r): cancel(w,a); continue
				Nests.build(w,a,b)
				continue
			if w.lay_egg(mother,father):
				Relations.contact(a,b.uid,0,w.minute,true); Relations.contact(b,a.uid,0,w.minute,true)
				w.event("courtship_completed",a.uid,{"partner":b.uid,"tree":c.tree,"minutes":20})
			else: w.event("courtship_declined",a.uid,{"partner":b.uid,"tree":c.tree})
			cancel(w,a,"completed" if mother.last_breed==w.minute else "lay_failed")
	if w.kanto_test_profile or w.minute%30!=0: return
	for id in ids:
		var a:Dictionary=w.animals[id]
		if a.gender!="FEMALE" or not Climate.active(w,a) or not ready(w,a) or a.activity!="rest" or not a.courtship.is_empty() or a.courtship_retry>w.minute or a.play_partner!="" or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.duel_of(a.uid)!="" or w.Defense.active(a) or w.Tribes.on_duty(w,a.uid): continue
		var options:Array=[]
		for other in ids:
			var b:Dictionary=w.animals[other]
			if b.gender!="MALE" or not Climate.active(w,b) or not ready(w,b) or b.activity!="rest" or not b.courtship.is_empty() or b.courtship_retry>w.minute or b.play_partner!="" or not w.Profiles.same_family(a,b): continue
			var d:int=w.distance(w.pos(a.cell),w.pos(b.cell))
			if d<=12 and Traits.willing(a,b,"courtship") and Traits.willing(b,a,"courtship"):
				options.append({"id":other,"score":d-5.0*(Traits.attraction(a,b,"courtship")+Traits.attraction(b,a,"courtship"))})
		options.sort_custom(func(x,y):return x.score<y.score if x.score!=y.score else x.id<y.id)
		for item in options:
			if plan(w,a,w.animals[item.id]): break

static func kanto_sites(w,r:Dictionary)->Array:
	var sites:Array=[]
	if r.kind not in ["grass","shrub","seed","tree","rock","reed","moss","aquatic"] or int(r.stock)<=0: return sites
	var center:Vector2i=w.pos(r.cell)
	for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var p:Vector2i=center+d
		if p==w.player_obstacle or not (w.Entities.liquid_at(w,p) if r.kind=="aquatic" else w.walkable(p)): continue
		sites.append(p)
	return sites

static func water_path(w,start:Vector2i,goal:Vector2i)->Array:
	var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
	return reach.path_from(reach.water_routes(w,start,{},64),start,goal)

static func kanto_plan(w,a:Dictionary,b:Dictionary)->bool:
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid);w.wake_cohort_actor(b.uid)
	if not w.KantoRules.pair_supported(w.kanto_catalog,a,b) or w.KantoRules.offspring_options(w.kanto_catalog,a,b).is_empty(): return false
	var aquatic:bool=w.Profiles.aquatic_resident(a) and w.Profiles.aquatic_resident(b)
	if w.Profiles.aquatic_resident(a)!=w.Profiles.aquatic_resident(b): return false
	var best:Dictionary={}; var cost:=99999
	var mask_a:Dictionary={} if w.Profiles.flies(a) or aquatic else w.SpatialMotion.ground_mask(w,a,true)
	var mask_b:Dictionary={} if w.Profiles.flies(b) or aquatic else w.SpatialMotion.ground_mask(w,b,true)
	var considered:Dictionary={}
	for kind in ["grass","shrub","tree","seed","rock","reed","moss","aquatic"]:
		for id in w.indexed_resource_ids(kind,w.pos(a.cell),13):considered[id]=true
	for id in considered:
		var r:Dictionary=w.resources[id]
		if (r.kind=="aquatic")!=aquatic or r.kind=="tree" and not (w.Profiles.flies(a) or w.Profiles.flies(b)): continue
		var center:Vector2i=w.pos(r.cell)
		if w.distance(w.pos(a.cell),center)>13 or w.distance(w.pos(b.cell),center)>13: continue
		var sites:=kanto_sites(w,r)
		for x in sites:
			for y in sites:
				if x==y: continue
				var da:int=w.distance(w.pos(a.cell),x); var db:int=w.distance(w.pos(b.cell),y)
				if da+db>=cost or da>12 or db>12: continue
				if not aquatic and (not w.SpatialMotion.landing_clear(w,a,x) or not w.SpatialMotion.landing_clear(w,b,y)):continue
				if da>0 and (water_path(w,w.pos(a.cell),x) if aquatic else w.route(w.pos(a.cell),x,w.Profiles.flies(a),mask_a)).is_empty(): continue
				if db>0 and (water_path(w,w.pos(b.cell),y) if aquatic else w.route(w.pos(b.cell),y,w.Profiles.flies(b),mask_b)).is_empty(): continue
				best={"resource":r.id,"a":w.xy(x),"b":w.xy(y)}; cost=da+db
	if best.is_empty(): return false
	for p in [a,b]: Leisure.remove(w,p)
	a.courtship={"mode":"kanto","partner":b.uid,"tree":best.resource,"slot":best.a,"minutes":0,"started":w.minute}
	b.courtship={"mode":"kanto","partner":a.uid,"tree":best.resource,"slot":best.b,"minutes":0,"started":w.minute}
	w.event("courtship_started",a.uid,{"partner":b.uid,"venue":best.resource,"mode":"kanto"})
	return true

static func approach_slot(w,p:Dictionary)->bool:
	var c:Dictionary=p.courtship
	if c.get("mode","")!="kanto" or not ready(w,p) or w.minute-int(c.get("started",w.minute))>120 or w.Defense.active(p) or w.duel_of(p.uid)!="" or p.has("rt_walk") or p.has("rt_space") or p.has("rt_air") or not w.resources.has(c.tree):return false
	var goal:Vector2i=w.pos(c.slot)
	if w.pos(p.cell)==goal and (w.Profiles.aquatic_resident(p) or w.Defense.grounded(p)):return false
	p.target=c.tree
	if w.Profiles.aquatic_resident(p):
		var path:=water_path(w,w.pos(p.cell),goal)
		return not path.is_empty() and w.Motor.queue_ground(w,p,path[0],"swim")
	if str(w.Profiles.get_profile(p).get("body",""))=="floating":
		var mask:Dictionary=w.ground_blockers(p.uid)
		mask.merge(w.SpatialMotion.ground_mask(w,p,true),true)
		var path:Array=w.route(w.pos(p.cell),goal,false,mask)
		return not path.is_empty() and w.Motor.queue_ground(w,p,path[0],"hover")
	# Avoid tree-specific arrival shortcuts. The slot is ground, not a perch.
	w.approach(p,{"id":"","goal":goal},"fly" if w.Profiles.flies(p) else "crawl")
	p.target=c.tree
	return p.has("rt_walk") or p.has("rt_space")

static func kanto_tick(w)->void:
	var ids:Array=w.animals.keys(); ids.sort(); var handled:Dictionary={}
	for id in ids:
		var a:Dictionary=w.animals[id]; var c:Dictionary=a.courtship
		if c.get("mode","")!="kanto" or handled.has(id): continue
		if not w.animals.has(c.partner): cancel(w,a,"missing_partner"); continue
		var b:Dictionary=w.animals[c.partner]; handled[id]=true; handled[b.uid]=true
		if not ready(w,a) or not ready(w,b) or not w.KantoRules.pair_supported(w.kanto_catalog,a,b) or b.courtship.get("partner","")!=id or not w.resources.has(c.tree): cancel(w,a,"invalid"); continue
		if w.minute-int(c.started)>120: cancel(w,a,"timeout"); continue
		var arrived:=true
		for p in [a,b]:
			var goal:Vector2i=w.pos(p.courtship.slot)
			if w.pos(p.cell)!=goal or p.has("rt_walk") or p.has("rt_space") or p.has("rt_air") or (not w.Profiles.aquatic_resident(p) and not w.Defense.grounded(p)):
				approach_slot(w,p)
				arrived=false
		if not arrived: continue
		for p in [a,b]:
			p.activity="courtship"; p.target=c.tree; p.courtship.minutes=mini(20,int(p.courtship.minutes)+5); NutritionSize.pay_energy(p,maxf(0,float(p.energy)-0.8))
		Relations.contact(a,b.uid,5,w.minute); Relations.contact(b,a.uid,5,w.minute)
		if int(c.minutes)<20: continue
		if not Traits.willing(a,b,"courtship") or not Traits.willing(b,a,"courtship"):
			w.event("courtship_declined",a.uid,{"partner":b.uid,"venue":c.tree}); cancel(w,a,"declined"); continue
		if w.lay_kanto_egg(a,b):
			Relations.contact(a,b.uid,0,w.minute,true); Relations.contact(b,a.uid,0,w.minute,true)
			w.event("courtship_completed",a.uid,{"partner":b.uid,"venue":c.tree,"minutes":20,"mode":"kanto"})
		cancel(w,a,"completed" if a.last_breed==w.minute else "lay_failed")
	if w.minute%30!=0: return
	for id in ids:
		var a:Dictionary=w.animals[id]
		if not Climate.active(w,a) or not ready(w,a) or a.activity not in ["rest","idle","sleep"] or not a.courtship.is_empty() or a.courtship_retry>w.minute or a.play_partner!="" or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.duel_of(a.uid)!="" or w.Defense.active(a) or w.Tribes.on_duty(w,a.uid): continue
		var cohort_key:String=w.remote_cohort_state.get("members",{}).get(id,"") if w.get_meta("remote_cohort_enabled",false) else ""
		var options:Array=[]
		for other in ids:
			var b:Dictionary=w.animals[other]
			if cohort_key!="":
				var peer_key:String=w.remote_cohort_state.members.get(other,"")
				if peer_key!="" and w.remote_cohort_state.groups[cohort_key].habitat==w.remote_cohort_state.groups[peer_key].habitat:continue
			var d:int=w.distance(w.pos(a.cell),w.pos(b.cell))
			if d>12: continue
			if b.uid==a.uid or not Climate.active(w,b) or not ready(w,b) or b.activity not in ["rest","idle","sleep"] or not b.courtship.is_empty() or b.courtship_retry>w.minute or b.play_partner!="" or b.has("rt_walk") or b.has("rt_space") or b.has("rt_air") or w.duel_of(b.uid)!="" or w.Defense.active(b) or w.Tribes.on_duty(w,b.uid): continue
			if not w.KantoRules.pair_supported(w.kanto_catalog,a,b) or w.KantoRules.offspring_options(w.kanto_catalog,a,b).is_empty(): continue
			if d<=12 and Traits.willing(a,b,"courtship") and Traits.willing(b,a,"courtship"): options.append({"id":other,"distance":float(d)+Reproduction.kinship(a,b)*8.0})
		options.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.id<y.id)
		for option in options:
			var b:Dictionary=w.animals[option.id]
			if not b.courtship.is_empty(): continue
			if w.Profiles.same_family(a,b) and w.Profiles.bird(a) and w.Profiles.bird(b) and w.Profiles.get_profile(a).has("breed") and w.Profiles.get_profile(b).has("breed"):
				if plan(w,a,b): break
			elif kanto_plan(w,a,b): break
static func valid(w,a:Dictionary,all:Dictionary,resources:Dictionary,now:int)->bool:
	if not a.courtship is Dictionary or not (a.courtship_retry is int or a.courtship_retry is float): return false
	if a.courtship.is_empty(): return true
	var c:Dictionary=a.courtship
	if w.kanto_test_profile and c.get("mode","")=="kanto":
		if not a.alive or a.is_egg or not all.has(c.get("partner")) or not resources.has(c.get("tree")) or not c.get("slot") is Array or c.slot.size()!=2 or not w.inside(w.pos(c.slot)): return false
		var partner:Dictionary=all[c.partner]; var other:Dictionary=partner.get("courtship",{})
		return w.KantoRules.pair_supported(w.kanto_catalog,a,partner) and other.get("mode","")=="kanto" and other.get("partner")==a.uid and other.get("tree")==c.tree and c.slot!=other.get("slot") and int(c.get("minutes",-1)) in [0,5,10,15,20] and int(c.minutes)==int(other.get("minutes",-2)) and int(c.get("started",now+1))<=now and a.leisure_id==""
	if not a.alive or a.is_egg or not w.Profiles.get_profile(a).has("breed") or not all.has(c.get("partner")) or c.partner==a.uid or not resources.has(c.get("tree")) or resources[c.tree].kind!="tree": return false
	var b:Dictionary=all[c.partner]; var other:Dictionary=b.get("courtship",{})
	if c.has("branch"):
		if not other.has("branch") or int(c.branch) not in [0,1] or int(other.branch)!=1-int(c.branch): return false
	return w.Profiles.same_family(a,b) and b.gender!=a.gender and other.get("partner")==a.uid and other.get("tree")==c.tree and c.get("slot") is Array and c.slot.size()==2 and w.inside(w.pos(c.slot)) and w.distance(w.pos(c.slot),w.pos(resources[c.tree].cell))==1 and c.slot!=other.get("slot") and int(c.minutes) in [0,5,10,15,20] and c.minutes==other.get("minutes") and int(c.started)<=now and a.leisure_id==""
