extends RefCounted
## Shared human household growth and care transaction. Existing game-time,
## individual identity, family relationship and inventory are authoritative.
const Human=preload("res://runtime/ecology/ecology_human_species.gd")
const Relation=preload("res://runtime/ecology/ecology_relationships.gd")
const PREFIX="trainer:human:"
static func lookup(w,uid:String)->Dictionary:
	var a:Dictionary=w.animals.get(uid,{})
	if a.is_empty() and "habitat_records" in w:a=w.habitat_records.get(uid,{})
	if a.is_empty() and "detailed_records" in w:a=w.detailed_records.get(uid,{})
	return a

# Death is authoritative. A missing or travelling owner never triggers a transfer.
static func succeed_facilities(w,a:Dictionary)->void:
	if a.alive or a.get("player_avatar",false):return
	var old:String=PREFIX+a.uid
	var next_owner:=""
	var rank:=4
	var contracts:Array=[]
	var region:String=str(w.get_meta("region_id","local"))
	for key in w.trainers:
		if not key.begins_with(PREFIX) or key==old:continue
		var b:=lookup(w,key.trim_prefix(PREFIX))
		if b.is_empty() or not b.alive or b.get("player_avatar",false) or b.get("species_id")!="HUMAN":continue
		var c:Dictionary=b.human_mind.get("employment",{})
		if c.get("issuer","")==old and c.region==region:contracts.append(b)
		if Human.child(b) or b.has("region_journey") or b.custody!="wild":continue
		var priority:=0 if a.uid in b.parents else 1 if b.uid in a.parents else 2 if w.Courtship.related(a,b) else 4
		if priority==4 and not a.human_mind.home.is_empty() and a.human_mind.home==b.human_mind.home and w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute):priority=3
		if priority<rank or priority==rank and priority<4 and key<next_owner:
			next_owner=key;rank=priority
	if next_owner=="":return
	w.Trainer.inherit_wallet(w,old,next_owner)
	var moved:Dictionary={}
	for id in w.resource_kind_index.get("structure",[]):
		var building:Dictionary=w.resources.get(id,{}).get("building",{})
		if building.get("builder")!=old:continue
		var claim:Dictionary=w.HumanNPC.Accounts.distress(w,w.resources[id])
		building.builder=next_owner;moved[id]=true
		if not claim.is_empty():
			var inherited:=claim.duplicate()
			inherited.issuer=next_owner
			w.event("human_payroll_inherited",a.uid,inherited)
	if moved.is_empty():return
	for worker in contracts:
		var c:Dictionary=worker.human_mind.employment
		if not moved.has(c.facility):continue
		w.HumanNPC.index_order(w,worker,true)
		if PREFIX+worker.uid==next_owner or w.minute>=w.HumanNPC.Settlement.expires(c):
			worker.human_mind.erase("employment")
			w.task_calendar.cancel("human_contract",worker.uid)
		else:
			c.issuer=next_owner
			w.HumanNPC.index_order(w,worker)
		if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(worker.uid)
	w.event("human_facility_succession",a.uid,{"owner":next_owner,"count":moved.size()})

static func valid(a:Dictionary,trainers:Dictionary,minute:int)->bool:
	var p:Variant=a.human_mind.get("family_expectation",{})
	if not p is Dictionary:return false
	if Human.child(a) and (a.human_mind.has("employment") or a.human_mind.has("procurement") or not a.get("human_job",{}).is_empty()):return false
	if p.is_empty():return not a.human_mind.has("family_expectation")
	if p.size()!=3 or a.gender!="FEMALE" or Human.child(a) or a.get("player_avatar",false) or not p.get("partner") is String or p.partner==a.uid or not trainers.has(PREFIX+p.partner):return false
	for k in ["started","due"]:
		var n:Variant=p.get(k)
		if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(n) or n<0:return false
	return p.started<=minute and p.due==p.started+Human.FAMILY_WAIT and a.last_breed>=p.started

static func settled(w,a:Dictionary)->bool:
	return w.HumanNPC.available(w,a) and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and not a.has("region_journey") and a.human_job.is_empty()

static func adult_ready(w,a:Dictionary)->bool:
	return not a.is_empty() and a.get("species_id","")=="HUMAN" and not a.get("player_avatar",false) and not Human.child(a) and a.age>=Human.MATURITY and a.custody=="wild" and settled(w,a) and a.hunger<25 and a.thirst<25 and a.energy>=65 and w.Vitals.percent(a)>=85 and a.sleep_pressure<50 and w.minute>=int(a.get("breed_attempt_until",0)) and (a.last_breed<0 or w.minute-int(a.last_breed)>=Human.FAMILY_INTERVAL) and not a.human_mind.has("family_expectation")

# Adult residents build relationships by the existing paid diplomacy
# interaction. No free affection or partner assignment from proximity.
static func household_contact(w,a:Dictionary,b:Dictionary,paid_minutes:int=0)->bool:
	if not adult_ready(w,a) or not adult_ready(w,b) or a.gender!="FEMALE" or b.gender!="MALE" or w.Courtship.related(a,b):return false
	if not w.Tribes.Diplomacy.available(w,a,b):return false
	var x:Dictionary=a.human_mind.home;var y:Dictionary=b.human_mind.home
	if x.is_empty() or y.is_empty() or x.region!=str(w.get_meta("region_id","")) or y.region!=x.region:return false
	# Only share the existing home after an established mutual bond and
	# both bodies actually arrive inside its original residence.
	if x!=y and w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute):
		var center:Vector2i=w.pos(x.cell)
		var capacity:int=w.Entities.Buildings.housing(w,center)
		if capacity>0:
			if w.distance(w.pos(a.cell),center)>1 or w.distance(w.pos(b.cell),center)>1:return false
		else:
			for row in w.totals.get("kanto_urban_v1",[]):
				if row.use!="\u4f4f\u5b85" or w.pos(row.entry)!=center:continue
				var room:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3])).grow(-1)
				if not room.has_point(w.pos(a.cell)) or not room.has_point(w.pos(b.cell)):return false
				capacity=preload("res://runtime/ecology/ecology_kanto_urban.gd").resident_capacity(row)
				break
		if capacity<=0:return false
		for who in w.trainers:
			if not who.begins_with(PREFIX):continue
			var resident:=lookup(w,who.trim_prefix(PREFIX))
			if resident.is_empty() or not resident.alive or resident.get("human_mind",{}).get("home",{})!=x:continue
			capacity-=1
			if capacity<=0:return false
		if not w.Tribes.Diplomacy.parley(w,a,b,paid_minutes):return false
		b.human_mind.home=x.duplicate(true)
		w.event("human_household_joined",b.uid,{"partner":a.uid,"cell":x.cell.duplicate(),"region":x.region})
		return true
	if x!=y and w.distance(w.pos(a.cell),w.pos(b.cell))>2:return false
	return w.Tribes.Diplomacy.parley(w,a,b,paid_minutes)

# A real social visit uses the same native/remote movement and door owner as
# work commutes. Only local acquaintances or nearby willing strangers qualify.
static func visit(w,a:Dictionary,b:Dictionary)->Dictionary:
	if not adult_ready(w,a) or not adult_ready(w,b) or w.Courtship.related(a,b):return {}
	var x:Dictionary=a.human_mind.home;var y:Dictionary=b.human_mind.home
	if x.is_empty() or y.is_empty() or x.region!=str(w.get_meta("region_id","")) or y.region!=x.region:return {}
	if not w.Tribes.Traits.willing(a,b,"social") or not w.Tribes.Traits.willing(b,a,"social"):return {}
	var bonded:bool=w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute)
	var radius:int=24 if bonded else 8
	var at:Vector2i=w.pos(a.cell);var dest:Vector2i=w.pos(b.cell)
	if w.distance(at,dest)>radius:return {}
	var mover:Dictionary=a
	# Once bonded, converge on the established residence rather than
	# assigning a household remotely or chasing each other in circles.
	if bonded:
		var camp:Vector2i=w.pos(x.cell)
		if w.Entities.Buildings.housing(w,camp)>0:
			if w.distance(at,camp)>1:return a if w.HumanNPC.approach_site(w,a,camp,24) else {}
			if w.distance(dest,camp)>1:return b if w.HumanNPC.approach_site(w,b,camp,24) else {}
			return {}
		for row in w.totals.get("kanto_urban_v1",[]):
			if row.use!="\u4f4f\u5b85" or w.pos(row.entry)!=w.pos(x.cell):continue
			var room:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3])).grow(-1)
			if x==y and (w.distance(at,w.pos(row.door))>radius or w.distance(dest,w.pos(row.door))>radius):return {}
			if not room.has_point(at) and w.HumanNPC.urban_access(w,a,row):return a
			if not room.has_point(at):return {}
			mover=b;dest=at
			if not room.has_point(w.pos(b.cell)) and w.HumanNPC.urban_access(w,b,row):return b
			break
	if w.distance(w.pos(mover.cell),dest)<=2 and w.Tribes.Diplomacy.available(w,a,b):return {}
	if w.HumanNPC.approach_site(w,mover,dest,radius+1):return mover
	return {}

static func household_ready(w,a:Dictionary,b:Dictionary)->bool:
	if not adult_ready(w,a) or not adult_ready(w,b) or a.gender!="FEMALE" or b.gender!="MALE":return false
	var x:Dictionary=a.human_mind.home;var y:Dictionary=b.human_mind.home
	if x.is_empty() or x!=y or x.region!=str(w.get_meta("region_id","")):return false
	var home:Vector2i=w.pos(x.cell)
	var near_home:bool=w.distance(w.pos(a.cell),home)<=8 and w.distance(w.pos(b.cell),home)<=8
	if not near_home:
		for row in w.totals.get("kanto_urban_v1",[]):
			if w.pos(row.entry)!=home:continue
			var room:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3])).grow(-1)
			near_home=room.has_point(w.pos(a.cell)) and room.has_point(w.pos(b.cell))
			break
	if not near_home:return false
	if w.Courtship.related(a,b) or not w.Tribes.Diplomacy.available(w,a,b) or not w.Tribes.bond(a,b,w.minute) or not w.Tribes.bond(b,a,w.minute):return false
	if not w.Tribes.Traits.willing(a,b,"social") or not w.Tribes.Traits.willing(b,a,"social"):return false
	var B=w.Entities.Buildings
	if B.housing(w,home)==0 and not B.indoor(w,w.pos(a.cell)) and B.layer_at(w,home,0).is_empty() and not w.DIRS.any(func(d):return B.indoor(w,home+d)):return false
	for adult in [a,b]:
		var npc=w.HumanNPC;var bag:Dictionary=npc.E.counts(w,npc.owner(adult))
		if npc.Brain.food_stock(w,bag,npc.E.GOODS)<3 or npc.Brain.bag_food(w,bag,npc.E.GOODS,true)=="":return false
	return true

static func birth_authorized(w,a:Dictionary,b:Dictionary,site:Vector2i)->bool:
	var p:Dictionary=a.get("human_mind",{}).get("family_expectation",{})
	return not p.is_empty() and p.partner==b.get("uid","") and w.minute>=int(p.due) and a.alive and a.hp>0 and a.gender=="FEMALE" and b.get("species_id","")=="HUMAN" and settled(w,a) and w.distance(w.pos(a.cell),site)<=2 and w.walkable(site) and site!=w.player_obstacle and not w.Caves.near_portal(w,site,2)

static func born(w,a:Dictionary,b:Dictionary,spawn:Callable)->String:
	var center:Vector2i=w.pos(a.cell)
	for radius in [1,2]:
		for dy in range(-radius,radius+1):
			for dx in range(-radius,radius+1):
				if absi(dx)+absi(dy)!=radius:continue
				var p:=center+Vector2i(dx,dy)
				if not birth_authorized(w,a,b,p):continue
				var uid:String=spawn.call(a,b,p)
				if uid=="":continue
				return uid
	return ""

# Complete immediately after the canonical native insertion. The single
# authorization is consumed in the same operation, even for direct callers.
static func finish_birth(w,a:Dictionary,b:Dictionary,child:Dictionary)->void:
	child.human_mind.home=a.human_mind.home.duplicate(true)
	child.human_due=w.minute+5
	a.human_mind.erase("family_expectation")
	a.last_breed=w.minute;b.last_breed=w.minute
	w.HumanNPC.S.spend(a,minf(12.0,float(a.energy)))
	a.hunger=minf(100.0,float(a.hunger)+12.0)
	w.Tribes.inherit(w,child)
	w.totals.births+=1
	var details:Dictionary={"parents":child.parents.duplicate(),"cell":child.cell.duplicate(),"species":"HUMAN"}
	w.event("human_birth",child.uid,details)
	Relation.remember(child,{"minute":w.minute,"kind":"human_birth","data":details})
	for parent in [a,b]:
		Relation.remember(parent,{"minute":w.minute,"kind":"human_birth","data":{"child":child.uid}})
		if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(parent.uid)

# Care may be offered by willing adult kin or trusted co-residents.
# This conveys neither parentage nor property rights.
static func can_care(w,a:Dictionary,p:Dictionary)->bool:
	if p.is_empty() or p.uid==a.uid or p.get("species_id","")!="HUMAN" or not p.alive or p.hp<=0 or p.custody!="wild" or Human.child(p) or p.has("underground") or p.has("region_journey"):return false
	if p.uid in a.parents or p.uid==a.get("family_guardian",""):return true
	if p.get("player_avatar",false) or not w.Tribes.Traits.willing(p,a,"social"):return false
	if w.Courtship.related(a,p):return true
	var home:Dictionary=a.human_mind.home
	return not home.is_empty() and home==p.human_mind.home and w.Tribes.bond(a,p,w.minute) and w.Tribes.bond(p,a,w.minute)

static func carers(w,a:Dictionary)->Array:
	var ids:Array=a.parents.duplicate()
	if a.has("family_guardian") and not ids.has(a.family_guardian):ids.append(a.family_guardian)
	var group:String=w.Tribes.group_of(w,a.uid)
	if group!="":
		for uid in w.tribes[group].members:
			if uid not in ids and can_care(w,a,w.animals.get(uid,{})):ids.append(uid)
	return ids

static func caregiver(w,a:Dictionary)->Dictionary:
	var nearest:Dictionary={}
	var distance:=INF
	for uid in carers(w,a):
		var p:=lookup(w,uid)
		if not can_care(w,a,p):continue
		var d:int=w.distance(w.pos(a.cell),w.pos(p.cell))
		if d<distance:nearest=p;distance=d
	return nearest

static func follow(w,a:Dictionary)->bool:
	if not Human.child(a):return false
	var parent:=caregiver(w,a)
	if parent.is_empty():return false
	var at:Vector2i=w.pos(a.cell);var dest:Vector2i=w.pos(parent.cell)
	if w.distance(at,dest)<=2:return false
	return w.HumanNPC.approach_site(w,a,dest,24)

static func provision(w,parent:Dictionary,child:Dictionary)->bool:
	if not Human.child(child) or not can_care(w,child,parent) or not settled(w,parent) or not settled(w,child) or parent.energy<45 or parent.hunger>=35 or parent.thirst>=30 or not w.Trainer.physical_contact(w,w.pos(parent.cell),child,2):return false
	var npc=w.HumanNPC;var need:String=npc.Brain.need_goal(child)
	if need=="":return false
	var from=w.Trainer.bag(w,npc.owner(parent));var to=w.Trainer.bag(w,npc.owner(child))
	if from==null or to==null:return false
	var goods:Dictionary=from.counts.duplicate()
	for id in goods.keys():
		if int(goods[id])<=npc.Settlement.committed_stock(parent,id,w.minute):goods.erase(id);continue
		if int(goods[id])<=1 and not (id=="ECO_CANTEEN_FULL" and child.thirst>=45 and parent.thirst<15):goods.erase(id)
	var item:String=npc.Brain.bag_food(w,goods,npc.E.GOODS,need=="water")
	if item=="" or not npc.Settlement.consumable_ready(w,child,item) or not npc.Settlement.need_gain(w,child,item,need=="water"):return false
	var old_from:Dictionary=from.snapshot();var old_to:Dictionary=to.snapshot()
	if not from.transfer_to(to,item,1):return false
	w.trainers[npc.owner(parent)].bag=from.snapshot();w.trainers[npc.owner(child)].bag=to.snapshot()
	if not npc.consume(w,child,item):
		w.trainers[npc.owner(parent)].bag=old_from;w.trainers[npc.owner(child)].bag=old_to;return false
	npc.S.spend(parent,1.0)
	var vessel:String=npc.E.GOODS.get(item,{}).get("returns","")
	if vessel!="":
		from=w.Trainer.bag(w,npc.owner(parent));to=w.Trainer.bag(w,npc.owner(child))
		if to!=null and from!=null and to.transfer_to(from,vessel,1):
			w.trainers[npc.owner(parent)].bag=from.snapshot();w.trainers[npc.owner(child)].bag=to.snapshot()
	w.event("human_child_provision",parent.uid,{"child":child.uid,"item":item,"amount":1,"minutes":5})
	return true

static func has_budget(ids:Dictionary,uid:String,coarse:bool)->bool:
	return ids.has(uid) and (not coarse or int(ids[uid])>=5)
static func debit(w,ids:Dictionary,a:Dictionary,coarse:bool)->void:
	if coarse:w.HumanNPC.settle_work(w,ids,a)
	else:
		ids.erase(a.uid)
		a.human_due=maxi(int(a.human_due),w.minute+5)

static func due(w,a:Dictionary)->bool:
	if a.is_empty() or not a.alive or not a.has("human_mind") or not a.human_job.is_empty():return false
	var mind:Dictionary=a.human_mind
	if mind.has("family_expectation"):return w.minute>=int(mind.family_expectation.due)
	if w.minute<int(a.human_due):return false
	if Human.child(a):return w.HumanNPC.Brain.need_goal(a)!="" or w.minute>=int(mind.get("family_review",0))
	return a.gender=="FEMALE" and w.minute>=int(mind.get("family_review",0)) and adult_ready(w,a)

static func admit(w,a:Dictionary,batch:Dictionary)->void:
	if not a.has("human_mind") or not a.alive:return
	if due(w,a):batch.pending.append(a)
	elif a.gender=="MALE" and not Human.child(a):batch.peers.append(a)

static func tick(w,ids:Dictionary,spawn:Callable,coarse:bool=false,batch:Dictionary={})->void:
	if ids.is_empty():return
	if batch.is_empty():
		batch={"pending":[],"peers":[]}
		for uid in ids:admit(w,w.animals.get(uid,{}),batch)
	var people:Array=batch.pending.filter(func(a):return has_budget(ids,a.uid,coarse) and w.trainers.has(PREFIX+str(a.uid)))
	for a in people:
		var p:Dictionary=a.human_mind.get("family_expectation",{})
		if p.is_empty() or w.minute<int(p.due) or not has_budget(ids,a.uid,coarse):continue
		var b:=lookup(w,p.partner)
		if b.is_empty():continue
		var uid:=born(w,a,b,spawn)
		if uid!="":debit(w,ids,a,coarse)
	for child in people:
		if not Human.child(child) or not due(w,child):continue
		child.human_mind.family_review=w.minute+60
		if coarse and w.changed_record.is_valid():w.changed_record.call(child.uid)
		for id in carers(w,child):
			var parent:Dictionary=w.animals.get(id,{})
			if parent.is_empty() or not has_budget(ids,id,coarse) or not has_budget(ids,child.uid,coarse):continue
			if provision(w,parent,child) or settled(w,child) and not w.HumanNPC.study_offer(w,child,null,id).is_empty():
				debit(w,ids,parent,coarse);debit(w,ids,child,coarse);break
		if coarse and has_budget(ids,child.uid,true) and settled(w,child) and w.HumanNPC.Brain.need_goal(child)=="":
			var before:int=ids[child.uid]
			if follow(w,child):
				w.HumanNPC.settle_work(w,ids,child,5,before)
	var men:Dictionary={}
	if not people.any(func(a):return a.gender=="FEMALE" and not Human.child(a) and not a.human_mind.has("family_expectation") and due(w,a)):return
	for b in batch.peers:
		if has_budget(ids,b.uid,coarse) and w.trainers.has(PREFIX+str(b.uid)) and adult_ready(w,b):
			w.Tribes.index_contact(men,b.uid,w.pos(b.cell),24)
	for a in people:
		if a.gender!="FEMALE" or Human.child(a) or not has_budget(ids,a.uid,coarse) or not due(w,a) or a.human_mind.has("family_expectation"):continue
		a.human_mind.family_review=w.minute+60
		if coarse and w.changed_record.is_valid():w.changed_record.call(a.uid)
		var at:Vector2i=w.pos(a.cell)
		var candidates:Array=[]
		for uid in w.Tribes.neighbors(men,at,24):
			var b:Dictionary=w.animals[uid]
			var d:int=w.distance(at,w.pos(b.cell))
			if d>24 or not has_budget(ids,b.uid,coarse):continue
			var bonded:bool=w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute)
			if d>8 and not bonded:continue
			if not adult_ready(w,b) or w.Courtship.related(a,b):continue
			candidates.append({"actor":b,"bonded":bonded,"rank":(10000 if bonded else 0)+10*(Relation.affinity(a,b.uid)+Relation.affinity(b,a.uid))-d})
		candidates.sort_custom(func(x,y):return x.rank>y.rank if x.rank!=y.rank else x.actor.uid<y.actor.uid)
		for entry in candidates.slice(0,3):
			var b:Dictionary=entry.actor
			if not household_ready(w,a,b):
				# Bonded co-residents should converge before spending both actions on talk.
				var shared:bool=entry.bonded and not a.human_mind.home.is_empty() and a.human_mind.home==b.human_mind.home
				if not shared and household_contact(w,a,b,5):
					debit(w,ids,a,coarse);debit(w,ids,b,coarse);break
				var before_a:int=int(ids.get(a.uid,0));var before_b:int=int(ids.get(b.uid,0))
				var origin:Vector2i=w.pos(b.cell)
				var mover:=visit(w,a,b)
				if not mover.is_empty():
					if mover.uid==b.uid and origin/25!=w.pos(b.cell)/25:
						men[origin/25].erase(b.uid)
						w.Tribes.index_contact(men,b.uid,w.pos(b.cell),24)
					var before:int=before_a if mover.uid==a.uid else before_b
					if coarse:w.HumanNPC.settle_work(w,ids,mover,5,before)
					else:debit(w,ids,mover,false)
					break
				continue
			var chance:=clampf(0.35+0.0025*(float(a.get("birth_aptitude",{}).get("fertility",50))+float(b.get("birth_aptitude",{}).get("fertility",50))),0.35,0.85)
			var success:bool=w.rng.randf()<chance
			for adult in [a,b]:
				adult.breed_attempt_until=w.minute+360
				w.HumanNPC.S.spend(adult,2.0)
				debit(w,ids,adult,coarse)
			if success:
				a.human_mind.family_expectation={"partner":b.uid,"started":w.minute,"due":w.minute+Human.FAMILY_WAIT}
				a.last_breed=w.minute;b.last_breed=w.minute
			w.event("human_family_attempt",a.uid,{"partner":b.uid,"success":success,"chance":chance})
			break
