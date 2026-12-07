extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Physical activity recipes. All phases are in the existing leisure session;
## neither the presentation nor the task engine owns a second Pokemon record.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Habitat=preload("res://runtime/ecology/ecology_environment.gd")
const Nests=preload("res://runtime/ecology/ecology_nests.gd")
const Social=preload("res://runtime/ecology/caterpie_social.gd")
const MODES=["leaf_push","leaf_toss","leaf_balance","leaf_collect","flower_watch","pond_watch","branch_rest","dawn_watch","stretching","solo_call","scent_trail","tree_circuit","shore_walk","glide_course","dive_course","obstacle_course","mirror_game","call_response","formation_flight","leaf_pass","splash_game"]
const GROUP=["mirror_game","call_response","formation_flight","leaf_pass","splash_game"]
const ROUTES=["scent_trail","tree_circuit","shore_walk","glide_course","dive_course","obstacle_course"]
const OBJECT=["leaf_push","leaf_toss","leaf_balance","leaf_collect","leaf_pass"]
const WORM=["leaf_push","leaf_toss","leaf_balance","leaf_collect","tree_circuit","branch_rest","obstacle_course","leaf_pass"]
const WING=["glide_course","dive_course","formation_flight"]
static func supported(a:Dictionary,mode:String)->bool:
	if not Profiles.mobile(a): return false
	if mode in WORM: return Profiles.get_profile(a).body=="worm"
	if mode in WING: return Profiles.flies(a)
	return true
static func willing_peer(w,a:Dictionary,mode:String)->bool:
	for b in w.animals.values():
		if a.uid==b.uid or not supported(b,mode) or b.leisure_id!="" or b.activity!="rest" or b.hunger>=30 or b.thirst>=42 or b.energy<65 or Vitals.percent(b)<65 or b.entertainment>80 or not b.courtship.is_empty(): continue
		if w.distance(w.pos(a.cell),w.pos(b.cell))>5: continue
		if Traits.willing(a,b,"social") and Traits.willing(b,a,"social"): return true
	return false
static func available(w,a:Dictionary,mode:String,known_shore:Variant=null)->bool:
	if not supported(a,mode): return false
	if mode=="dawn_watch" and (w.minute%1440<360 or w.minute%1440>=465): return false
	if mode=="shore_walk":
		var shore:Dictionary=known_shore if known_shore is Dictionary else w.nearest(a,"water",true)
		if shore.is_empty() or bank_chain(w,shore.goal,[shore.goal],3).is_empty(): return false
	if mode in GROUP:
		if a.hunger>=30 or a.thirst>=42 or a.energy<65 or a.invitation_retry>w.minute: return false
		return willing_peer(w,a,mode)
	if mode in ["leaf_collect","tree_circuit","scent_trail","shore_walk","obstacle_course"] and (a.hunger>=28 or a.thirst>=40 or a.energy<65): return false
	return true
static func point(w,p:Vector2i,action:String,resource:String="")->Dictionary:
	return {"cell":w.xy(p),"action":action,"resource":resource}
static func free_cell(w,p:Vector2i)->bool:
	return w.walkable(p) and p!=w.player_obstacle
static func nearest_tree(w,a:Dictionary,at:Vector2i,need_nest:bool=false)->Dictionary:
	var candidates:Array=[]
	var ids:Array=w.indexed_resource_ids("tree",at,9) if w.expanded_formal_kanto and w.get_meta("exact_local_leisure",true) else w.resources.keys()
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind!="tree": continue
		if w.distance(at,w.pos(r.cell))>9:continue
		if need_nest and (r.get("nest",{}).get("egg","")!="" or int(r.get("nest",{}).get("materials",0))>=Nests.CAPACITY): continue
		for p in w.available_cells(r,false):
			if not free_cell(w,p): continue
			var distance:int=w.distance(at,p)
			if distance<=8: candidates.append({"id":r.id,"goal":p,"distance":distance})
	candidates.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else (x.id<y.id if x.id!=y.id else w.key(x.goal)<w.key(y.goal)))
	for c in candidates:
		if c.goal==at or not w.route(at,c.goal,false).is_empty(): return c
	return {}
static func tour(w,a:Dictionary,center:Vector2i,kind:String,count:int,action:String)->Array:
	var out:Array=[]; var visited:Dictionary={}; var at:=center
	for i in range(count):
		var options:Array=[]
		var ids:Array=w.indexed_resource_ids(kind,at,9) if w.expanded_formal_kanto and w.get_meta("exact_local_leisure",true) and kind in ["tree","flower"] else w.resources.keys()
		for id in ids:
			var r:Dictionary=w.resources[id]
			if r.kind!=kind or visited.has(r.id) or (kind=="tree" and r.occupants.size()>=w.Entities.tree_slots(r)): continue
			if kind in ["tree","flower"] and w.distance(at,w.pos(r.cell))>9:continue
			for p in w.available_cells(r,false):
				if not free_cell(w,p): continue
				var distance:int=w.distance(at,p)
				if distance<=8: options.append({"id":r.id,"goal":p,"distance":distance})
		options.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else (x.id<y.id if x.id!=y.id else w.key(x.goal)<w.key(y.goal)))
		var chosen:Dictionary={}
		for c in options:
			if at==c.goal or not w.route(at,c.goal,Profiles.flies(a)).is_empty(): chosen=c; break
		if chosen.is_empty(): return []
		visited[chosen.id]=true; at=chosen.goal; out.append(point(w,at,action,chosen.id))
	return out
static func bank_chain(w,p:Vector2i,seen:Array,count:int)->Array:
	if count==0: return seen.duplicate()
	for d in w.DIRS:
		var q:=p+Vector2i(d)
		if q not in w.banks or q in seen or not free_cell(w,q): continue
		var result:=bank_chain(w,q,seen+[q],count-1)
		if not result.is_empty(): return result
	return []
static func straight(w,start:Vector2i,count:int,d:Vector2i)->Array:
	var out:Array=[]
	for i in range(count):
		var p:=start+d*i
		if not free_cell(w,p): return []
		out.append(w.xy(p))
	return out
static func route_points(w,a:Dictionary,s:Dictionary)->Array:
	var center:Vector2i=w.pos(s.center)
	match s.mode:
		"scent_trail": return tour(w,a,center,"flower",3,"scent_check")
		"tree_circuit": return tour(w,a,center,"tree",2,"branch_step")
		"shore_walk":
			var chain:=bank_chain(w,center,[center],3)
			var out:Array=[]
			for p in chain: out.append(point(w,p,"shore_step",s.resource))
			return out
		"glide_course","dive_course":
			for d in w.DIRS:
				var lane:=straight(w,center,5,d)
				if lane.is_empty(): continue
				var out:Array=[]
				for i in range(1,lane.size()):
					var waypoint:=point(w,w.pos(lane[i]),"glide" if s.mode=="glide_course" else "dive" if i<3 else "pull_up")
					if w.continuous_space_enabled: waypoint.band=1 if s.mode=="glide_course" else [2,1,0,1,2][i]
					out.append(waypoint)
				return out
		"obstacle_course":
			var r:Dictionary=w.resources.get(s.resource,{})
			if r.is_empty() or r.kind!="tree": return []
			var at:Vector2i=w.pos(r.cell)
			var around=[Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1)]
			for start in range(8):
				var out:Array=[]
				for j in range(6):
					var p:Vector2i=at+around[(start+j)%8]
					if not free_cell(w,p): out.clear(); break
					out.append(point(w,p,"obstacle_step",r.id))
				if not out.is_empty(): return out
	return []
static func configure(w,s:Dictionary)->bool:
	var ids:Array=s.members.keys(); ids.sort()
	var group:bool=s.mode in GROUP
	if (group and ids.size()<2) or (not group and ids.size()!=1): return false
	var a:Dictionary=w.animals[ids[0]]; var center:Vector2i=w.pos(s.center)
	var t:Dictionary={"phase":"assemble","ids":ids,"round":0,"cursor":0,"points":[],"lanes":{},"token":"","tree":"","goal":[]}
	if s.mode in OBJECT:
		if not w.resources.has(s.resource) or w.resources[s.resource].kind!="leaf" or w.resources[s.resource].stock!=1 or w.resources[s.resource].get("carrier","")!="": return false
		t.token=s.resource
	if s.mode in ROUTES:
		t.points=route_points(w,a,s)
		if t.points.is_empty(): return false
	if s.mode=="leaf_collect":
		var tree:=nearest_tree(w,a,w.pos(w.resources[t.token].cell),true)
		if tree.is_empty(): return false
		t.tree=tree.id; t.goal=w.xy(tree.goal)
	if s.mode=="leaf_pass":
		var slots:Array=[center]
		for i in range(1,ids.size()):
			var found:=Vector2i(-1,-1)
			for d in w.DIRS:
				var p:Vector2i=slots.back()+Vector2i(d)
				if free_cell(w,p) and p not in slots: found=p; break
			if found.x<0: return false
			slots.append(found)
		for i in range(ids.size()): s.members[ids[i]].slot=w.xy(slots[i])
	if s.mode=="splash_game":
		var options:Array=[]
		for p in w.banks:
			if free_cell(w,p) and w.distance(center,p)<=4: options.append(p)
		options.sort_custom(func(x,y):return w.distance(center,x)<w.distance(center,y) if w.distance(center,x)!=w.distance(center,y) else w.key(x)<w.key(y))
		var chosen:Array=[]
		for p in options:
			var safe:=true
			for other in chosen:
				if w.distance(p,other)<2: safe=false; break
			if safe: chosen.append(p)
			if chosen.size()==ids.size(): break
		if chosen.size()!=ids.size(): return false
		for i in range(ids.size()): s.members[ids[i]].slot=w.xy(chosen[i])
	if s.mode=="formation_flight":
		for d in w.DIRS:
			var lanes:Dictionary={}; var occupied:Dictionary={}
			for i in range(ids.size()):
				var side:=Vector2i(-d.y,d.x); var offset:int=0 if i==0 else ceili(i/2.0)*(1 if i%2==1 else -1)
				var lane:=straight(w,center+side*offset*3,5,d)
				if lane.is_empty(): break
				var clear:=true
				for p in lane:
					if occupied.has(w.key(w.pos(p))): clear=false
				if not clear: break
				lanes[ids[i]]=lane
				for p in lane: occupied[w.key(w.pos(p))]=true
			if lanes.size()!=ids.size(): continue
			t.lanes=lanes
			for uid in ids: s.members[uid].slot=lanes[uid][0].duplicate()
			break
		if t.lanes.is_empty(): return false
	if s.mode=="mirror_game":
		var leader:String=ids[0]; var rating:=-1.0
		for uid in ids:
			var value:float=Traits.derived(w,w.animals[uid]).leadership
			if value>rating: leader=uid; rating=value
		t.leader=leader
	s.task=t
	return true
static func move_to(w,a:Dictionary,p:Vector2i,action:String,target:String,band:int=-1)->bool:
	if w.continuous_space_enabled and band>=0:
		if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): return false
		var here:Vector2i=w.pos(a.cell)
		if here==p:
			if w.SpatialMotion.airborne(a) and int(a.get("flight_level",0))==band: return true
			var current:int=a.get("flight_level",0)
			var next:int=clampi(band,current-1,current+1) if w.SpatialMotion.airborne(a) else band
			w.SpatialMotion.step(w,a,p,p,"pull_up" if next>current else "fly",true,next)
			return false
		w.approach(a,{"id":target,"goal":p,"strict_route":true,"keep_air":true,"requested_band":band},action)
		return false
	if w.pos(a.cell)==p: return w.SpatialMotion.arrive(w,a,p,action in ["glide","dive","pull_up","formation_fly"]) if w.spatial_motion_enabled else true
	w.approach(a,{"id":target,"goal":p},action)
	return false
static func award(w,s:Dictionary,a:Dictionary,spec:Dictionary,others:Array=[])->void:
	var m:Dictionary=s.members[a.uid]; var category:String=spec.category
	var joy:float=float(spec.joy)*float(Traits.interest(a,category))*maxf(0.12,1.0-float(a.activity_saturation[category])/100.0)
	a.entertainment=minf(100,float(a.entertainment)+joy); a.activity_saturation[category]=minf(100,float(a.activity_saturation[category])+3.2)
	a.energy=maxf(0,float(a.energy)-float(spec.energy)); a.hunger=minf(100,float(a.hunger)+0.15)
	m.minutes=int(m.minutes)+5; Traits.practice(a,s.mode,5)
	w.totals.leisure_modes[s.mode]=int(w.totals.leisure_modes.get(s.mode,0))+5
	if others.is_empty(): w.totals.solo_minutes=int(w.totals.solo_minutes)+5
	var contacted:=false
	for uid in others:
		if uid==a.uid or w.distance(w.pos(a.cell),w.pos(w.animals[uid].cell))>6: continue
		Relations.contact(a,uid,5,w.minute); m.contacts[uid]=int(m.contacts.get(uid,0))+5; contacted=true
	if contacted: a.social=minf(100,float(a.social)+4.0)
static func discover(w,a:Dictionary,r:Dictionary)->void:
	if r.id not in a.discoveries:
		a.discoveries.append(r.id)
		if a.discoveries.size()>48: a.discoveries.pop_front()
		a.last_discovery_age=int(a.age)
	w.event("observed_resource",a.uid,{"resource":r.id,"stock":r.stock,"pollinated":r.get("pollinated",0)})
static func finish_group(w,s:Dictionary,ids:Array,spec:Dictionary)->void:
	for uid in ids: award(w,s,w.animals[uid],spec,ids)
	s.group_minutes=int(s.group_minutes)+5; w.totals.play_minutes=int(w.totals.play_minutes)+5
	if s.group_minutes>=20 and not s.group_completed:
		s.group_completed=true; w.totals.play_sessions=int(w.totals.play_sessions)+1
static func leave(w,s:Dictionary,a:Dictionary)->void:
	var id:String=s.get("task",{}).get("token","")
	if id!="" and w.resources.has(id) and w.resources[id].get("carrier","")==a.uid:
		Habitat.drop(w,w.resources[id],w.pos(a.cell))
static func tick(w,s:Dictionary,spec:Dictionary)->String:
	if not s.has("task") and not configure(w,s): return "cancel"
	var t:Dictionary=s.task; var ids:Array=s.members.keys(); ids.sort()
	if ids!=t.ids: return "cancel"
	if ids.any(func(uid):return w.animals[uid].has("rt_walk") or w.animals[uid].has("rt_space") or w.animals[uid].has("rt_air")): return "continue"
	if t.phase=="assemble":
		var ready:=true
		for uid in ids:
			var a:Dictionary=w.animals[uid]
			var start_band:int=(2 if s.mode=="dive_course" else 1 if s.mode=="glide_course" else -1) if w.continuous_space_enabled else -1
			if not move_to(w,a,w.pos(s.members[uid].slot),"formation_fly" if s.mode=="formation_flight" else "fly" if Profiles.flies(a) else "seek_play",s.resource,start_band): ready=false
			else: w.detach(a)
		if ready: t.phase="run"
		return "continue"
	var a:Dictionary=w.animals[ids[0]]
	if s.mode not in ["branch_rest","tree_circuit"]:
		if a.attached!="" and w.spatial_motion_enabled:
			w.SpatialMotion.arrive(w,a,w.pos(a.cell)); return "continue"
		w.detach(a)
	if s.mode in GROUP: return tick_group(w,s,spec,ids)
	if s.mode in ROUTES:
		if t.cursor>=t.points.size(): return "complete"
		var p:Dictionary=t.points[int(t.cursor)]
		var goal:Vector2i=w.pos(p.cell)
		var motion:String=p.action if s.mode in ["glide_course","dive_course","shore_walk","obstacle_course"] else "fly" if Profiles.flies(a) else "seek_play"
		if not (s.mode=="tree_circuit" and a.attached==p.resource and w.pos(a.cell)==goal) and not move_to(w,a,goal,motion,p.resource,int(p.get("band",-1))): return "continue"
		if p.resource!="" and not w.resources.has(p.resource): return "cancel"
		if s.mode=="tree_circuit":
			if not w.attach(a,p.resource): return "continue" if a.has("rt_space") else "cancel"
		else: w.detach(a)
		if s.mode in ["scent_trail","tree_circuit"]: discover(w,a,w.resources[p.resource])
		if s.mode=="shore_walk" and (goal not in w.banks or w.resources[p.resource].stock<=0): return "cancel"
		a.activity=p.action; a.target=p.resource; s.members[a.uid].slot=p.cell.duplicate(); t.cursor=int(t.cursor)+1; award(w,s,a,spec)
		return "complete" if t.cursor>=t.points.size() else "continue"
	if s.mode in OBJECT:
		var r:Dictionary=w.resources.get(t.token,{})
		if r.is_empty() or r.stock!=1: return "cancel"
		if s.mode in ["leaf_push","leaf_toss"]:
			if not Habitat.shift(w,a,r,1 if s.mode=="leaf_push" else 2): return "cancel"
			a.activity=s.mode; a.target=r.id; award(w,s,a,spec); t.round=int(t.round)+1
			if t.round>=3: return "complete"
			s.members[a.uid].slot=r.cell.duplicate(); t.phase="assemble"; return "continue"
		if r.get("carrier","")=="":
			if not Habitat.pick(w,a,r): return "cancel"
			a.activity="leaf_pick"; a.target=r.id; t.phase="carry"
			return "continue"
		if r.get("carrier","")!=a.uid: return "cancel"
		if s.mode=="leaf_collect":
			var tree:Dictionary=w.resources.get(t.tree,{})
			if tree.is_empty(): return "cancel"
			if not move_to(w,a,w.pos(t.goal),"leaf_carry",r.id):
				Habitat.follow(w,a,r); return "continue"
			Habitat.follow(w,a,r)
			if not Nests.deposit_leaf(w,a,r,tree): return "cancel"
			a.activity="nest_deposit"; a.target=tree.id; award(w,s,a,spec); return "complete"
		a.activity="leaf_balance"; a.target=r.id; Habitat.follow(w,a,r); award(w,s,a,spec); t.round=int(t.round)+1
		return "complete" if t.round>=3 else "continue"
	var r:Dictionary=w.resources.get(s.resource,{})
	match s.mode:
		"flower_watch":
			if r.is_empty() or r.kind!="flower" or w.distance(w.pos(a.cell),w.pos(r.cell))>1: return "cancel"
			a.activity="flower_watch"; discover(w,a,r)
		"pond_watch":
			if r.is_empty() or r.kind!="water" or r.stock<=0 or w.pos(a.cell) not in w.banks: return "cancel"
			a.activity="pond_watch"; discover(w,a,r)
		"branch_rest":
			if r.is_empty(): return "cancel"
			if not w.attach(a,r.id): return "continue" if a.has("rt_space") else "cancel"
			a.activity="branch_rest"; Vitals.restore_energy(a,1.2)
		"dawn_watch":
			if w.minute%1440<360 or w.minute%1440>=480 or not free_cell(w,w.pos(a.cell)): return "cancel"
			a.activity="dawn_watch"
		"stretching": a.activity="stretch"
		"solo_call":
			a.activity="call"; w.event("call_emitted",a.uid,{"cell":a.cell.duplicate(),"solo":true})
		_: return "cancel"
	a.target=s.resource; award(w,s,a,spec); t.round=int(t.round)+1
	return "complete" if t.round>=3 else "continue"
static func tick_group(w,s:Dictionary,spec:Dictionary,ids:Array)->String:
	var t:Dictionary=s.task
	for uid in ids:
		if s.mode!="formation_flight" and w.pos(w.animals[uid].cell)!=w.pos(s.members[uid].slot): return "cancel"
	if s.mode=="formation_flight":
		var index:int=int(t.cursor)+1
		var arrived:Array=t.get("formation_arrived",[])
		for uid in ids:
			var a:Dictionary=w.animals[uid]; var goal:Vector2i=w.pos(t.lanes[uid][index])
			var before:Vector2i=w.pos(a.cell)
			if uid in arrived:
				if before!=goal: return "cancel"
				a.activity="formation_fly"; continue
			if a.has("rt_space"): continue
			if before==goal and w.SpatialMotion.airborne(a):
				s.members[uid].slot=a.cell.duplicate(); arrived.append(uid); a.activity="formation_fly"; continue
			if w.distance(before,goal)!=1 or not w.walkable(goal): return "cancel"
			w.approach(a,{"id":s.id,"goal":goal,"strict_route":true,"keep_air":true},"formation_fly")
			if w.pos(a.cell)!=goal:
				if not w.spatial_motion_enabled or w.pos(a.cell)!=before: return "cancel"
				continue
			s.members[uid].slot=a.cell.duplicate()
			arrived.append(uid)
		if arrived.size()!=ids.size():
			t.formation_arrived=arrived
			t.formation_wait=int(t.get("formation_wait",0))+1
			return "cancel" if t.formation_wait>=8 else "continue"
		t.erase("formation_arrived"); t.erase("formation_wait")
		t.cursor=index; finish_group(w,s,ids,spec)
		return "complete" if index>=4 else "continue"
	if s.mode=="leaf_pass":
		var r:Dictionary=w.resources.get(t.token,{})
		if r.is_empty() or r.stock!=1: return "cancel"
		if r.get("carrier","")=="":
			if t.round>0 or not Habitat.pick(w,w.animals[ids[0]],r): return "cancel"
			w.animals[ids[0]].activity="leaf_pick"; return "continue"
		var i:int=ids.find(r.carrier)
		if i<0: return "cancel"
		var next:int=i+1 if int(t.round)/(ids.size()-1)%2==0 else i-1
		if next<0 or next>=ids.size(): return "cancel"
		var a:Dictionary=w.animals[ids[i]]; var b:Dictionary=w.animals[ids[next]]
		if not Habitat.pass_leaf(w,a,b,r): return "cancel"
		Social.face(w,a,b); Social.face(w,b,a)
		a.activity="leaf_pass"; b.activity="leaf_receive"; a.target=r.id; b.target=r.id
		award(w,s,a,spec,[b.uid]); award(w,s,b,spec,[a.uid]); t.round=int(t.round)+1
		return "complete" if t.round>=(ids.size()-1)*2 else "continue"
	if s.mode=="splash_game":
		var r:Dictionary=w.resources.get(s.resource,{})
		if r.is_empty() or r.stock<=0: return "cancel"
		var i:int=int(t.round)%ids.size(); var a:Dictionary=w.animals[ids[i]]; var b:Dictionary=w.animals[ids[(i+1)%ids.size()]]
		if w.pos(a.cell) not in w.banks or w.pos(b.cell) not in w.banks or w.distance(w.pos(a.cell),w.pos(b.cell))>6: return "cancel"
		a.activity="splash"; b.activity="shake"; a.target=r.id; b.target=r.id
		r.interactions=int(r.get("interactions",0))+1; r.last_interaction=w.minute; b.cleanliness=minf(100,float(b.cleanliness)+2)
		w.event("water_splash",a.uid,{"resource":r.id,"partner":b.uid}); award(w,s,a,spec,[b.uid]); award(w,s,b,spec,[a.uid])
		t.round=int(t.round)+1; return "complete" if t.round>=4 else "continue"
	if s.mode=="mirror_game":
		var pose:String=["mirror_bow","mirror_twist","stretch"][int(t.round)/2%3]
		var leader:String=t.leader
		for uid in ids:
			var b:Dictionary=w.animals[uid]
			if w.distance(w.pos(b.cell),w.pos(w.animals[leader].cell))>6: return "cancel"
			b.activity=pose if (int(t.round)%2==0 and uid==leader) or (int(t.round)%2==1 and uid!=leader) else "watch"
		if int(t.round)%2==1:
			finish_group(w,s,ids,spec); w.event("imitated",leader,{"session":s.id,"pose":pose,"participants":ids.duplicate()})
		t.round=int(t.round)+1; return "complete" if t.round>=6 else "continue"
	if s.mode=="call_response":
		var i:int=int(t.round)%ids.size(); var speaker:String=ids[i]
		var caller:Dictionary=w.animals[speaker]
		var listener:Dictionary=w.animals[ids[(i+1)%ids.size()]]
		Social.face(w,caller,listener); caller.target=listener.uid
		for uid in ids:
			var b:Dictionary=w.animals[uid]
			if w.distance(w.pos(b.cell),w.pos(w.animals[speaker].cell))>6: return "cancel"
			if uid!=speaker: Social.face(w,b,caller); b.target=speaker
			b.activity=("call" if t.round==0 else "answer") if uid==speaker else "listen"
		w.event("call_emitted",speaker,{"session":s.id,"listeners":ids.filter(func(uid):return uid!=speaker)})
		if t.round>0: finish_group(w,s,ids,spec)
		t.round=int(t.round)+1; return "complete" if t.round>=ids.size()*2 else "continue"
	return "cancel"
static func valid(w,s:Dictionary,actors:Dictionary,resources:Dictionary)->bool:
	if not s.has("task"): return true
	var t:Variant=s.task
	if not t is Dictionary or t.get("phase") not in ["assemble","run","carry"] or not t.get("ids") is Array or not t.get("points") is Array or not t.get("lanes") is Dictionary or not t.get("token") is String or not t.get("tree") is String: return false
	var ids:Array=s.members.keys(); ids.sort()
	if t.ids!=ids or int(t.get("round",-1))<0 or int(t.round)>32 or int(t.get("cursor",-1))<0: return false
	for p in t.points:
		if not p is Dictionary or not p.get("cell") is Array or p.cell.size()!=2 or not w.inside(w.pos(p.cell)) or not p.get("action") is String or (p.resource!="" and not resources.has(p.resource)): return false
		if p.has("band") and (s.mode not in ["glide_course","dive_course"] or not w.Combat.integral(p.band) or p.band<0 or p.band>4): return false
	if s.mode in ROUTES and (t.points.is_empty() or int(t.cursor)>=t.points.size()): return false
	if t.token!="" and (not resources.has(t.token) or resources[t.token].kind!="leaf"): return false
	if t.tree!="" and (not resources.has(t.tree) or resources[t.tree].kind!="tree" or not t.goal is Array or t.goal.size()!=2 or w.distance(w.pos(t.goal),w.pos(resources[t.tree].cell))!=1): return false
	if s.mode=="mirror_game" and t.get("leader") not in ids: return false
	if s.mode=="formation_flight":
		if t.lanes.size()!=ids.size() or int(t.cursor)>=4: return false
		var arrived:Variant=t.get("formation_arrived",[])
		if not arrived is Array or arrived.size()>=ids.size() or int(t.get("formation_wait",0)) not in range(8): return false
		var done:Dictionary={}
		for uid in arrived:
			if uid not in ids or done.has(uid): return false
			done[uid]=true
		var occupied:Dictionary={}
		for uid in ids:
			if not t.lanes.has(uid) or t.lanes[uid].size()!=5: return false
			for i in range(5):
				var p:Variant=t.lanes[uid][i]
				if not p is Array or p.size()!=2 or not w.inside(w.pos(p)) or occupied.has(w.key(w.pos(p))): return false
				if i>0 and w.distance(w.pos(p),w.pos(t.lanes[uid][i-1]))!=1: return false
				occupied[w.key(w.pos(p))]=true
			if s.members[uid].slot!=t.lanes[uid][int(t.cursor)+(1 if uid in arrived else 0)]: return false
	return true
