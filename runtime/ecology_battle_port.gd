extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Read-only compatibility boundary for future battle clients.
## The live ecology owns all HP, PP, moves, turns, injury and identity.
## No external damage, healing or trainer engine is fabricated here.
const Model=preload("res://runtime/ecology/caterpie_world.gd")

static func actor(w,uid:String)->Dictionary:
	if w==null or not w.animals.has(uid): return {}
	var a:Dictionary=w.animals[uid]
	var result:Dictionary={"uid":uid,"species_id":a.species_id,"level":a.level,"alive":a.alive,"hp":a.hp,"health":Vitals.percent(a),"energy":float(a.energy),"stats":w.individual.stats(a).duplicate(true),"moves":a.moves.duplicate(true),"status":a.status,"wound":a.get("wound",0.0),"bleeding":a.get("bleeding",0.0),"infection_load":a.get("infection_load",0.0),"duel":w.duel_of(uid)}
	if w.realtime_combat_enabled:
		var stamina:Dictionary=w.Realtime.Stamina.state(a)
		result.battle_stamina={"value":float(stamina.value)/w.Realtime.Stamina.UNIT,"maximum":100.0,"cooldowns_seconds":{}}
		for move in stamina.cooldowns: result.battle_stamina.cooldowns_seconds[move]=float(stamina.cooldowns[move])/60.0
	return result

static func receipts(w,kind:String,after:int)->Dictionary:
	if w==null or kind not in ["hit","battle_action"] or after<0: return {"valid":false}
	var field:="hit_serial" if kind=="hit" else "battle_serial"
	var latest:int=int(w.totals.get(field,0))
	if after>latest: return {"valid":false,"latest":latest}
	var out:Array=[]
	var first:=latest+1
	for e in w.events:
		if e.kind!=kind: continue
		var serial:int=int(e.data.serial)
		first=mini(first,serial)
		if serial>after: out.append(e.duplicate(true))
	# The bounded model event ring is the only receipt history. Explicitly
	# disclose an expired cursor rather than reconstructing missing damage.
	return {"valid":true,"latest":latest,"first_available":first,"gap":after<first-1,"receipts":out}

static func request(view,at:Vector2i)->bool:
	if not is_instance_valid(view) or view.world==null or view.save_blocked: return false
	return view.request_spar(at)
