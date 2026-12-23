extends RefCounted
## Optional discoveries inside the existing authoritative mountain caves.
## Caves owns topology/portals, native movement owns arrival, Materials owns ore.
## No substitute battle, inventory, creature, clock, map or save ledger.
const Caves=preload("res://runtime/ecology/ecology_caves.gd")
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
const LocalReach=preload("res://runtime/ecology/ecology_local_reach.gd")
const Legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
const MODES={"dynamax":"极巨巢穴","tera":"太晶洞穴","adventure":"极巨大冒险"}
const GOAL_COUNT={"dynamax":2,"tera":3,"adventure":4}
const HARVEST_ENERGY:=12.0
const WATT_ITEM:="ECO_WATT"
const WATT_PIECE_COST:=180
const WISHING_LIMIT:=3
const SOUP_MUSHROOM_COST:=3
const SOUP_ENERGY_COST:=8.0
const VEIN_UNITS:=8
const VEIN_ENERGY:=6.0
const TERA_TRACE_ENERGY:=4.0
const RELIC_ENERGY:=5.0
const VEIN_TYPES={"limestone":"ROCK","basalt":"ROCK","quartz":"ROCK","iron_ore":"STEEL","clay":"GROUND"}
# Imported, canonical item IDs. Tera Orb is a reusable key item, not an
# expendable shadow charge. The crystal has ONE finite claim per cave.
const REWARDS={
	"tera":{"ROCKTERASHARD":3},
	"dynamax":{"DYNAMAXCANDY":2,"ECO_WATT":100},
	"adventure":{"DYNAMAXCANDYXL":1,"DRAGONTERASHARD":2,"ECO_WATT":40},
}
const BOSS_REWARDS={
	"tera":{"ROCKTERASHARD":2},
	"dynamax":{"DYNAMAXCANDY":1,"ECO_WATT":120},
	"adventure":{"DYNAMAXCANDYXL":1,"ECO_WATT":60,"MAXMUSHROOMS":1},
}
# Finite original-bag supply caches at physically visited Adventure stops.
# The existing paid stage index is the one-time source ledger.
const ADVENTURE_SUPPLIES=[{"POKEBALL":2,"POTION":1,"MAXMUSHROOMS":1},{"SUPERPOTION":1,"MAXMUSHROOMS":1},{"ULTRABALL":1,"MAXMUSHROOMS":1}]
const ADVENTURE_CHIEFS=["RATICATE","SANDSLASH","RHYHORN"]
const RETRY_MINUTES:=2
const MAX_GROUND_STEPS:=14

static func mode(c:Dictionary)->String:
	if c.get("kind","")!="mountain":return ""
	if c.get("id","")==Caves.MOUNTAIN_ID:return "dynamax"
	var id:String=str(c.get("id",""))
	if not id.begins_with("cave:mountain:local_"):return ""
	var tail:String=id.trim_prefix("cave:mountain:local_")
	if not tail.is_valid_int():return ""
	return ["tera","adventure","dynamax"][posmod(int(tail),3)]

static func search(c:Dictionary)->Dictionary:
	# A bounded breadth-first reachability pass over ACTUAL carved, wide floor.
	# The path belongs to Caves; this never carves virtual rooms or shortcuts.
	if c.get("portals",[]).is_empty():return {}
	var start:Vector2i=Caves.pos(c.portals[0].inside)
	var dist:Dictionary={Caves.key(start):0}
	var queue:Array[Vector2i]=[start]
	var i:=0
	while i<queue.size():
		var p:Vector2i=queue[i];i+=1
		for d:Vector2i in Caves.DIRS:
			var q:Vector2i=p+d;var k:String=Caves.key(q)
			if dist.has(k) or int(Caves.tile(c,q).get("width",0))<32:continue
			dist[k]=int(dist[Caves.key(p)])+1;queue.append(q)
	return dist

static func destinations(c:Dictionary)->Array:
	var distances:=search(c)
	var candidates:Array=[]
	for k in distances:
		if int(distances[k])<5:continue
		var p:=Caves.point(k);var tile:=Caves.tile(c,p)
		if tile.get("room","")=="passage" or c.get("river",{}).get("cells",{}).has(k):continue
		candidates.append({"key":k,"distance":int(distances[k])})
	candidates.sort_custom(func(a,b):return a.distance>b.distance if a.distance!=b.distance else a.key<b.key)
	var target:int=GOAL_COUNT.get(mode(c),0)
	var goals:Array=[]
	for candidate in candidates:
		var p:Vector2i=Caves.point(candidate.key)
		if goals.any(func(row):return p.distance_to(Caves.pos(row))<5.0):continue
		goals.append(Caves.xy(p))
		if goals.size()>=target:break
	# Small or historically excavated chambers can have too few alcoves.
	# Widen the search to connected floor, never create new floor or warp.
	if goals.size()<target:
		for candidate in candidates:
			var p:Vector2i=Caves.point(candidate.key)
			if goals.any(func(row):return p.distance_to(Caves.pos(row))<2.0):continue
			goals.append(Caves.xy(p))
			if goals.size()>=target:break
	return goals if goals.size()==target else []

static func short_branch(c:Dictionary,goals:Array)->Array:
	# A real side room outside the direct route to the deepest crystal.
	# Passing through an ordinary through-room must never auto-select it.
	if goals.size()<2:return []
	var direct:Array=Caves.path(c,Caves.pos(c.portals[0].inside),Caves.pos(goals[0]),32.0)
	for i in range(1,goals.size()):
		if not direct.any(func(row):return Caves.pos(row)==Caves.pos(goals[i])):return goals[i].duplicate()
	return []

static func route_risk(c:Dictionary,route:Array)->Dictionary:
	# A navigation hint from ORIGINAL rock stability and river depth, not a
	# parallel random hazard roll. Old caves remain exactly as carved.
	var unstable:int=0;var flooded:int=0
	for cell in route:
		var p:Vector2i=Caves.pos(cell)
		var t:Dictionary=Caves.tile(c,p)
		if int(t.get("stability",100))<65:unstable+=1
		if Caves.river_depth(c,p)>0:flooded+=1
	return {"steps":maxi(0,route.size()-1),"unstable":unstable,"water":flooded}

static func ensure(c:Dictionary,minute:int)->bool:
	# Snapshot validation owns the expensive structural check. An ordinary
	# visible player frame must not traverse the whole cave a second time.
	if c.has("expedition"):return true
	var kind:String=mode(c)
	if kind=="":return false
	var goals:Array=destinations(c)
	if goals.is_empty():return false
	# The cache is saved WITH the canonical cave record. A new exploration
	# can only start after a player physically enters this existing cave.
	c.expedition={"mode":kind,"goals":goals,"branch":"","short_branch":short_branch(c,goals),"stage":0,"started":minute,"finished":-1,"rewarded":false,"band_granted":false,"guardian":"","guardian_issued":false,"boss_started":false,"boss_session":"","boss_result":"","boss_rewarded":false,"boss_retry_at":0,"boss_attempts":0,"boss_issued_at":0,"boss_venue":"unissued","wishing_uses":0,"wish_history":[]}
	return true

static func valid(c:Dictionary)->bool:
	if not c.has("expedition"):return true
	var s:Variant=c.expedition
	if not s is Dictionary or s.get("mode","")!=mode(c) or not s.get("goals") is Array:return false
	var branch:String=str(s.get("branch",""))
	if branch not in ["","direct","short"]:return false
	if s.goals.size()!=int(GOAL_COUNT.get(s.mode,0))-(1 if branch=="short" else 0) or not Caves.integral(s.get("stage")) or int(s.stage)<0 or int(s.stage)>s.goals.size():return false
	var bypass:Variant=s.get("short_branch",[])
	if not bypass is Array or not bypass.is_empty() and (not Caves.coord(bypass) or int(Caves.tile(c,Caves.pos(bypass)).get("width",0))<32):return false
	if branch=="short" and (bypass.is_empty() or bypass not in s.goals or int(s.stage)==0):return false
	if not Caves.integral(s.get("started")) or int(s.started)<0 or not Caves.integral(s.get("finished")) or int(s.finished)<-1:return false
	if (int(s.stage)==s.goals.size())!=(int(s.finished)>=0):return false
	if not s.get("rewarded",false) is bool or not s.get("guardian_issued",false) is bool or not s.get("boss_started",false) is bool or not s.get("guardian","") is String:return false
	# Historic saves without boss_venue contain an already issued surface
	# guardian: they always remain surface encounters, never get teleported.
	var venue:String=str(s.get("boss_venue","surface"))
	if venue not in ["unissued","surface","interior"] or venue=="interior" and (s.mode not in ["tera","dynamax","adventure"] or not s.guardian_issued or s.get("boss_cave_arena",{}).is_empty()) or venue=="unissued" and s.guardian_issued:return false
	if not s.get("boss_arena_arrived",false) is bool or s.get("boss_arena_arrived",false) and venue!="interior":return false
	if not s.get("band_granted",false) is bool or s.get("band_granted",false) and (s.mode!="dynamax" or not s.get("rewarded",false)):return false
	if s.get("rewarded",false) and int(s.stage)!=s.goals.size():return false
	# Historic cleared caves omit these fields. New records remain strict, and
	# all outcomes live with the canonical cave, not a second fight ledger.
	if not s.get("boss_session","") is String or s.get("boss_result","") not in ["","won","caught"] or not s.get("boss_rewarded",false) is bool:return false
	if not s.get("boss_tera_type","") is String or s.get("boss_tera_type","") not in [""]+Special.TERA_TYPES:return false
	if not s.get("boss_max_scale",0.0) is float and not s.get("boss_max_scale",0.0) is int or float(s.get("boss_max_scale",0.0)) not in [0.0]+Special.SCALE_OPTIONS:return false
	if not s.get("boss_max_failure","") is String:return false
	if not Caves.integral(s.get("boss_ground_retry_at",0)) or int(s.get("boss_ground_retry_at",0))<0:return false
	if not s.get("boss_ground_route",[]) is Array or s.get("boss_ground_route",[]).size()>MAX_GROUND_STEPS:return false
	for step in s.get("boss_ground_route",[]):
		if not Caves.coord(step):return false
	for n in ["boss_retry_at","boss_attempts","boss_issued_at"]:
		if not Caves.integral(s.get(n,0)) or int(s.get(n,0))<0:return false
	if s.has("boss_session") and (s.boss_started!=(s.boss_session!="")) or s.get("boss_result","")!="" and s.get("boss_session","")!="":return false
	if s.get("boss_rewarded",false) and (s.get("boss_result","")=="" or not s.get("rewarded",false)):return false
	if s.get("boss_result","")!="" and int(s.stage)!=s.goals.size():return false
	if s.get("boss_result","")!="" and s.get("boss_started",false):return false
	var rounds:Variant=s.get("adventure_rounds",[])
	if not rounds is Array or rounds.size()>ADVENTURE_CHIEFS.size() or (s.mode!="adventure" and not rounds.is_empty()):return false
	var old_guardians:Dictionary={}
	for round_data in rounds:
		if not round_data is Dictionary or not round_data.get("guardian","") is String or round_data.guardian=="" or old_guardians.has(round_data.guardian) or round_data.get("result","") not in ["won","caught"] or not Caves.integral(round_data.get("minute",-1)) or int(round_data.minute)<0:return false
		old_guardians[round_data.guardian]=true
	if rounds.size()==ADVENTURE_CHIEFS.size() and (s.get("boss_result","")=="" or not s.get("boss_rewarded",false)):return false
	var wishes:int=int(s.get("wishing_uses",0))
	var history:Variant=s.get("wish_history",[])
	if not Caves.integral(s.get("wishing_uses",0)) or wishes<0 or wishes>WISHING_LIMIT or (s.mode!="dynamax" and wishes!=0) or not history is Array or history.size()!=wishes:return false
	var old_wishes:Dictionary={}
	for paid in history:
		if not paid is Dictionary or not paid.get("guardian","") is String or paid.guardian=="" or old_wishes.has(paid.guardian) or paid.get("result","") not in ["won","caught"] or not Caves.integral(paid.get("minute",-1)) or int(paid.minute)<0:return false
		old_wishes[paid.guardian]=true
	if old_wishes.has(s.get("guardian","")):return false
	# Optional, read-only arena plan is part of the SAME persisted expedition,
	# not a shadow dungeon or a second guardian record. Historical saves omit it.
	var arena:Variant=s.get("boss_cave_arena",{})
	if not arena is Dictionary:return false
	if not arena.is_empty():
		var legal_scales:Array=Caves.TERA_BOSS_ARENA_SCALES if s.mode=="tera" else Caves.BOSS_ARENA_SCALES
		if arena.get("cave","")!=c.id or arena.get("guardian","")!=s.guardian or arena.get("branch","")!=branch or arena.get("scale",0.0) not in legal_scales:return false
		for field in ["site","player_site","start"]:
			if not Caves.coord(arena.get(field,null)) or not Caves.fits(c,Caves.pos(arena[field]),32.0):return false
		if Caves.pos(arena.start)!=Caves.pos(c.portals[0].inside):return false
		for field in ["route","player_route"]:
			var trace:Variant=arena.get(field,[])
			if not trace is Array or trace.is_empty() or trace.size()>Caves.MAX_TILES:return false
			for i in range(trace.size()):
				if not Caves.coord(trace[i]) or not Caves.fits(c,Caves.pos(trace[i]),32.0):return false
				if i>0 and (Caves.pos(trace[i])-Caves.pos(trace[i-1])).length_squared()!=1:return false
		if arena.route[0]!=arena.start or arena.route.back()!=arena.site or arena.player_route.back()!=arena.player_site:return false
	if not s.get("boss_cave_arena_failure","") is String:return false
	var relic:Variant=s.get("relic",{})
	if not relic is Dictionary:return false
	if not relic.is_empty():
		if relic.size()!=3+int(relic.has("stand")) or not Caves.coord(relic.get("cell")) or relic.get("item","") not in Legacy.RELICS or not relic.get("claimed") is bool:return false
		var point:=Caves.pos(relic.cell)
		if relic.has("stand"):
			if not Caves.coord(relic.stand) or not Caves.fits(c,Caves.pos(relic.stand),32.0) or (Caves.pos(relic.stand)-point).length_squared()!=1 or not Caves.inside(c,point):return false
			if not Caves.tile(c,point).is_empty() and (not Caves.fits(c,point,32.0) or Caves.tile(c,point).get("room","")!="passage"):return false
			if relic.claimed and Caves.tile(c,point).is_empty():return false
		elif not Caves.fits(c,point,32.0) or Caves.tile(c,point).get("room","") not in ["alcove","chamber","storage"]:return false
		if s.goals.any(func(row):return Caves.pos(row)==Caves.pos(relic.cell)) or (not bypass.is_empty() and Caves.pos(bypass)==Caves.pos(relic.cell)):return false
	var seen:Dictionary={}
	for row in s.goals:
		if not Caves.coord(row):return false
		var k:String=Caves.key(Caves.pos(row))
		# Real cave geometry only grows by excavation; floor is never
		# removed in place. Connectivity was checked during creation.
		if seen.has(k) or int(Caves.tile(c,Caves.pos(row)).get("width",0))<32:return false
		seen[k]=true
	return true

# One navigation source for the two projections and bounded lights.
static func route_markers(c:Dictionary)->Array:
	var e:Dictionary=c.get("expedition",{})
	if e.is_empty():return []
	var stage:int=int(e.stage)
	if stage<e.goals.size():
		var markers:Array=[{"kind":"goal","cell":e.goals[stage]}]
		if stage==0 and e.get("branch","")=="" and not e.get("short_branch",[]).is_empty():
			markers.append({"kind":"branch","cell":e.short_branch})
		return markers
	if not e.get("rewarded",false):return [{"kind":"core","cell":e.goals.back()}]
	if e.get("boss_venue","surface")=="interior" and not e.get("boss_cave_arena",{}).is_empty() and e.get("boss_result","")=="":
		return [{"kind":"arena","cell":e.boss_cave_arena.player_site}]
	if e.mode=="adventure" and e.get("boss_rewarded",false) and e.get("adventure_rounds",[]).size()<ADVENTURE_CHIEFS.size():
		return [{"kind":"goal","cell":e.goals[mini(maxi(1,e.get("adventure_rounds",[]).size()),e.goals.size()-1)]}]
	return []

# One optional finite archaeological site inside the existing expedition.
# This does not spawn a second cave or add a periodic process.
static func relic_plan(w,c:Dictionary)->Dictionary:
	var s:Dictionary=c.get("expedition",{})
	if s.is_empty():return {}
	var seed:int=hash(str(w.get_meta("region_id","local"))+"|"+c.id+"|relic")
	var variant:int=posmod(seed,3)
	if variant==2:return {}
	var pool:Array=Legacy.relic_pool(w)
	if pool.is_empty():return {}
	var dist:=search(c);var choices:Array=[]
	for k in dist:
		var p:Vector2i=Caves.point(k)
		if int(dist[k])<6 or Caves.tile(c,p).get("room","") not in ["alcove","chamber","storage"] or c.get("river",{}).get("cells",{}).has(k):continue
		if s.goals.any(func(row):return p.distance_to(Caves.pos(row))<2.0):continue
		if not s.get("short_branch",[]).is_empty() and p.distance_to(Caves.pos(s.short_branch))<2.0:continue
		choices.append(k)
	if choices.is_empty():return {}
	choices.sort()
	var key:String=choices[posmod(hash(str(seed)+"|site"),choices.size())]
	var item:String=pool[posmod(hash(str(seed)+"|item"),pool.size())]
	if variant==1:
		# A sealed archaeological pocket is an ORIGINAL solid wall, not a
		# teleporter or an invisible room. Normal excavation alone exposes it.
		var walls:Array=[]
		for k in choices:
			var at:=Caves.point(k)
			for d in Caves.DIRS:
				var q:=at+Vector2i(d)
				if not Caves.inside(c,q) or not Caves.tile(c,q).is_empty():continue
				walls.append({"cell":Caves.xy(q),"stand":Caves.xy(at),"item":item,"claimed":false})
		if not walls.is_empty():return walls[posmod(hash(str(seed)+"|wall"),walls.size())]
	return {"cell":Caves.xy(Caves.point(key)),"item":item,"claimed":false}

static func relic_marker(c:Dictionary)->Dictionary:
	var relic:Dictionary=c.get("expedition",{}).get("relic",{})
	return relic if not relic.is_empty() and not relic.claimed and not Caves.tile(c,Caves.pos(relic.cell)).is_empty() else {}

static func collect_relic(w,a:Dictionary,c:Dictionary)->String:
	var r:=relic_marker(c)
	if r.is_empty() or not a.get("player_avatar",false) or not Caves.local_body(w,a,c) or w.biology_pending() or w.duel_of(a.uid)!="":return ""
	var u:Dictionary=a.underground
	if u.has("motion") or u.has("local_point") or u.has("point_goal") or Caves.pos(u.cell)!=Caves.pos(r.cell) or not Caves.fits(c,Caves.pos(u.cell),Caves.required_width(a)):return ""
	if a.energy<RELIC_ENERGY:return "遗迹物资尚未取出：需要%d点体力"%int(RELIC_ENERGY)
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null or not bag.add(r.item,1):return "遗迹物资尚未取出：背包容量不足"
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	w.Profiles.Size.pay_energy(a,float(a.energy)-RELIC_ENERGY)
	r.claimed=true
	w.event("relic_recovered",a.uid,{"owner":w.Trainer.PLAYER,"item":r.item,"resource":c.id+"|relic","surface":c.portals[0].surface.duplicate(),"cave":c.id,"underground_cell":r.cell.duplicate(),"treasure_uid":str(w.get_meta("region_id","local"))+"|"+c.id+"|relic"})
	return "发现古代遗物：%s×1（体力%d，遗物已取尽）"%[w.individual.catalog.display_name("items",r.item),int(RELIC_ENERGY)]

static func goal(c:Dictionary)->Vector2i:
	var s:Dictionary=c.get("expedition",{})
	return Caves.pos(s.goals[int(s.stage)]) if not s.is_empty() and int(s.stage)<s.goals.size() else Vector2i(-9999,-9999)

static func guardian(w,c:Dictionary,hero:Dictionary)->bool:
	var s:Dictionary=c.expedition
	if s.get("guardian_issued",false) or s.get("guardian","")!="":return false
	# Genuine wide-gallery caves may issue the *actual* wild boss at the
	# outside mouth, then enter by the original Caves.enter and move by the
	# original Caves.request_move/advance. Older issued surface UIDs are
	# recognized by the missing boss_venue field and never moved or replaced.
	var e:Dictionary=c.portals[0]
	var mouth:Vector2i=Caves.pos(e.surface)
	var species:String="ONIX" if s.mode=="dynamax" else "GEODUDE" if s.mode=="tera" else ADVENTURE_CHIEFS[mini(int(s.get("adventure_rounds",[]).size()),ADVENTURE_CHIEFS.size()-1)]
	if not w.Profiles.supports_species(species) or not w.individual.catalog.has_record("species",species):species="RATTATA"
	if s.mode in ["tera","dynamax","adventure"] and c.get("large_gallery_v1",false) and e.get("open",false) and w.inside(mouth) and w.walkable(mouth) and w.resource_at(mouth)=="" and w.SpatialMotion.player_clear(w,mouth,mouth) and not Caves.occupied(w,c.id,Caves.pos(e.inside)) and not Caves.outgoing_waits(w,c,""):
		var issued:String=w.spawn(species,mouth,"MALE")
		if issued!="":
			var wild:Dictionary=w.animals[issued]
			wild.hunger=15;wild.thirst=15;wild.energy=95.0
			# This is the actual world UID, not a cloned battle-only actor.
			s.guardian=issued;s.guardian_issued=true;s.boss_venue="surface";s.boss_arena_arrived=false
			var preflight:String=plan_cave_boss_arena(w,c,hero)
			if preflight=="ready" and Caves.enter(w,wild,c.id,0):
				s.boss_venue="interior"
				var status:String=Caves.boss_arena_step(w,c,wild,s.boss_cave_arena)
				w.event("cave_expedition_guardian",issued,{"cave":c.id,"mode":s.mode,"surface":w.xy(mouth),"species":species,"venue":"interior","entry":e.inside.duplicate(),"move":status})
				w.event("cave_expedition_boss_entered",issued,{"cave":c.id,"portal":0,"site":s.boss_cave_arena.site.duplicate(),"scale_probe":s.boss_cave_arena.scale,"status":status})
				return true
			# A legitimately spawned UID may fail entry if other wildlife holds
			# the mouth. Keep it a true surface wild, without a single teleport.
			s.erase("boss_cave_arena");s.boss_cave_arena_failure="native_entry_blocked"
			# Reserve a real adjacent surface motor edge immediately so the hero
			# is not stranded behind a guardian stationed on the sole exit.
			for d:Vector2i in w.DIRS:
				if w.Motor.queue_ground(w,wild,mouth+d,"crawl"):break
			w.event("cave_expedition_guardian",issued,{"cave":c.id,"mode":s.mode,"surface":w.xy(mouth),"species":species,"venue":"surface","reason":"native_entry_blocked"})
			return true
	# Narrow caves retain the proven surface encounter without changing UID.
	var preferred:Array=[Vector2i(4,0),Vector2i(-4,0),Vector2i(0,4),Vector2i(0,-4),Vector2i(3,1),Vector2i(-3,1),Vector2i(1,3),Vector2i(1,-3)]
	var surface_hero:Dictionary=hero.duplicate(false)
	surface_hero.erase("underground");surface_hero.erase("rt_position");surface_hero.cell=Caves.xy(mouth)
	for shift:Vector2i in preferred:
		var at:Vector2i=mouth+shift
		if not w.inside(at) or w.region_id(at)!=w.region_id(mouth) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
		var surface_foe:Dictionary=surface_hero.duplicate(false);surface_foe.cell=Caves.xy(at)
		if not w.Realtime.connected_pair(w,surface_hero,surface_foe):continue
		var uid:String=w.spawn(species,at,"MALE")
		if uid=="":continue
		s.guardian=uid;s.guardian_issued=true;s.boss_venue="surface";s.boss_arena_arrived=false
		var b:Dictionary=w.animals[uid]
		b.hunger=15;b.thirst=15;b.energy=95.0
		w.event("cave_expedition_guardian",uid,{"cave":c.id,"mode":s.mode,"surface":w.xy(at),"species":species,"venue":"surface"})
		return true
	return false

# A blocked first issuance is not a permanent absence of the guardian.
# Retry only on a real stationary cave visit, after its original cooldown.
# Once issued, the original UID remains authoritative even if it dies.
static func ensure_guardian(w,a:Dictionary,c:Dictionary)->bool:
	var s:Dictionary=c.get("expedition",{})
	var u:Dictionary=a.get("underground",{})
	if s.is_empty() or int(s.stage)<1 or s.get("guardian_issued",false) or s.get("guardian","")!="" or w.minute<int(s.get("boss_retry_at",0)):return false
	if not a.get("player_avatar",false) or not a.alive or a.hp<=0 or u.get("cave","")!=c.id or u.has("motion") or u.has("point_goal") or u.has("local_point") or w.biology_pending() or w.duel_of(a.uid)!="":return false
	if not guardian(w,c,a):
		s.boss_retry_at=w.minute+RETRY_MINUTES
		return false
	if s.get("boss_venue","surface")!="interior":plan_cave_boss_arena(w,c,a)
	return true

static func guardian_tera_type(w,c:Dictionary,b:Dictionary)->String:
	# Existing individual type is authoritative. Newly generated wild guardians
	# receive a stable cave-derived type, drawn only from real catalog shards.
	if b.has("tera_type"):return Special.tera_type(w,b)
	var available:Array=[]
	for kind in Special.TERA_TYPES:
		if Special.shard_type(w,str(kind)+"TERASHARD")==kind:available.append(kind)
	if available.is_empty():return Special.tera_type(w,b)
	return str(available[posmod(str(c.id).hash(),available.size())])

static func plan_cave_boss_arena(w,c:Dictionary,a:Dictionary)->String:
	# Explicit read-only admission for a *future* legal in-cave hostile fight.
	# No boss teleports, no underground group duels while partner's Combat
	# validator still rejects group+cave; the original surface route stays live.
	var s:Dictionary=c.get("expedition",{})
	if s.is_empty() or s.mode not in ["tera","dynamax","adventure"] or not a.has("underground") or a.underground.get("cave","")!=c.id:return ""
	var uid:String=str(s.get("guardian",""))
	if uid=="" or not w.animals.has(uid):return ""
	var old:Dictionary=s.get("boss_cave_arena",{})
	if not old.is_empty() and old.get("guardian","")==uid and old.get("branch","")==s.branch:return "ready"
	var anchor:Vector2i=Caves.pos(s.goals[mini(int(s.stage),s.goals.size()-1)])
	var allowed:Array=Caves.TERA_BOSS_ARENA_SCALES if s.mode=="tera" else Caves.BOSS_ARENA_SCALES
	var plan:Dictionary=Caves.boss_arena(w,c,w.animals[uid],a,anchor,allowed)
	if plan.is_empty():
		s.erase("boss_cave_arena")
		s.boss_cave_arena_failure="no_reachable_scaled_floor"
		w.event("cave_expedition_arena_rejected",uid,{"cave":c.id,"branch":s.branch,"reason":"no_reachable_scaled_floor"})
		return "no_reachable_scaled_floor"
	plan.branch=s.branch
	s.boss_cave_arena=plan
	s.boss_cave_arena_failure=""
	w.event("cave_expedition_arena_planned",uid,{"cave":c.id,"branch":s.branch,"site":plan.site.duplicate(),"player_site":plan.player_site.duplicate(),"scale":plan.scale,"steps":plan.route.size()-1})
	return "ready"

static func update_interior_guardian(w,c:Dictionary)->String:
	var s:Dictionary=c.get("expedition",{})
	if s.get("boss_venue","surface")!="interior":return "surface"
	var uid:String=str(s.get("guardian",""))
	if uid=="" or not w.animals.has(uid):return "unavailable"
	return Caves.update_expedition_guard(w,w.animals[uid],c)

static func interior_hostile_preflight(w,a:Dictionary,c:Dictionary)->Dictionary:
	# Read-only handoff to the owners of Combat/Group/SpecialBattle. It NEVER
	# issues a duel, mutates an actor, transforms the boss or settles rewards.
	var refused:Dictionary={"ok":false,"physical":false,"reason":"not_interior"}
	var s:Dictionary=c.get("expedition",{})
	if s.is_empty() or s.get("boss_venue","surface")!="interior" or s.get("boss_result","")!="" or not s.get("guardian_issued",false):return refused
	var uid:String=str(s.get("guardian",""))
	var arena:Dictionary=s.get("boss_cave_arena",{})
	if uid=="" or not w.animals.has(uid) or arena.is_empty() or arena.get("guardian","")!=uid or arena.get("cave","")!=c.id:return refused
	var b:Dictionary=w.animals[uid]
	refused.reason="party_not_present"
	if not a.get("player_avatar",false) or not a.alive or a.hp<=0 or not a.has("underground") or a.underground.get("cave","")!=c.id:return refused
	if not b.alive or b.hp<=0 or b.get("custody","wild")!="wild" or b.get("underground",{}).get("cave","")!=c.id:return refused
	refused.reason="not_at_stands"
	if not s.get("boss_arena_arrived",false) or Caves.pos(a.underground.cell)!=Caves.pos(arena.player_site) or Caves.pos(b.underground.cell)!=Caves.pos(arena.site):return refused
	refused.reason="actors_busy"
	if a.underground.has("motion") or b.underground.has("motion") or a.underground.has("point_goal") or b.underground.has("point_goal") or a.underground.has("local_point") or b.underground.has("local_point") or w.duel_of(a.uid)!="" or w.duel_of(uid)!="":return refused
	refused.reason="physiological_needs"
	if b.hunger>=25 or b.thirst>=35 or b.energy<15 or b.sleep_pressure>=65 or Caves.needs_exit(w,b):return refused
	refused.reason="physical_clearance"
	if not Caves.floor_clear(c,a,Vector2(Caves.pos(a.underground.cell))*32.0) or not Caves.floor_clear(c,b,Vector2(Caves.pos(b.underground.cell))*32.0) or not Caves.combat_visible(w,a,b):return refused
	refused.physical=true
	refused.guardian=uid;refused.cave=c.id;refused.player=a.uid;refused.site=arena.site.duplicate();refused.player_site=arena.player_site.duplicate()
	# Combat.valid currently rejects group+cave, so the actual owner must
	# publish its own explicit validator readiness before a real start.
	refused.reason="core_group_gate"
	if not w.Combat.get_script_constant_map().get("CAVE_HOSTILE_GROUP_READY",false):return refused
	refused.ok=true;refused.reason="ready"
	return refused

static func max_ground_route(w,a:Dictionary,b:Dictionary,c:Dictionary)->Array:
	# Native LocalReach predecessor BFS admits each actual edge with the same
	# creature-size swept Motor clearance used by real ordinary locomotion.
	# The probe is read-only; the live UID never receives an artificial cell.
	var origin:Vector2i=w.pos(b.cell)
	var edge:Callable=func(p:Vector2i,q:Vector2i)->bool:
		var probe:Dictionary=b.duplicate(false)
		probe.cell=w.xy(p);probe.erase("rt_position");probe.erase("rt_walk")
		return w.Entities.surface_passable(w,probe,q) and w.Motor.clear(w,probe,Vector2(p)*32.0,Vector2(q)*32.0)
	var prior:Dictionary=LocalReach.search(w,origin,MAX_GROUND_STEPS,{},false,{},null,edge)
	var mouth:Vector2i=Caves.pos(c.portals[0].surface)
	var player_surface:Dictionary=a.duplicate(false)
	player_surface.erase("underground");player_surface.erase("rt_position");player_surface.cell=w.xy(mouth)
	# Prefer sites within the original five-cell capture radius; do not
	# overwrite the engine's geometry just to satisfy that preference.
	for max_distance in [5,11]:
		for q:Vector2i in prior:
			if q==origin or w.distance(q,mouth)>max_distance or w.resource_at(q)!="":continue
			var probe:Dictionary=b.duplicate(false)
			probe.cell=w.xy(q);probe.erase("rt_position");probe.erase("rt_walk")
			if not w.Realtime.connected_pair(w,player_surface,probe) or Special.projected_scale(w,probe)<=1.0:continue
			return LocalReach.path_from(prior,origin,q).map(func(row):return w.xy(row))
	return []

static func prepare_max_ground(w,a:Dictionary,b:Dictionary,c:Dictionary)->String:
	var s:Dictionary=c.expedition
	if s.mode not in ["dynamax","adventure"]:return ""
	if Special.projected_scale(w,b)>1.0:
		s.erase("boss_ground_route");s.erase("boss_ground_failure")
		return ""
	var route:Array=s.get("boss_ground_route",[])
	if route.is_empty():
		if s.get("boss_ground_failure","")=="no_reachable_ground" and w.minute<int(s.get("boss_ground_retry_at",0)):return "no_reachable_ground"
		route=max_ground_route(w,a,b,c)
		if route.is_empty():
			s.boss_ground_failure="no_reachable_ground";s.boss_ground_retry_at=w.minute+RETRY_MINUTES
			w.event("cave_expedition_boss_ground_rejected",b.uid,{"cave":c.id,"reason":"no_reachable_ground"})
			return "no_reachable_ground"
		s.boss_ground_route=route.duplicate(true)
		w.event("cave_expedition_boss_ground_found",b.uid,{"cave":c.id,"route":route.duplicate(true),"destination":route.back()})
	if b.has("rt_walk"):return "moving"
	while not s.boss_ground_route.is_empty() and w.pos(b.cell)==Caves.pos(s.boss_ground_route[0]):s.boss_ground_route.pop_front()
	if s.boss_ground_route.is_empty():return "moving"
	var next:Vector2i=Caves.pos(s.boss_ground_route[0])
	if not w.Motor.queue_ground(w,b,next,"crawl"):
		s.erase("boss_ground_route");s.boss_ground_failure="route_blocked"
		w.event("cave_expedition_boss_ground_rejected",b.uid,{"cave":c.id,"reason":"route_blocked","at":b.cell.duplicate(),"next":w.xy(next)})
		return "route_blocked"
	return "moving"

static func legacy_surface_hint(w,a:Dictionary,c:Dictionary)->String:
	# A pre-venue save owns an already existing SURFACE boss UID. Never move
	# it on loading a cave or while inspecting a route. Only the original
	# surface challenge's prepare_max_ground may queue native paid steps.
	var s:Dictionary=c.get("expedition",{})
	if s.has("boss_venue") or not s.get("guardian_issued",false) or not s.get("rewarded",false) or s.get("boss_result","")!="" or not a.has("underground") or a.underground.get("cave","")!=c.id or Caves.pos(a.underground.cell)!=Caves.pos(c.portals[0].inside):return ""
	var uid:String=str(s.get("guardian",""))
	var b:Dictionary=w.animals.get(uid,{})
	if b.is_empty() or b.has("underground") or not b.alive or b.hp<=0 or b.get("custody","wild")!="wild":return ""
	if Special.projected_scale(w,b)>1.0:return "原旧档守卫仍在原地表位置；现有原生场地已可合法容纳"
	var route:Array=max_ground_route(w,a,b,c)
	if route.is_empty():return "旧档守卫保持原位置；目前无合法地表路径可走向巢穴，不会瞬移或重置"
	return "旧档守卫仍在原位置；出洞后将沿原生地面逐步接近巢穴，预计%d步（不传送）"%route.size()

static func challenge(w,a:Dictionary,c:Dictionary)->String:
	var s:Dictionary=c.get("expedition",{})
	if s.is_empty() or not s.get("rewarded",false) or s.get("boss_started",false) or s.get("boss_result","")!="" or w.minute<int(s.get("boss_retry_at",0)) or not a.get("player_avatar",false) or a.has("underground") or w.biology_pending():return ""
	if w.pos(a.cell)!=Caves.pos(c.portals[0].surface) or w.duel_of(a.uid)!="":return ""
	# Prior releases stored a one-way boolean without a session. Recover it
	# only as a retryable unproved attempt, never award a fabricated victory.
	var uid:String=str(s.get("guardian",""))
	if uid=="" or not w.animals.has(uid):return ""
	var b:Dictionary=w.animals[uid]
	if not b.alive or b.hp<=0 or b.has("underground") or b.get("custody","wild")!="wild" or w.duel_of(uid)!="":return ""
	var ground:String=prepare_max_ground(w,a,b,c)
	if ground=="moving":return "守卫正在沿真实地面移动至可扩张的战斗空地"
	if ground=="no_reachable_ground" or ground=="route_blocked":return "守卫暂无法抵达合规极巨战斗空地："+ground
	if not w.Realtime.connected_pair(w,a,b):return ""
	# An ordinary crawl is interruptible: stop its paid navigation at the
	# existing physical point when the player directly confronts this wild
	# guardian. No snap, no stamina refund, no simulated combat admission.
	if b.has("rt_walk"):w.Motor.cancel_walk(b)
	# This is the original surface hostile engagement owner. We neither
	# manufacture a fake cave duel nor bypass its skill/stamina validation.
	if not w.Realtime.Command.start_direct(w,a.uid,uid):return ""
	var session:String=w.duel_of(a.uid)
	if session=="":return ""
	s.boss_started=true;s.boss_session=session;s.boss_issued_at=w.minute
	s.boss_attempts=int(s.get("boss_attempts",0))+1
	w.event("cave_expedition_boss_started",a.uid,{"cave":c.id,"mode":s.mode,"guardian":uid,"session":session,"attempt":s.boss_attempts})
	if s.mode=="tera":
		var wanted:String=guardian_tera_type(w,c,b)
		var activated:Dictionary=Special.activate_wild(w,w.duels[session],b,"tera",wanted)
		if activated.get("ok",false):
			# Read the original live form back from the authoritative session.
			var actual:Dictionary=Special.state(w,b)
			if actual.get("kind","")=="tera" and actual.get("type","") in Special.TERA_TYPES:
				s.boss_tera_type=str(actual.type)
				w.event("cave_expedition_boss_tera",uid,{"cave":c.id,"session":session,"type":s.boss_tera_type})
				return "%s · 野生守卫已太晶化（%s），原生即时战斗开始"%[MODES[s.mode],s.boss_tera_type]
		w.event("cave_expedition_boss_form_rejected",uid,{"cave":c.id,"session":session,"reason":activated.get("reason","unverified")})
		return "%s · 守卫进入原生战斗，太晶化未成功"%MODES[s.mode]
	if s.mode in ["dynamax","adventure"]:
		# The original special owner makes its 3D swept-geometry admission. A
		# failed activation remains an ordinary real battle, not a virtual Max.
		var activated:Dictionary=Special.activate_wild(w,w.duels[session],b,"dynamax")
		var actual:Dictionary=Special.state(w,b)
		var scale:float=float(actual.get("scale",0.0))
		if activated.get("ok",false) and actual.get("kind","")=="dynamax" and scale in Special.SCALE_OPTIONS and is_equal_approx(float(b.get("dynamax_scale",1.0)),scale):
			s.boss_max_scale=scale;s.boss_max_failure=""
			w.event("cave_expedition_boss_max",uid,{"cave":c.id,"session":session,"scale":scale,"mode":s.mode})
			return "%s · 野生守卫真实极巨化 ×%.1f，原生战斗开始"%[MODES[s.mode],scale]
		var reason:String=str(activated.get("reason","unverified"))
		if activated.get("ok",false):reason="projection_mismatch"
		s.boss_max_scale=0.0;s.boss_max_failure=reason
		w.event("cave_expedition_boss_form_rejected",uid,{"cave":c.id,"session":session,"kind":"dynamax","reason":reason})
		return "%s · 守卫因%s无法极巨化，继续普通原生战斗"%[MODES[s.mode],reason]
	return "%s · 野生守卫拦截！已进入原生即时战斗"%MODES[s.mode]

static func claim_boss(w,a:Dictionary,c:Dictionary)->String:
	var s:Dictionary=c.get("expedition",{})
	if s.get("boss_result","") not in ["won","caught"] or s.get("boss_rewarded",false) or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="" or w.biology_pending():return ""
	if a.has("underground") or w.pos(a.cell).distance_to(Caves.pos(c.portals[0].surface))>2.0:return ""
	var owner:String=w.Trainer.PLAYER
	var bag=w.Trainer.bag(w,owner)
	if bag==null:return ""
	var output:Dictionary=BOSS_REWARDS[s.mode].duplicate()
	if s.mode=="tera":
		var actual_type:String=str(s.get("boss_tera_type",""))
		var shard:String=actual_type+"TERASHARD"
		if actual_type in Special.TERA_TYPES and Special.shard_type(w,shard)==actual_type:
			output={shard:2}
	for id in output:
		if not bag.can_add(str(id),int(output[id])):return "守卫已击败，背包容量不足，战利品留在原巢穴"
	for id in output:
		if not bag.add(str(id),int(output[id])):return "守卫战利品领取失败"
	w.trainers[owner].bag=bag.snapshot()
	s.boss_rewarded=true
	if s.mode=="adventure":
		# Historical cleared guardians remain actual owned/corpse UIDs. Only
		# this canonical cave record remembers each paid, finished encounter.
		var rounds:Array=s.get("adventure_rounds",[])
		if not rounds.any(func(row):return row.get("guardian","")==s.guardian):
			rounds.append({"guardian":s.guardian,"result":s.boss_result,"minute":w.minute})
			s.adventure_rounds=rounds
	w.event("cave_expedition_boss_reward",a.uid,{"cave":c.id,"mode":s.mode,"result":s.boss_result,"guardian":s.guardian,"items":output.duplicate(true)})
	return "%s · 首领%s，战利品已入背包"%[MODES[s.mode],"捕捉成功" if s.boss_result=="caught" else "战胜"]

static func settle(w,a:Dictionary,c:Dictionary)->String:
	var s:Dictionary=c.get("expedition",{})
	if s.is_empty():return ""
	if s.get("boss_result","")!="":return claim_boss(w,a,c)
	var session:String=str(s.get("boss_session",""))
	if session=="":
		# Backwards-compatible recovery for the historic one-way flag.
		if s.get("boss_started",false):s.boss_started=false
		return ""
	if w.duels.has(session):return ""
	var ended:Dictionary={};var captured:=false;var hit_proven:=false
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]
		if int(e.minute)<int(s.get("boss_issued_at",0)):break
		if e.kind=="group_conflict_ended" and e.data.get("session","")==session:ended=e
		if e.kind=="hit" and e.uid==s.guardian and e.data.get("attacker","")==a.uid and e.data.get("session","")==session and int(e.data.get("hp_after",-1))==0:hit_proven=true
		if e.kind=="trainer_ball_thrown" and e.uid==s.guardian and e.data.get("trainer","")==w.Trainer.PLAYER and e.data.get("caught",false):captured=true
	var b:Dictionary=w.animals.get(s.guardian,{})
	if not b.is_empty() and captured and w.Trainer.owned(b,w.Trainer.PLAYER):s.boss_result="caught"
	elif not b.is_empty() and not ended.is_empty() and ended.data.get("result","")=="knockout" and b.hp<=0 and a.hp>0 and hit_proven:s.boss_result="won"
	s.boss_started=false;s.boss_session=""
	if s.boss_result=="":
		s.boss_retry_at=w.minute+RETRY_MINUTES
		w.event("cave_expedition_boss_failed",a.uid,{"cave":c.id,"mode":s.mode,"session":session,"retry_at":s.boss_retry_at,"result":ended.get("data",{}).get("result","unverified")})
		return "%s · 战斗未获胜，稍后可重新挑战"%MODES[s.mode]
	w.event("cave_expedition_boss_settled",a.uid,{"cave":c.id,"mode":s.mode,"session":session,"result":s.boss_result,"guardian":s.guardian})
	var claimed:String=claim_boss(w,a,c)
	return claimed if claimed!="" else "%s · 胜利已记录，回巢穴入口领取战利品"%MODES[s.mode]

static func surface(w,a:Dictionary,c:Dictionary)->String:
	var outcome:String=settle(w,a,c)
	if outcome!="":return outcome
	return challenge(w,a,c)

static func reward_offer(w,c:Dictionary)->Dictionary:
	var s:Dictionary=c.expedition
	var output:Dictionary=REWARDS.get(s.mode,{}).duplicate()
	# The optional near-room route genuinely avoids the deepest node, giving
	# up exactly one non-key-item crystal/candy. No extra resource source.
	if s.get("branch","")=="short":
		var diminished:String="ROCKTERASHARD" if s.mode=="tera" else "DYNAMAXCANDY" if s.mode=="dynamax" else "DRAGONTERASHARD"
		output[diminished]=maxi(1,int(output[diminished])-1)
	if s.mode=="tera":
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		if bag!=null and bag.quantity("TERAORB")==0 and bag.quantity("TERAORBS")==0:output.TERAORB=1
	if s.mode=="dynamax":
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		var issued:bool=w.caves.values().any(func(row):return row.get("expedition",{}).get("band_granted",false))
		if bag!=null and bag.quantity("DYNAMAXBANDS")==0 and not issued:output.DYNAMAXBANDS=1
	return output

static func harvest(w,a:Dictionary,c:Dictionary)->String:
	var s:Dictionary=c.expedition
	if s.get("rewarded",false) or int(s.stage)!=s.goals.size() or Caves.pos(a.underground.cell)!=Caves.pos(s.goals.back()):return ""
	if a.energy<HARVEST_ENERGY:return "晶核提取需要至少%d点体力，休息后再试"%int(HARVEST_ENERGY)
	if w.biology_pending():return ""
	var owner:String=w.Trainer.PLAYER
	var bag=w.Trainer.bag(w,owner)
	if bag==null:return "需要训练家背包才能采集晶核"
	var output:=reward_offer(w,c)
	# Trainer.bag returns a detached native bag. Preflight and add on that
	# copy, then publish once. A failure never partially changes world stock.
	for id in output:
		if not bag.can_add(str(id),int(output[id])):return "背包已满，晶核仍留在洞穴中"
	for id in output:
		if not bag.add(str(id),int(output[id])):return "无法领取，晶核仍留在洞穴中"
	w.trainers[owner].bag=bag.snapshot()
	w.Profiles.Size.pay_energy(a,float(a.energy)-HARVEST_ENERGY)
	s.rewarded=true
	if output.has("DYNAMAXBANDS"):s.band_granted=true
	w.event("cave_expedition_reward",a.uid,{"cave":c.id,"mode":s.mode,"items":output.duplicate(),"energy":HARVEST_ENERGY,"cell":s.goals.back().duplicate()})
	return "%s · 采得晶核 %s，消耗%d体力"%[MODES[s.mode],JSON.stringify(output),int(HARVEST_ENERGY)]

static func reward_pending(c:Dictionary,a:Dictionary)->bool:
	var s:Dictionary=c.get("expedition",{})
	var u:Dictionary=a.get("underground",{})
	if s.is_empty() or u.get("cave","")!=c.id or not Caves.coord(u.get("cell")):return false
	var r:=relic_marker(c)
	if not r.is_empty() and Caves.pos(u.cell)==Caves.pos(r.cell):return true
	return int(s.stage)==s.goals.size() and not s.get("rewarded",false) and Caves.pos(u.cell)==Caves.pos(s.goals.back())

static func adventure_supplies(w,a:Dictionary,c:Dictionary,stage:int)->String:
	if c.expedition.mode!="adventure" or stage>=ADVENTURE_SUPPLIES.size() or (c.expedition.get("branch","")=="short" and stage==1):return ""
	var offer:Dictionary=ADVENTURE_SUPPLIES[stage]
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null:return "探险补给需要原训练家背包"
	for id in offer:
		if not bag.can_add(str(id),int(offer[id])):return "探险补给箱尚未领取：背包容量不足"
	for id in offer:
		if not bag.add(str(id),int(offer[id])):return "探险补给仍留在箱内"
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	w.event("cave_expedition_supply",a.uid,{"cave":c.id,"mode":"adventure","stage":stage+1,"items":offer.duplicate(true),"cell":c.expedition.goals[stage].duplicate()})
	return "原探险补给 %s"%JSON.stringify(offer)

static func tera_trace_sample(w,a:Dictionary,c:Dictionary,stage:int)->String:
	# The same native expedition.stage is the one-time provenance ledger.
	# Each real reached crystal exposes one finite geological sample; old
	# completed saves cannot claim it again, and a short branch forfeits one.
	var s:Dictionary=c.get("expedition",{})
	if s.get("mode","")!="tera" or stage!=int(s.get("stage",-1)) or stage<0 or stage>=s.get("goals",[]).size():return ""
	var u:Dictionary=a.get("underground",{})
	# RegionSession JSON restores integral cave coordinates as numeric arrays
	# whose element types need not match a freshly issued Vector2i/Array.
	# Compare actual native cells, never serialized Array identity/types.
	if not a.get("player_avatar",false) or u.get("cave","")!=c.id or not Caves.coord(u.get("cell",null)) or Caves.pos(u.cell)!=Caves.pos(s.goals[stage]) or u.has("motion") or u.has("point_goal") or u.has("local_point") or w.duel_of(a.uid)!="" or w.biology_pending():return ""
	var p:Vector2i=Caves.pos(u.cell)
	var risk:Dictionary=route_risk(c,[u.cell])
	var energy:float=TERA_TRACE_ENERGY+float(int(risk.unstable)*2+int(risk.water)*2)
	if float(a.energy)<energy:return "太晶地质采样需要至少%d点体力，当前晶体仍未领取"%int(energy)
	var mineral:String=w.SpecialFood.mineral_type(Caves.key(p),c.id)
	var element:String=str(VEIN_TYPES.get(mineral,""))
	var item:String=element+"TERASHARD"
	if element=="" or Special.shard_type(w,item)!=element:return "当前晶体没有合法原版碎块类型"
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null or not bag.can_add(item,1):return "太晶采样暂留原遗迹：训练家背包已满"
	if not bag.add(item,1):return "太晶采样未完成，原晶体仍在遗迹中"
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	w.Profiles.Size.pay_energy(a,float(a.energy)-energy)
	w.event("cave_tera_trace_sample",a.uid,{"cave":c.id,"cell":u.cell.duplicate(),"stage":stage+1,"material":mineral,"item":item,"quantity":1,"energy":energy,"unstable":risk.unstable,"flooded":risk.water})
	return "实地太晶地质采样：%s×1，消耗%d体力"%[item,int(energy)]

static func tera_party_brief(w,a:Dictionary,c:Dictionary)->String:
	# Read-only departure guidance from the existing party and bag. No hidden
	# party healing, spare orbs, fictitious currency or alternate equipment.
	if mode(c)!="tera" or not a.get("player_avatar",false):return ""
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null:return "太晶洞穴：缺少原训练家背包，暂不可完成晶核提取"
	var ids:Array=w.Trainer.team(w,w.Trainer.PLAYER)
	var ready:int=0
	for uid in ids:
		var ally:Dictionary=w.animals.get(uid,{})
		if not ally.is_empty() and ally.alive and ally.hp>0 and ally.energy>=15 and ally.status=="NONE":ready+=1
	var orb:bool=bag.quantity("TERAORB")>0 or bag.quantity("TERAORBS")>0
	var healing:int=bag.quantity("POTION")+bag.quantity("SUPERPOTION")+bag.quantity("HYPERPOTION")
	return "太晶出发检查：队伍适战%d/%d，恢复药剂%d，太晶珠%s；实际晶体采样消耗体力，属性培养仍需同属性碎块%d枚"%[ready,ids.size(),healing,"已持有" if orb else "尚未获得（原晶核可发现）",int(Special.SHARD_COST)]

static func geological_inclusion(w,c:Dictionary,p:Vector2i)->String:
	var mineral:String=w.SpecialFood.mineral_type(Caves.key(p),c.id)
	return Legacy.geological_inclusion(str(w.get_meta("region_id","local"))+"|"+c.id+"|"+Caves.key(p),mineral)

static func mine_tera_vein(w,a:Dictionary,c:Dictionary)->String:
	# This is the real mountain excavation mineral stock (24 units per paid
	# DIG), not a randomly respawning second ore resource. The SAME mineral
	# tile is also consumed by existing mineral-food actors. One collected
	# shard costs eight native units and six real avatar stamina.
	if c.get("kind","")!="mountain" or not c.get("mountain_expansion_v2",false) or not a.get("player_avatar",false) or not Caves.local_body(w,a,c) or w.duel_of(a.uid)!="" or w.biology_pending():return ""
	var u:Dictionary=a.underground
	if u.has("motion") or u.has("local_point") or u.has("point_goal"):return ""
	var p:Vector2i=Caves.pos(u.cell)
	if not Caves.fits(c,p,Caves.required_width(a)):return ""
	var key:String=Caves.key(p)
	var t:Dictionary=c.tiles.get(key,{})
	if not t.has("mineral") or int(t.mineral)<VEIN_UNITS:return ""
	var mineral:String=w.SpecialFood.mineral_type(key,c.id)
	# Intact geological inclusions share native mineral stock; no second ledger.
	var rare:String=geological_inclusion(w,c,p) if int(t.mineral)==Caves.ROCK_UNITS else ""
	var shard_type:String=str(VEIN_TYPES.get(mineral,""))
	var item:String=rare if rare!="" else shard_type+"TERASHARD"
	if rare=="" and (shard_type=="" or Special.shard_type(w,item)!=shard_type):return ""
	if rare!="" and not w.individual.catalog.has_record("items",rare):return ""
	var units:int=Caves.ROCK_UNITS if rare!="" else VEIN_UNITS
	var cost:float=10.0 if rare!="" else VEIN_ENERGY
	var is_fossil:bool=rare in Legacy.INCLUSIONS.limestone
	var label:String=("完整化石" if is_fossil else "稀有矿藏") if rare!="" else "太晶矿脉"
	if float(a.energy)<cost:return "%s开采需要至少%d点体力"%[label,int(cost)]
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null or not bag.can_add(item,1):return "%s尚未采集，训练家背包容量不足"%label
	if not bag.add(item,1):return "%s采集失败，原矿料未扣除"%label
	var before:int=int(t.mineral)
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	t.mineral=before-units
	c.mineral_consumed=int(c.get("mineral_consumed",0))+units
	w.Profiles.Size.pay_energy(a,float(a.energy)-cost)
	var receipt:Dictionary={"cave":c.id,"cell":Caves.xy(p),"mineral":mineral,"before":before,"after":int(t.mineral),"consumed":units,"energy":cost,"item":item}
	w.event(("cave_fossil_extracted" if is_fossil else "cave_inclusion_extracted") if rare!="" else "cave_tera_vein_mined",a.uid,receipt)
	if rare!="":
		w.event("treasure_extracted",a.uid,{"owner":w.Trainer.PLAYER,"resource":c.id+"|"+key,"item":item,"surface":c.portals[0].surface.duplicate(),"cave":c.id,"underground_cell":Caves.xy(p),"treasure_uid":str(w.get_meta("region_id","local"))+"|"+c.id+"|"+key})
		return "地层发现%s×1；完整矿料%d→0，消耗%d体力"%[Legacy.LABELS.get(item,item),before,int(cost)]+("。可在有电力的培育设备复原" if is_fossil else "")
	return "开采天然%s矿脉，获得%s×1；矿料%d→%d，消耗%d体力"%[mineral,item,before,int(t.mineral),int(cost)]


static func cave_workshop(w,a:Dictionary,c:Dictionary)->String:
	# Mountain caves have existing natural alcoves, not burrow rest rooms.
	# One actual alcove is the cooking location, no virtual camp.
	# No remote crafting, shadow camp item, separate inventory or UI action.
	if c.get("kind","")!="mountain" or mode(c) not in ["adventure","dynamax"] or not a.get("player_avatar",false) or not a.alive or a.hp<=0 or w.biology_pending() or w.duel_of(a.uid)!="":return ""
	var u:Dictionary=a.get("underground",{})
	if u.get("cave","")!=c.id or u.has("motion") or u.has("point_goal") or u.has("local_point"):return ""
	var here:Vector2i=Caves.pos(u.cell)
	if Caves.tile(c,here).get("room","")!="alcove" or not Caves.fits(c,here,Caves.required_width(a)):return ""
	var owner:String=w.Trainer.PLAYER
	var bag=w.Trainer.bag(w,owner)
	if bag==null:return ""
	# Only SpecialBattle.max_soup may consume a finished MAXSOUP now.
	# Never auto-drink it for the player on entering the cave: that would
	# destroy the carefully earned Gigantamax training ingredient.
	if bag.quantity("MAXMUSHROOMS")<SOUP_MUSHROOM_COST or bag.quantity("MAXSOUP")>0:return ""
	if float(a.energy)<SOUP_ENERGY_COST:return "熬制极巨汤需要%d点体力"%int(SOUP_ENERGY_COST)
	if not bag.can_add("MAXSOUP",1):return "背包已满，极巨菇菇尚未使用"
	if not bag.remove("MAXMUSHROOMS",SOUP_MUSHROOM_COST) or not bag.add("MAXSOUP",1):return "熬汤所需物品交易失败，材料保留"
	w.trainers[owner].bag=bag.snapshot()
	w.Profiles.Size.pay_energy(a,float(a.energy)-SOUP_ENERGY_COST)
	w.event("cave_max_soup_cooked",a.uid,{"cave":c.id,"cell":Caves.xy(here),"material":"MAXMUSHROOMS","amount":SOUP_MUSHROOM_COST,"item":"MAXSOUP","energy":SOUP_ENERGY_COST})
	return "岩龛熬成极巨汤（菇菇×%d，体力%d）；地表右键选中适用伙伴，可使用极巨汤培养"%[SOUP_MUSHROOM_COST,int(SOUP_ENERGY_COST)]

static func watt_exchange(w,a:Dictionary,c:Dictionary)->String:
	# Watts are original-bag units paid by real cave and battle receipts.
	# Trade only at the previously visited real first shrine, never remotely.
	var s:Dictionary=c.expedition
	if s.mode!="dynamax" or not s.get("rewarded",false) or s.get("boss_result","") not in ["won","caught"] or not s.get("boss_rewarded",false) or int(s.get("wishing_uses",0))>=WISHING_LIMIT:return ""
	var u:Dictionary=a.get("underground",{})
	if u.get("cave","")!=c.id or u.has("motion") or u.has("point_goal") or u.has("local_point") or Caves.pos(u.cell)!=Caves.pos(s.goals[0]):return ""
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null or bag.quantity("WISHINGPIECE")>0 or bag.quantity(WATT_ITEM)<WATT_PIECE_COST:return ""
	if not bag.can_add("WISHINGPIECE",1):return "背包已满，瓦特未兑换"
	if not bag.remove(WATT_ITEM,WATT_PIECE_COST) or not bag.add("WISHINGPIECE",1):return "兑换失败，原瓦特保留"
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	w.event("cave_watt_exchanged",a.uid,{"cave":c.id,"cell":u.cell.duplicate(),"paid":WATT_PIECE_COST,"currency":WATT_ITEM,"item":"WISHINGPIECE"})
	return "在原巢穴遗迹消耗%d瓦特兑换了真实许愿块，返回晶核深处即可投入"%WATT_PIECE_COST

static func ignite_wishing_piece(w,a:Dictionary,c:Dictionary)->String:
	# Original cave and guardian owner, after a PROVEN paid native win/catch.
	# It may create a new real wild UID, never repurpose the captured one.
	var s:Dictionary=c.expedition
	if s.mode!="dynamax" or not s.get("rewarded",false) or s.get("boss_result","") not in ["won","caught"] or not s.get("boss_rewarded",false) or s.get("boss_started",false) or int(s.get("wishing_uses",0))>=WISHING_LIMIT:return ""
	var u:Dictionary=a.get("underground",{})
	if u.get("cave","")!=c.id or u.has("motion") or u.has("point_goal") or u.has("local_point") or Caves.pos(u.cell)!=Caves.pos(s.goals.back()):return ""
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null or bag.quantity("WISHINGPIECE")<1:return ""
	if not bag.remove("WISHINGPIECE",1):return "许愿块暂时无法使用，原首领记录保持不变"
	var old:String=s.guardian;var old_issued:bool=s.guardian_issued
	var old_arena:Dictionary=s.get("boss_cave_arena",{}).duplicate(true)
	var old_failure:String=str(s.get("boss_cave_arena_failure",""))
	s.guardian="";s.guardian_issued=false
	s.erase("boss_cave_arena");s.erase("boss_cave_arena_failure")
	if not guardian(w,c,a):
		s.guardian=old;s.guardian_issued=old_issued
		if not old_arena.is_empty():s.boss_cave_arena=old_arena
		if old_failure!="":s.boss_cave_arena_failure=old_failure
		return "巢穴入口暂时没有合法野生守卫位置，许愿块保留"
	var next:String=s.guardian
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	var history:Array=s.get("wish_history",[])
	history.append({"guardian":old,"result":s.boss_result,"minute":w.minute})
	s.wish_history=history;s.wishing_uses=history.size()
	s.boss_result="";s.boss_rewarded=false;s.boss_started=false;s.boss_session=""
	s.boss_retry_at=0;s.boss_attempts=0;s.boss_issued_at=0
	for key in ["boss_tera_type","boss_max_scale","boss_max_failure","boss_ground_route","boss_ground_failure","boss_ground_retry_at"]:s.erase(key)
	w.event("cave_wishing_piece_used",a.uid,{"cave":c.id,"cell":u.cell.duplicate(),"item":"WISHINGPIECE","previous":old,"guardian":next,"used":int(s.wishing_uses)})
	return "许愿块已投入原晶核，第%d次唤醒了新野生首领；%s"%[int(s.wishing_uses),"首领已通过原洞口进入地下合法候选场地" if s.get("boss_venue","surface")=="interior" else "沿真实洞道返回入口迎战"]

static func continue_adventure(w,a:Dictionary,c:Dictionary)->String:
	# Native cave locomotion delivers the return waypoint. Hostile fights are
	# still owner-gated while Group.start's cave validator is locked. A newly
	# issued wild UID may enter the actual cave, without a shadow duel/teleport.
	var s:Dictionary=c.expedition
	if s.mode!="adventure" or not s.get("rewarded",false) or s.get("boss_result","") not in ["won","caught"] or not s.get("boss_rewarded",false):return ""
	var rounds:Array=s.get("adventure_rounds",[])
	if rounds.is_empty():
		# Convert a legitimately paid, earlier-version result once, preserving
		# the original guardian identity and avoiding a fresh reward.
		rounds.append({"guardian":s.guardian,"result":s.boss_result,"minute":w.minute})
		s.adventure_rounds=rounds
	if rounds.size()>=ADVENTURE_CHIEFS.size():return ""
	var target:Vector2i=Caves.pos(s.goals[mini(rounds.size(),s.goals.size()-1)])
	var underground:Dictionary=a.get("underground",{})
	if Caves.pos(underground.get("cell",[]))!=target or underground.has("motion") or underground.has("point_goal") or underground.has("local_point") or not Caves.fits(c,target,Caves.required_width(a)):return ""
	var previous_uid:String=s.guardian
	var previous_issued:bool=s.guardian_issued
	var previous_arena:Dictionary=s.get("boss_cave_arena",{}).duplicate(true)
	var previous_failure:String=str(s.get("boss_cave_arena_failure",""))
	s.guardian="";s.guardian_issued=false
	s.erase("boss_cave_arena");s.erase("boss_cave_arena_failure")
	if not guardian(w,c,a):
		s.guardian=previous_uid;s.guardian_issued=previous_issued
		if not previous_arena.is_empty():s.boss_cave_arena=previous_arena
		if previous_failure!="":s.boss_cave_arena_failure=previous_failure
		return "后续守卫尚未抵达合法地表，请留在遗迹等待"
	var fresh:String=s.guardian
	s.boss_result="";s.boss_rewarded=false;s.boss_started=false;s.boss_session=""
	s.boss_attempts=0;s.boss_retry_at=0;s.boss_issued_at=0
	for key in ["boss_max_scale","boss_max_failure","boss_ground_route","boss_ground_failure","boss_ground_retry_at"]:s.erase(key)
	w.event("cave_expedition_adventure_wave_ready",a.uid,{"cave":c.id,"wave":rounds.size()+1,"previous":previous_uid,"guardian":fresh,"cell":w.xy(target),"surface":c.portals[0].surface.duplicate()})
	if s.get("boss_venue","surface")!="interior":plan_cave_boss_arena(w,c,a)
	return "极巨大冒险 · 第%d轮守卫%s"%[rounds.size()+1,"已通过原洞口进入真实地下候选场地" if s.get("boss_venue","surface")=="interior" else "已在原洞口等待；沿洞道返回迎战"]

static func visit(w,a:Dictionary)->String:
	if not a.get("player_avatar",false) or not a.alive or a.hp<=0 or w.biology_pending() or w.duel_of(a.uid)!="":return ""
	var underground:Dictionary=a.get("underground",{})
	if underground.is_empty():return ""
	var c:Dictionary=w.caves.get(underground.get("cave",""),{})
	var first:bool=not c.has("expedition")
	if c.is_empty() or not ensure(c,w.minute):return ""
	if not c.expedition.has("relic"):
		c.expedition.relic=relic_plan(w,c)
	var recovered:=collect_relic(w,a,c)
	if recovered!="":return recovered
	if first:
		w.event("cave_expedition_discovered",a.uid,{"cave":c.id,"mode":c.expedition.mode,"cell":underground.cell.duplicate()})
		var briefing:String=tera_party_brief(w,a,c)
		return description(c,Caves.pos(underground.cell))+(" · "+briefing if briefing!="" else "")
	var s:Dictionary=c.expedition
	if s.mode=="tera" and int(s.stage)==0 and Caves.pos(underground.cell)==Caves.pos(c.portals[0].inside):return description(c,Caves.pos(underground.cell))+" · "+tera_party_brief(w,a,c)
	ensure_guardian(w,a,c)
	if s.get("boss_venue","surface")=="interior":update_interior_guardian(w,c)
	var old_hint:String=legacy_surface_hint(w,a,c)
	if old_hint!="":return old_hint
	var resumed:String=continue_adventure(w,a,c)
	if resumed!="":return resumed
	# Freshwater refill is an existing physical cave river/seep withdrawal.
	# This is not a free exploration cache or a second water inventory.
	var water:Dictionary=Caves.native_party_water(w,a,c)
	var water_notice:String="原生洞穴水源补给：%d位在场队员饮水（真实水量%d单位）"%[water.size(),water.values().reduce(func(total,n):return int(total)+int(n),0)] if not water.is_empty() else ""
	if int(s.stage)==s.goals.size():
		var exchanged:String=watt_exchange(w,a,c)
		if exchanged!="":return exchanged
		var ignited:String=ignite_wishing_piece(w,a,c)
		if ignited!="":return ignited
		var cooking:String=cave_workshop(w,a,c)
		if cooking!="":return cooking
		var mined:String=mine_tera_vein(w,a,c)
		if mined!="":return mined
		return harvest(w,a,c) if not s.get("rewarded",false) else ""
	var at:Vector2i=Caves.pos(underground.cell)
	var short_claim:bool=false
	var before_short_goals:Array=[]
	if int(s.stage)==0 and s.get("branch","")=="" and not s.get("short_branch",[]).is_empty() and at==Caves.pos(s.short_branch):
		# Visiting the real side alcove first is the choice itself. Skip one
		# deep chamber, debit fewer footsteps, retain the same cave and actor.
		# However, a full bag / low stamina must not commit an invalid
		# stage-zero "short" record or permanently forfeit the direct path.
		short_claim=true
		before_short_goals=s.goals.duplicate(true)
		s.branch="short"
		s.goals.erase(s.goals[0])
		s.goals.erase(s.short_branch)
		s.goals.push_front(s.short_branch.duplicate())
	if at!=goal(c):
		var cooked:String=cave_workshop(w,a,c)
		if cooked!="":return cooked
		var mined:String=mine_tera_vein(w,a,c)
		return mined if mined!="" else water_notice
	# No remote trigger: native body must actually occupy the reached floor,
	# with no pending motion, active combat or extra physical obstruction.
	if underground.has("motion") or underground.has("point_goal") or underground.has("local_point") or not Caves.fits(c,at,Caves.required_width(a)):
		if short_claim:s.branch="";s.goals=before_short_goals
		return ""
	var supply:String=adventure_supplies(w,a,c,int(s.stage))
	if supply.begins_with("探险补给"):
		if short_claim:s.branch="";s.goals=before_short_goals
		return supply
	var sample:String=tera_trace_sample(w,a,c,int(s.stage))
	if s.mode=="tera" and (sample=="" or not sample.begins_with("实地太晶地质采样")):
		if short_claim:s.branch="";s.goals=before_short_goals
		return sample
	if int(s.stage)==0 and s.get("branch","")=="":s.branch="direct"
	if short_claim:w.event("cave_expedition_branch",a.uid,{"cave":c.id,"branch":"short","cell":s.short_branch.duplicate(),"total":s.goals.size()})
	s.stage=int(s.stage)+1
	var complete:bool=int(s.stage)==s.goals.size()
	if complete:s.finished=w.minute
	if int(s.stage)==1:ensure_guardian(w,a,c)
	w.event("cave_expedition_complete" if complete else "cave_expedition_stage",a.uid,{"cave":c.id,"mode":s.mode,"stage":s.stage,"total":s.goals.size(),"cell":Caves.xy(at)})
	var collected:String=harvest(w,a,c) if complete else ""
	var result:String=collected if collected!="" else "%s · %s%s"%[MODES[s.mode],"洞穴探索完成，晶核仍在原地" if complete else "已抵达第%d处遗迹，共%d处"%[s.stage,s.goals.size()]," · "+supply if supply!="" else ""]
	return result+(" · "+sample if sample!="" else "")+(" · "+water_notice if water_notice!="" else "")

static func description(c:Dictionary,at:Vector2i)->String:
	var notice:=route_description(c,at)
	var r:Dictionary=c.get("expedition",{}).get("relic",{})
	if not r.is_empty() and not r.claimed:
		var sealed:bool=r.has("stand") and Caves.tile(c,Caves.pos(r.cell)).is_empty()
		var target:=Caves.pos(r.stand if sealed else r.cell)
		var d:=target-at
		if absi(d.x)+absi(d.y)<=6:
			var path:=Caves.path(c,at,target,32.0)
			if not path.is_empty() and path.size()<=9:
				if sealed:
					var wall:=Caves.pos(r.cell)-target
					var bearing:String="东" if wall.x>0 else "西" if wall.x<0 else "南" if wall.y>0 else "北"
					notice+=" · 岩壁发现古代凿痕（沿洞道约%d步，站在凿痕前向%s开采）"%[path.size()-1,bearing]
				else:notice+=" · 附近发现古代岩龛遗存（沿洞道约%d步）"%(path.size()-1)
	return notice

static func route_description(c:Dictionary,at:Vector2i)->String:
	var s:Dictionary=c.get("expedition",{})
	if s.is_empty():return ""
	var label_:String=MODES.get(s.get("mode",""),"")
	if s.get("rewarded",false) and s.get("boss_venue","surface")=="interior" and not s.get("boss_cave_arena",{}).is_empty() and s.get("boss_result","")=="":
		var arena:Dictionary=s.boss_cave_arena
		var target:Vector2i=Caves.pos(arena.player_site)
		return label_+(" · 原生地下守卫已抵达合法战斗区域" if s.get("boss_arena_arrived",false) else " · 原生地下守卫正在沿真实洞穴路径进入战斗区域")+"；候选训练家站位约%d格。地下敌对战斗仍需核心校验"%(absi(target.x-at.x)+absi(target.y-at.y))
	if s.get("mode","")=="adventure" and s.get("rewarded",false) and s.get("boss_result","") in ["won","caught"] and s.get("boss_rewarded",false) and s.get("adventure_rounds",[]).size()<ADVENTURE_CHIEFS.size():
		var next_idx:int=maxi(1,int(s.get("adventure_rounds",[]).size()))
		var target:Vector2i=Caves.pos(s.goals[mini(next_idx,s.goals.size()-1)])
		return "极巨大冒险 · 前往第%d处原遗迹继续挑战，约%d格"%[next_idx+1,absi(target.x-at.x)+absi(target.y-at.y)]
	if int(s.stage)>=s.goals.size():
		if s.get("mode","")=="dynamax" and s.get("boss_result","") in ["won","caught"] and s.get("boss_rewarded",false) and int(s.get("wishing_uses",0))<WISHING_LIMIT:
			return label_+" · 已结算原首领；第一处遗迹可用瓦特兑换许愿块，晶核深处投入唤醒下一只（有限次数）"
		return label_+(" · 已采集晶核，沿洞道返回出口" if s.get("rewarded",false) else " · 晶核待采集，返回最后一处晶体")
	var p:=goal(c);var d:Vector2i=p-at
	var direct:String=("东" if d.x>0 else "西" if d.x<0 else "")+("南" if d.y>0 else "北" if d.y<0 else "")
	var notice:String="%s · 洞内勘探 %d/%d · 下一处晶体踪迹在%s方约%d格"%[label_,s.stage,s.goals.size(),direct,absi(d.x)+absi(d.y)]
	if int(s.stage)==0 and s.get("branch","")=="" and not s.get("short_branch",[]).is_empty():
		var side:Vector2i=Caves.pos(s.short_branch)-at
		var bearing:String=("东" if side.x>0 else "西" if side.x<0 else "")+("南" if side.y>0 else "北" if side.y<0 else "")
		var main_path:Array=Caves.path(c,at,Caves.pos(s.goals[0]),32.0)
		var branch_path:Array=Caves.path(c,at,Caves.pos(s.short_branch),32.0)
		if not main_path.is_empty() and not branch_path.is_empty():
			var main_risk:Dictionary=route_risk(c,main_path)
			var branch_risk:Dictionary=route_risk(c,branch_path)
			var hazards:String="（易坍塌段%d/%d，积水段%d/%d）"%[main_risk.unstable,branch_risk.unstable,main_risk.water,branch_risk.water] if main_risk.unstable+branch_risk.unstable+main_risk.water+branch_risk.water>0 else ""
			notice+=" · %s方分岔：深入约%d步／近路约%d步%s；近路少一处补给及晶核收益"%[bearing,main_risk.steps,branch_risk.steps,hazards]
		else:notice+=" · %s方有备选道路，需实地确认通行；近路少一处补给及晶核收益"%bearing
	return notice
