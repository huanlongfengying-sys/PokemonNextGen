extends RefCounted
## Official challenge credentials are owned by the same migrating human mind.
## Every battle uses the native trainer contest; no generated leader/party,
## separate experience, wallet or clock. A bounded series records native KOs only.
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const GYMS={"pewter":"\u7070\u8272","cerulean":"\u84dd\u8272","vermilion":"\u6a59\u8272","celadon":"\u5f69\u8679","fuchsia":"\u7c89\u7ea2","saffron":"\u91d1\u8272","cinnabar":"\u6df1\u7ea2","viridian":"\u7eff\u8272"}
const MAX_RIVALS=12
const LEAGUE_ROUNDS=5
# Fresh entry only: choose a physically safe viewpoint into an existing
# habitat. No founder is spawned, moved, tamed or reserved for the player.
static func opening_cell(w)->Vector2i:
	var origin:=Vector2i(12,12)
	var targets:Array=[]
	var predators:Array=[]
	for a in w.animals.values():
		if not a.alive or a.hp<=0 or a.is_egg or a.custody!="wild" or a.species_id=="HUMAN" or a.has("underground"):continue
		if w.Profiles.hunts(a):predators.append(w.pos(a.cell));continue
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a) or a.attached!="":continue
		targets.append(a)
	targets.sort_custom(func(a,b):return w.distance(origin,w.pos(a.cell))<w.distance(origin,w.pos(b.cell)))
	for a in targets:
		var at:Vector2i=w.pos(a.cell)
		for d in [Vector2i(0,1),Vector2i(1,0),Vector2i(-1,0),Vector2i(0,-1)]:
			for radius in [3,4,5,2]:
				var p:Vector2i=at+d*radius
				if not w.inside(p) or not w.walkable(p) or w.Caves.near_portal(w,p) or w.Tribes.protected_nursery(w,p):continue
				if predators.any(func(q):return w.distance(p,q)<=5):continue
				if not w.Defense.detectable(w,p,a) or not w.SpatialMotion.player_clear(w,p,p):continue
				if w.Habitat.sight_clear(w,Vector3(p.x*32,p.y*32,16),w.Motor.point3(w,a)+Vector3(0,0,8)):return p
	return Vector2i(-1,-1)
static func progress(a:Dictionary)->Dictionary:
	return a.get("human_mind",{}).get("competition",{})
static func integer(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and v==floor(v) and v>=0
static func identity(v:Variant)->bool:
	return v is String and not v.is_empty() and v.length()<=128
static func valid_proof(p:Variant,minute:int)->bool:
	if not p is Dictionary or p.size()!=6:return false
	for k in ["opponent","member","defeated","session","region"]:
		if not identity(p.get(k)):return false
	return p.member!=p.defeated and p.session.begins_with("spar:") and Atlas.valid_id(p.region) and integer(p.get("minute")) and p.minute<=minute
static func valid(a:Dictionary,minute:int)->bool:
	var q:Variant=a.get("human_mind",{}).get("competition",{})
	if not q is Dictionary:return false
	if not series_valid(a,minute):return false
	if q.is_empty():return true
	if q.size()!=3 or not q.get("rivals") is Dictionary or q.rivals.size()>MAX_RIVALS or not q.get("badges") is Dictionary or not q.get("league") is Array or q.league.size()>LEAGUE_ROUNDS:return false
	for uid in q.rivals:
		var r:Variant=q.rivals[uid]
		if not identity(uid) or uid==a.uid or not r is Dictionary or r.size()!=4:return false
		for k in ["wins","losses","draws","minute"]:
			if not integer(r.get(k)):return false
		if r.minute>minute or r.wins+r.losses+r.draws<1:return false
	var opponents:Dictionary={};var sessions:Dictionary={}
	for site in q.badges:
		var p:Variant=q.badges[site]
		if not GYMS.has(site) or not valid_proof(p,minute) or p.opponent==a.uid or Atlas.Layout.site_at(Atlas.point(p.region))!=site or sessions.has(p.region+"|"+p.session):return false
		sessions[p.region+"|"+p.session]=true
	if not q.league.is_empty() and q.badges.size()!=GYMS.size():return false
	for p in q.league:
		if not valid_proof(p,minute) or p.opponent==a.uid or Atlas.Layout.site_at(Atlas.point(p.region))!="league" or opponents.has(p.opponent) or sessions.has(p.region+"|"+p.session):return false
		opponents[p.opponent]=true;sessions[p.region+"|"+p.session]=true
	return true
static func state(a:Dictionary)->Dictionary:
	if not a.human_mind.has("competition"):a.human_mind.competition={"rivals":{},"badges":{},"league":[]}
	return a.human_mind.competition
# Fresh contests against a different opponent need not wait for a global
# trainer cooldown; the same actual opponent still has the recovery window.
static func recent_rival(a:Dictionary,b:Dictionary,minute:int)->bool:
	var r:Dictionary=progress(a).get("rivals",{}).get(b.uid,{})
	return not r.is_empty() and minute-int(r.minute)<180
static func rivalry_score(a:Dictionary,b:Dictionary)->int:
	var r:Dictionary=progress(a).get("rivals",{}).get(b.uid,{})
	return mini(20,int(r.get("wins",0))+int(r.get("losses",0))+int(r.get("draws",0)))*10+mini(10,int(r.get("losses",0)))*5
static func note(a:Dictionary,other:String,result:String,minute:int)->void:
	var q:=state(a);var rows:Dictionary=q.rivals
	if not rows.has(other) and rows.size()>=MAX_RIVALS:
		var oldest:Array=rows.keys()
		oldest.sort_custom(func(x,y):return rows[x].minute<rows[y].minute if rows[x].minute!=rows[y].minute else x<y)
		rows.erase(oldest[0])
	var r:Dictionary=rows.get(other,{"wins":0,"losses":0,"draws":0,"minute":minute})
	r[result]+=1;r.minute=minute;rows[other]=r
static func ace(w,h:Dictionary)->String:
	var best:="";var level:=-1
	for uid in w.Trainer.team(w,w.HumanNPC.owner(h)):
		var a:Dictionary=w.animals.get(uid,w.habitat_records.get(uid,{}))
		if a.is_empty() or not a.alive or a.is_egg or w.Trainer.stored(a):continue
		if int(a.level)>level or int(a.level)==level and (best=="" or uid<best):best=uid;level=int(a.level)
	return best
static func room(w,b:Dictionary)->Dictionary:
	var job:Dictionary=b.get("human_mind",{}).get("occupation",{})
	var region:String=str(w.get_meta("region_id",""))
	if not Atlas.valid_id(region) or job.get("region")!=region or job.get("role")!="trainer":return {}
	for r in w.totals.get("kanto_urban_v1",[]):
		if r.use not in ["\u9053\u9986","\u8054\u76df"] or w.pos(r.door)!=w.pos(job.door):continue
		var gate:Dictionary=w.Entities.Buildings.layer_at(w,w.pos(r.door),2)
		if not w.Entities.Buildings.live(w,gate):return {}
		return r
	return {}
static func inside_room(w,a:Dictionary,r:Dictionary)->bool:
	return not a.is_empty() and Rect2i(int(r.rect[0]),int(r.rect[1]),int(r.rect[2]),int(r.rect[3])).grow(-1).has_point(w.pos(a.cell))
static func series_valid(a:Dictionary,minute:int)->bool:
	var host:Variant=a.get("human_mind",{}).get("hosted_challenge",{})
	if not host is Dictionary:return false
	if not host.is_empty() and (host.size()!=3 or not identity(host.get("challenger")) or host.challenger==a.uid or not Atlas.valid_id(host.get("region")) or not integer(host.get("started")) or host.started>minute):return false
	var c:Variant=a.get("human_mind",{}).get("challenge",{})
	if not c is Dictionary:return false
	if c.is_empty():return true
	if c.size()!=10 or not identity(c.get("opponent")) or c.opponent==a.uid or not Atlas.valid_id(c.get("region")) or c.get("site")!=Atlas.Layout.site_at(Atlas.point(c.region)) or (not GYMS.has(c.site) and c.site!="league"):return false
	if not integer(c.get("started")) or c.started>minute or not c.get("repeat") is bool:return false
	var members:Array=[]
	for side in ["first","second"]:
		var ids:Variant=c.get(side)
		if not ids is Array or ids.size()<1 or ids.size()>6:return false
		for uid in ids:
			if not identity(uid) or uid in members or uid in [a.uid,c.opponent]:return false
			members.append(uid)
	if not c.get("session") is String or (c.session!="" and not c.session.begins_with("spar:")) or not c.get("pair") is Array or c.pair.size()!=(0 if c.session=="" else 2):return false
	if c.session!="" and (c.pair[0] not in c.first or c.pair[1] not in c.second):return false
	if not c.get("rounds") is Array or c.rounds.size()>10:return false
	var losses:Array=[];var sessions:Array=[];var previous:int=int(c.started)
	for row in c.rounds:
		if not row is Dictionary or row.size()!=4 or not identity(row.get("session")) or not row.session.begins_with("spar:") or row.session in sessions or row.session==c.session:return false
		if not integer(row.get("minute")) or row.minute<previous or row.minute>minute:return false
		if row.get("winner") not in members or row.get("loser") not in members or row.winner in losses or row.loser in losses or (row.winner in c.first)==(row.loser in c.first):return false
		previous=int(row.minute);sessions.append(row.session);losses.append(row.loser)
	if c.first.all(func(uid):return uid in losses) or c.second.all(func(uid):return uid in losses) or c.pair.any(func(uid):return uid in losses):return false
	return true
static func roster(w,h:Dictionary)->Array:
	var out:Array=[]
	for uid in w.Trainer.team(w,w.HumanNPC.owner(h)):
		var a:Dictionary=w.animals.get(uid,w.habitat_records.get(uid,{}))
		if not a.is_empty() and a.alive and not a.is_egg and not w.Trainer.stored(a):out.append(uid)
	return out
static func active_series(w,a:Dictionary)->Dictionary:
	var c:Dictionary=a.get("human_mind",{}).get("challenge",{})
	if c.is_empty() or not a.alive or a.hp<=0 or c.region!=str(w.get_meta("region_id","")) or w.minute-int(c.started)>1440:return {}
	if c.session!="" and not w.duels.has(c.session):return {}
	return c
# Interrupted venues and departed roster members cannot reserve a series
# forever. Only reconcile between actual battles; no fabricated result.
static func reconcile_series(w,a:Dictionary)->bool:
	var c:Dictionary=a.get("human_mind",{}).get("challenge",{})
	if c.is_empty() or c.session!="" and w.duels.has(c.session):return false
	var b:Dictionary=w.animals.get(c.opponent,{})
	var reason:=""
	if not a.alive or c.region!=str(w.get_meta("region_id","")):reason="challenger_unavailable"
	elif b.is_empty() or not b.alive or room(w,b).is_empty():reason="venue_unavailable"
	elif c.session!="" or w.minute-int(c.started)>1440:reason="expired"
	else:
		var first:=roster(w,a);var second:=roster(w,b)
		if c.first!=first or c.second!=second:reason="roster_changed"
	if reason=="":return false
	if not cancel(w,a):return false
	w.event("trainer_series_cancelled",a.uid,{"opponent":c.opponent,"region":c.region,"site":c.site,"reason":reason})
	return true
static func active_host(w,b:Dictionary)->Dictionary:
	var h:Dictionary=b.get("human_mind",{}).get("hosted_challenge",{})
	if h.is_empty() or h.region!=str(w.get_meta("region_id","")) or not b.alive or b.hp<=0:return {}
	var a:Dictionary=w.animals.get(h.challenger,{})
	if a.is_empty() or not a.alive or a.hp<=0:return {}
	var c:=active_series(w,a)
	return a if not c.is_empty() and c.opponent==b.uid and c.started==h.started else {}
static func committed(w,a:Dictionary)->bool:
	return not active_series(w,a).is_empty() or not active_host(w,a).is_empty()
# Resolve from the canonical owner, not a new per-member state or a
# world scan. Only members still in an accepted series are reserved.
static func reserved(w,a:Dictionary)->bool:
	if not w.has_method("advance_realtime"):return false
	if a.get("species_id")=="HUMAN":return committed(w,a)
	var who:String=a.get("trainer_id","")
	if who=="":return false
	var h:Dictionary=w.Entities.Buildings.owner_body(w,who)
	if h.is_empty():return false
	var c:=active_series(w,h)
	if not c.is_empty():return a.uid in remaining(c,"first")
	var challenger:=active_host(w,h)
	if challenger.is_empty():return false
	c=active_series(w,challenger)
	return a.uid in remaining(c,"second")
static func waiting_in_venue(w,a:Dictionary)->bool:
	if not reserved(w,a):return false
	var who:String=a.get("trainer_id","")
	var h:Dictionary=w.Entities.Buildings.owner_body(w,who)
	if h.is_empty():return false
	var c:=active_series(w,h)
	var host:Dictionary=h if c.is_empty() else w.animals.get(c.opponent,{})
	var venue:=room(w,host)
	return not venue.is_empty() and inside_room(w,a,venue)
static func release_host(w,a:Dictionary,c:Dictionary)->void:
	var b:Dictionary=w.animals.get(c.get("opponent",""),{})
	if not b.is_empty() and b.get("human_mind",{}).get("hosted_challenge",{}).get("challenger")==a.uid:
		b.human_mind.erase("hosted_challenge")
static func remaining(c:Dictionary,side:String)->Array:
	var defeated:Array=c.rounds.map(func(row):return row.loser)
	return c[side].filter(func(uid):return uid not in defeated)
# Choose only a real remaining member, never a KO or a stored reserve.
# The player may explicitly select another legal member in the menu.
static func ready_members(w,ids:Array)->Array:
	return ids.filter(func(uid):
		var p:Dictionary=w.animals.get(uid,{})
		return not p.is_empty() and p.alive and p.hp>0 and not p.is_egg and not w.Trainer.stored(p) and w.duel_of(uid)=="" and int(p.get("spar_retry",0))<=w.minute)
static func next_member(w,ids:Array,preferred:String="")->String:
	var ready:=ready_members(w,ids)
	if preferred in ready:return preferred
	for uid in ready:
		if not w.Trainer.contained(w.animals[uid]) and w.Combat.trainer_challenge_ready(w,w.animals[uid]):return uid
	return str(ready[0]) if not ready.is_empty() else ""
# Use the existing geographic service plan, not a second quest registry.
# Credentials alone indicate completion; no unexplored city is credited.
static func destinations(a:Dictionary)->Dictionary:
	var q:=progress(a);var result:Dictionary={}
	var service=preload("res://runtime/ecology/ecology_kanto_services.gd")
	for site in GYMS:
		for id in Atlas.Layout.SITES[site].cells:
			if service.local(id).any(func(row):return row.use=="\u9053\u9986"):
				result[id]={"site":site,"earned":q.get("badges",{}).has(site),"locked":false};break
	for id in Atlas.Layout.SITES.league.cells:
		if service.local(id).any(func(row):return row.use=="\u8054\u76df"):
			result[id]={"site":"league","earned":q.get("league",[]).size()==LEAGUE_ROUNDS,"locked":q.get("badges",{}).size()<GYMS.size()};break
	return result
# Plan on the existing public road graph, not a new world/map registry.
# Return a real next adjacent district and the credential destination.
static func travel_target(a:Dictionary,region:String)->Dictionary:
	var transport=preload("res://runtime/ecology/ecology_kanto_transport.gd")
	var destinations_:Dictionary=destinations(a)
	var visited:Dictionary={region:""}
	var queue:Array=[region];var cursor:=0
	while cursor<queue.size():
		var id:String=queue[cursor];cursor+=1
		var goal:Dictionary=destinations_.get(id,{})
		if not goal.is_empty() and not goal.earned and not goal.locked:
			var next:String=id
			while visited[next]!="" and visited[next]!=region:next=visited[next]
			return {"destination":id,"next":next,"site":goal.site}
		for peer in transport.exits(id):
			if not visited.has(peer):
				visited[peer]=id;queue.append(peer)
	return {}

static func next_foe(w,ids:Array)->String:
	var best:="";var level:=-1
	for uid in ids:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not a.alive or a.hp<=0:continue
		if int(a.level)>level or int(a.level)==level and (best=="" or uid<best):best=uid;level=int(a.level)
	return best
# Rank the existing local employees by their actual ace. The strongest
# surviving five constitute the active circuit; no synthetic trainers.
static func league_roster(w,r:Dictionary,challenger:Dictionary,exclude:Array=[])->Array:
	var candidates:Array=[]
	for who in w.trainers:
		if not str(who).begins_with("trainer:human:"):continue
		var uid:String=str(who).trim_prefix("trainer:human:")
		if uid==challenger.uid or uid in exclude:continue
		var h:Dictionary=w.animals.get(uid,w.habitat_records.get(uid,{}))
		if h.is_empty() or not h.alive or h.hp<=0 or room(w,h)!=r:continue
		var member:=ace(w,h)
		if member=="":continue
		var record:Dictionary=w.animals.get(member,w.habitat_records.get(member,{}))
		if record.is_empty():continue
		candidates.append({"uid":uid,"level":int(record.level)})
	candidates.sort_custom(func(x,y):return x.level>y.level if x.level!=y.level else x.uid<y.uid)
	candidates=candidates.slice(0,maxi(0,LEAGUE_ROUNDS-exclude.size()))
	candidates.reverse()
	return candidates.map(func(row):return row.uid)
static func official(w,a:Dictionary,b:Dictionary,rematch:bool=false)->Dictionary:
	if a.is_empty() or b.is_empty() or not w.Tribes.Diplomacy.available(w,a,b):return {}
	if active_series(w,a).is_empty() and (w.minute%1440<480 or w.minute%1440>=1200):return {}
	var r:=room(w,b)
	if r.is_empty() or not inside_room(w,a,r) or not inside_room(w,b,r):return {}
	var c:=active_series(w,a)
	var hosting:=active_host(w,b)
	if not hosting.is_empty() and hosting.uid!=a.uid:return {}
	if not active_host(w,a).is_empty() or not active_series(w,b).is_empty():return {}
	var first:=roster(w,a);var second:=roster(w,b)
	if first.is_empty() or second.is_empty():return {}
	if not c.is_empty():
		if c.opponent!=b.uid or c.session!="" or first!=c.first or second!=c.second:return {}
		var foe:=next_foe(w,remaining(c,"second"))
		if foe=="":return {}
		return {"site":c.site,"foe":foe,"region":c.region,"first":remaining(c,"first"),"second":remaining(c,"second"),"repeat":c.repeat,"continuing":true}
	# Do not start a fresh team challenge against only the already healthy
	# subset. Recovery belongs to normal medicine/rest, not the tournament.
	for uid in first+second:
		if w.animals.get(uid,{}).get("hp",0)<=0:return {}
	var foe:=ace(w,b)
	if foe=="":return {}
	var region:String=str(w.get_meta("region_id",""))
	var site:String=Atlas.Layout.site_at(Atlas.point(region))
	var q:=progress(a)
	if r.use=="\u9053\u9986":
		if not GYMS.has(site) or q.get("badges",{}).has(site)!=rematch:return {}
		# Appoint the strongest living on-site trainer who actually has an ace.
		# A dead/absent resident cannot be silently replaced with a free NPC.
		var strength:int=int(w.animals.get(foe,w.habitat_records.get(foe,{})).level)
		for who in w.trainers:
			if not str(who).begins_with("trainer:human:"):continue
			var uid:String=str(who).trim_prefix("trainer:human:")
			if uid==b.uid:continue
			var h:Dictionary=w.animals.get(uid,{})
			if h.is_empty() or not h.alive or h.hp<=0 or not inside_room(w,h,r) or room(w,h)!=r:continue
			var candidate:=ace(w,h)
			if candidate=="":continue
			var rank:int=int(w.animals.get(candidate,w.habitat_records.get(candidate,{})).level)
			if rank>strength or rank==strength and h.uid<b.uid:return {}
	elif r.use=="\u8054\u76df":
		if site!="league" or q.get("badges",{}).size()!=GYMS.size():return {}
		if rematch:
			if q.get("league",[]).size()!=LEAGUE_ROUNDS:return {}
		else:
			var wins:Array=q.get("league",[])
			if wins.size()>=LEAGUE_ROUNDS or wins.any(func(p):return p.opponent==b.uid):return {}
			# A previously defeated trainer need not remain alive, employed
			# or in the current top five. Only the remaining real vacancies
			# must be filled. Never require a sixth opponent after promotion.
			var beaten:Array=wins.map(func(p):return p.opponent)
			var remaining_hosts:=league_roster(w,r,a,beaten)
			if remaining_hosts.size()<LEAGUE_ROUNDS-wins.size() or remaining_hosts.is_empty():return {}
			var next:String=remaining_hosts.back() if wins.size()==LEAGUE_ROUNDS-1 else remaining_hosts[0]
			if b.uid!=next:return {}
	else:return {}
	return {"site":site,"foe":foe,"region":region,"first":first,"second":second,"repeat":rematch,"continuing":false}
static func begin_round(w,a:Dictionary,b:Dictionary,sid:String,offer:Dictionary)->void:
	var scope:Dictionary=offer.scope
	if scope.is_empty():return
	if not scope.continuing:
		release_host(w,a,a.human_mind.get("challenge",{}))
		a.human_mind.challenge={"opponent":b.uid,"site":scope.site,"region":scope.region,"started":w.minute,"repeat":scope.repeat,"first":scope.first.duplicate(),"second":scope.second.duplicate(),"rounds":[],"session":"","pair":[]}
	w.task_calendar.schedule("human_series",a.uid,w.minute)
	var c:Dictionary=a.human_mind.challenge
	b.human_mind.hosted_challenge={"challenger":a.uid,"region":c.region,"started":c.started}
	c.session=sid;c.pair=[offer.first,offer.second]
	# Accepted competition supersedes optional leisure, but does not
	# interrupt defense, unrelated battles, feeding or real medical needs.
	for uid in c.first+c.second+[a.uid,b.uid]:
		var member:Dictionary=w.animals.get(uid,{})
		if member.is_empty() or w.duel_of(uid)!="" or w.Defense.active(member):continue
		if member.leisure_id!="":w.Leisure.remove(w,member,"trainer_challenge")
		if member.play_partner!="":w.Social.cancel(w,member)
static func settle_round(w,a:Dictionary,b:Dictionary,s:Dictionary,winner:String,scope:Dictionary)->void:
	if scope.is_empty():return
	var c:Dictionary=a.human_mind.get("challenge",{})
	# Old active one-ace saves retain their original settlement contract.
	if c.is_empty():
		if not scope.has("first") and winner==a.uid:award(w,a,b,s,scope)
		return
	if c.session!=s.id or c.pair!=s.ids or c.opponent!=b.uid or c.region!=str(w.get_meta("region_id","")):return
	c.session="";c.pair=[]
	if winner=="":
		release_host(w,a,c)
		a.human_mind.erase("challenge");w.task_calendar.cancel("human_series",a.uid)
		return
	var i:int=0 if winner==a.uid else 1
	c.rounds.append({"winner":s.ids[i],"loser":s.ids[1-i],"session":s.id,"minute":w.minute})
	var won:bool=remaining(c,"second").is_empty()
	var lost:bool=remaining(c,"first").is_empty()
	w.event("trainer_series_round",a.uid,{"opponent":b.uid,"session":s.id,"winner":winner,"first_left":remaining(c,"first").size(),"second_left":remaining(c,"second").size()})
	if not won and not lost:return
	if won:
		if not c.repeat:award(w,a,b,s,scope)
		# A rematch is meaningful without minting a second badge. Pay only
		# finite supplies actually owned by the defeated trainer.
		prize(w,a,b,s,c)
	w.event("trainer_series_finished",a.uid,{"opponent":b.uid,"site":c.site,"won":won,"repeat":c.repeat,"rounds":c.rounds.size(),"session":s.id})
	release_host(w,a,c)
	a.human_mind.erase("challenge");w.task_calendar.cancel("human_series",a.uid)
static func prize(w,a:Dictionary,b:Dictionary,s:Dictionary,c:Dictionary)->void:
	var from:String=w.HumanNPC.owner(b);var to:String=w.HumanNPC.owner(a)
	var source=w.Trainer.bag(w,from);var target=w.Trainer.bag(w,to)
	if source==null or target==null or from==to:return
	for item in ["MAXETHER","SUPERPOTION","POTION","POKEBALL"]:
		# Do not take the last two medicines or last ball, or stock promised
		# to an existing customer. Both bag copies must accept before commit.
		var reserve:int=w.HumanNPC.Settlement.sale_reserve(b,item,1 if item=="POKEBALL" else 2)
		if source.quantity(item)<=reserve or not target.can_add(item,1):continue
		if not source.remove(item) or not target.add(item,1):return
		w.trainers[from].bag=source.snapshot();w.trainers[to].bag=target.snapshot()
		w.event("trainer_series_prize",a.uid,{"opponent":b.uid,"session":s.id,"site":c.site,"item":item,"quantity":1,"from":from,"to":to})
		return
static func cancel(w,a:Dictionary)->bool:
	var c:Dictionary=a.get("human_mind",{}).get("challenge",{})
	if c.is_empty() or c.session!="" and w.duels.has(c.session):return false
	release_host(w,a,c)
	a.human_mind.erase("challenge");w.task_calendar.cancel("human_series",a.uid)
	return true
static func award(w,a:Dictionary,b:Dictionary,s:Dictionary,scope:Dictionary)->bool:
	if scope.is_empty() or scope.get("region")!=str(w.get_meta("region_id","")) or scope.get("foe")!=s.ids[1]:return false
	var q:=state(a);var site:String=scope.get("site","")
	var p:Dictionary={"opponent":b.uid,"member":s.ids[0],"defeated":s.ids[1],"session":s.id,"region":scope.region,"minute":w.minute}
	if not valid_proof(p,w.minute):return false
	if GYMS.has(site):
		if q.badges.has(site) or Atlas.Layout.site_at(Atlas.point(scope.region))!=site:return false
		q.badges[site]=p
	elif site=="league":
		if q.badges.size()!=GYMS.size() or q.league.size()>=LEAGUE_ROUNDS or q.league.any(func(row):return row.opponent==b.uid):return false
		q.league.append(p)
	else:return false
	w.event("trainer_credential_earned",a.uid,{"site":site,"other":b.uid,"id":s.id,"region":scope.region,"member":p.member,"defeated":p.defeated,"rank":q.league.size() if site=="league" else q.badges.size()})
	return true
static func label(a:Dictionary)->String:
	var q:=progress(a)
	var count:int=q.get("badges",{}).size();var league:int=q.get("league",[]).size()
	var c:Dictionary=a.get("human_mind",{}).get("challenge",{})
	var text: String="\u5fbd\u7ae0 %d/8 \u00b7 \u8054\u76df %d/5%s"%[count,league," \u51a0\u519b" if league==LEAGUE_ROUNDS else ""]
	if not c.is_empty():text+=" / "+str(remaining(c,"first").size())+" vs "+str(remaining(c,"second").size())
	return text
