extends RefCounted
## Temporary native Mimic, adapted to the real-time ecology. A demonstrated
## compatible move is borrowed for this duel only. No permanent slot, mastery,
## IV/EV, identity, HP or second SP pool is created.
const BodySkill=preload("res://runtime/ecology/ecology_skill_body.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const CALLS=["COPYCAT","METRONOME","SLEEPTALK","MIRRORMOVE","ASSIST","NATUREPOWER"]
const EXCLUDED=["TACKLE","MIMIC","TRANSFORM","MINIMIZE","DIG","COPYCAT","METRONOME","SLEEPTALK","MIRRORMOVE","ASSIST","NATUREPOWER"]
static func once(p:Dictionary)->bool:return p.get("mode","") in CALLS
static func same(p:Dictionary,q:Dictionary)->bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(p)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(q)),"",true)
static func call_candidates(w,s:Dictionary,a:Dictionary,move:String)->Array:
	var out:Array=[]
	var slots:Array=a.moves.map(func(slot):return str(slot.id)) if move=="SLEEPTALK" else w.Realtime.Program.FORMS.keys()
	for k in slots:
		var row:Dictionary=w.individual.catalog.get_record("moves",k)
		if row.is_empty() or k in EXCLUDED or (move=="METRONOME" and "CannotMetronome" in row.get("flags",[])) or (move=="SLEEPTALK" and ("CannotSleepTalk" in row.get("flags",[]) or str(row.get("function_code","")).begins_with("TwoTurnAttack"))):continue
		var p:=native_recipe(w,k)
		if p.is_empty() or w.Realtime.Program.attack_power(w,p)<=0.0 or w.Realtime.Program.Registry.ACTION_RULES.has(k) or not usable(w,s,a,{"recipe":p}):continue
		if not w.Realtime.Stamina.available(a,k,0,p):continue
		out.append(p)
	out.sort_custom(func(x,y):return x.base<y.base)
	return out
static func call_offer(w,s:Dictionary,a:Dictionary,move:String,draw:bool)->Dictionary:
	if move=="SLEEPTALK" and a.status!="SLEEP":return {}
	if move in ["COPYCAT","MIRRORMOVE"]:
		for i in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[i];var d:Dictionary=e.data
			if e.kind!="battle_action" or d.get("session")!=s.id or not d.has("rt") or not d.has("resource") or move=="MIRRORMOVE" and e.uid!=w.Realtime.Group.opponent(s,a.uid):continue
			var p:Dictionary={"source":e.uid,"serial":int(d.serial),"recipe":native_recipe(w,str(d.move)),"mode":move}
			return p if not p.recipe.is_empty() and w.Realtime.Program.attack_power(w,p.recipe)>0.0 and usable(w,s,a,p) and not w.Realtime.Program.Registry.ACTION_RULES.has(p.recipe.base) else {}
		return {}
	if move=="ASSIST":
		var choices:Array=[]
		var id:String=a.get("trainer_id","")
		if id=="":return {}
		for uid in w.Trainer.team(w,id):
			if uid==a.uid:continue
			for slot in w.animals[uid].moves:
				var row:Dictionary=w.individual.catalog.get_record("moves",slot.id)
				if "CannotAssist" in row.get("flags",[]):continue
				var p:=native_recipe(w,slot.id)
				if p.is_empty() or w.Realtime.Program.attack_power(w,p)<=0.0 or not usable(w,s,a,{"recipe":p}) or w.Realtime.Program.Registry.ACTION_RULES.has(slot.id):continue
				choices.append({"source":uid,"serial":0,"recipe":p,"mode":move})
		return {} if choices.is_empty() else choices[w.rng.randi_range(0,choices.size()-1) if draw else 0]
	if move=="NATUREPOWER":
		var kind:String=w.Realtime.Program.EnvironmentSkill.active(s,"terrain").get("kind","")
		var k:String={"grass":"ENERGYBALL","electric":"THUNDERBOLT","psychic":"PSYCHIC","misty":"MOONBLAST"}.get(kind,"TRIATTACK")
		if kind=="" and w.environment_enabled and w.Entities.liquid_at(w,w.pos(a.cell)):k="HYDROPUMP"
		var p:=native_recipe(w,k)
		return {"source":a.uid,"serial":0,"recipe":p,"mode":move} if usable(w,s,a,{"recipe":p}) else {}
	var choices:=call_candidates(w,s,a,move)
	if choices.is_empty():return {}
	var index:int=w.rng.randi_range(0,choices.size()-1) if draw else 0
	return {"source":a.uid,"serial":0,"recipe":choices[index],"mode":move}
static func sleep_permitted(a:Dictionary,m:Dictionary,move:String)->bool:
	return a.status=="SLEEP" and (move in ["SNORE","SLEEPTALK"] or m.get("copied",{}).get("mode")=="SLEEPTALK" and m.copied.recipe.base==move)
static func consume(m:Dictionary)->void:
	if once(m.get("copied",{})) and m.get("attack",{}).has("copy_origin"):m.erase("copied")
static func native_recipe(w,move:String)->Dictionary:
	if move in EXCLUDED or not w.Realtime.Program.FORMS.has(move) or not w.individual.catalog.has_record("moves",move): return {}
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	var recipe:Dictionary={"base":move,"carrier":w.Realtime.Program.FORMS[move],"mix":{row.type:100}}
	return w.Realtime.Program.compile(recipe)
static func demonstrated(d:Dictionary)->bool:
	if d.has("copy_origin") or d.has("transform_origin") or not d.has("rt") or not d.has("resource"): return false
	return d.get("effect") in ["damage","speed","heal","combo","debuff","area_multi","defense","status"]
static func usable(w,s:Dictionary,a:Dictionary,p:Dictionary)->bool:
	var recipe:Dictionary=p.get("recipe",{})
	if recipe.is_empty() or not w.Realtime.Program.same_recipe(recipe,native_recipe(w,str(recipe.get("base","")))): return false
	if not w.Realtime.Program.venue_permits(s,recipe.base): return false
	if w.Realtime.Program.melee(recipe.base) and not BodySkill.permits(a,recipe.base): return false
	if w.Realtime.Program.recovery(recipe.base) and not w.Realtime.Recovery.permits(a,recipe.base): return false
	return true
static func offer(w,s:Dictionary,a:Dictionary,move:String="MIMIC",draw:bool=false)->Dictionary:
	if s.get("group",false) or s.has("predator") or s.has("defender") or s.has("bird_conflict") or s.rt.motors[a.uid].has("copied"): return {}
	if move in CALLS:return call_offer(w,s,a,move,draw)
	var other:String=w.Realtime.Group.opponent(s,a.uid)
	if not w.Realtime.Cognition.visible(w,a,w.animals[other]): return {}
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]; var d:Dictionary=e.data
		if e.kind!="battle_action" or e.uid!=other or d.get("session")!=s.id or d.get("target")!=a.uid or not d.has("rt") or not d.has("resource"): continue
		# Only the latest actual technique can be mimicked; never search back
		# past a newer, unsupported or itself copied move.
		if not demonstrated(d): return {}
		var p:Dictionary={"source":other,"serial":int(d.serial),"recipe":native_recipe(w,str(d.move))}
		return p if usable(w,s,a,p) else {}
	return {}
static func apply(w,s:Dictionary,a:Dictionary,m:Dictionary)->Dictionary:
	var p:Dictionary=m.attack.get("copy_offer",{}).duplicate(true)
	var move:String=m.attack.program.base
	if p.is_empty() or m.has("copied") or not Stamina.valid_cost(m.attack,move) or not usable(w,s,a,p): return {}
	if move=="SLEEPTALK" and a.status!="SLEEP":return {}
	if move=="MIMIC" and not w.Realtime.Cognition.visible(w,a,w.animals[p.source]): return {}
	p.attack=int(m.attack.id); p.tick=int(s.rt.ticks)
	m.copied=p.duplicate(true)
	return p
static func valid(w,p:Variant)->bool:
	if not p is Dictionary or p.size()!=5+int(p.has("mode")) or p.has("mode") and not once(p) or not p.get("source") is String or p.source.is_empty() or not p.get("recipe") is Dictionary: return false
	for k in ["serial","attack","tick"]:
		if not Stamina.integer(p.get(k)) or p[k]<(0 if k=="serial" and p.get("mode") in ["METRONOME","SLEEPTALK","NATUREPOWER","ASSIST"] else 1): return false
	return p.attack<=6 and p.tick<=1500 and (p.serial==0 if p.get("mode") in ["METRONOME","SLEEPTALK","NATUREPOWER","ASSIST"] else p.serial>0) and not p.recipe.is_empty() and w.Realtime.Program.same_recipe(p.recipe,native_recipe(w,str(p.recipe.get("base",""))))
static func valid_history(w,duels:Dictionary,events:Array,actors:Dictionary)->bool:
	var grants:Dictionary={}; var demonstrations:Dictionary={}; var releases:Dictionary={}; var floor_serial:=0
	for e in events:
		if e.kind=="battle_action": floor_serial=int(e.data.serial); break
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="rt_move_released" and d.has("copy_origin"):
			var key:String=d.session+"|"+e.uid; var grant:Dictionary=grants.get(key,{})
			# A completed duel can outlive its grant in the bounded event ring.
			# Live duels still require the actual grant; retained uses must agree.
			if grant.is_empty():
				var historical:Variant=d.copy_origin
				if duels.has(d.session) or floor_serial==0 or not valid(w,historical) or historical.serial>=floor_serial: return false
				grant=historical
			if grant.is_empty() or not same(grant,d.copy_origin) or d.attack<=grant.attack or d.tick<grant.tick or not w.Realtime.Program.same_recipe(d.get("program",{}),grant.recipe): return false
			releases[d.session+":"+str(int(d.attack))]=grant
		if e.kind!="battle_action": continue
		var key:String=str(d.get("session",""))+"|"+e.uid
		if d.get("rt",{}).has("copy"):
			var p:Variant=d.rt.copy
			if d.move!=p.get("mode","MIMIC") or d.effect!="copy" or not valid(w,p) or p.tick!=d.rt.tick or p.attack!=d.rt.attack or p.serial>=d.serial or grants.has(key): return false
			if p.get("mode") in ["METRONOME","SLEEPTALK","NATUREPOWER","ASSIST"]:
				if p.serial!=0 or (p.source!=e.uid if p.get("mode")!="ASSIST" else not actors.has(p.source) or p.source==e.uid or actors[p.source].get("trainer_id","")!=actors[e.uid].get("trainer_id","") or actors[e.uid].get("trainer_id","")=="" or not actors[p.source].moves.any(func(slot):return slot.id==p.recipe.base)) or p.get("mode")=="SLEEPTALK" and not actors[e.uid].moves.any(func(slot):return slot.id==p.recipe.base):return false
				var row:Dictionary=w.individual.catalog.get_record("moves",p.recipe.base)
				if p.get("mode")=="METRONOME" and "CannotMetronome" in row.get("flags",[]):return false
			elif p.serial>=floor_serial:
				var prior:Dictionary=demonstrations.get(int(p.serial),{})
				if prior.is_empty() or prior.uid!=p.source or (not once(p) and (p.source!=d.target or prior.data.target!=e.uid)) or prior.data.session!=d.session or prior.data.move!=p.recipe.base: return false
			grants[key]=p
		if d.has("copy_origin"):
			var p:Variant=d.copy_origin
			if not valid(w,p) or d.get("program")!=p.recipe or d.rt.attack<=p.attack or d.rt.tick<p.tick: return false
			if grants.has(key) and not same(grants[key],p): return false
			if not grants.has(key) and p.serial>=floor_serial: return false
			var released:Dictionary=releases.get(d.session+":"+str(int(d.rt.attack)),{})
			if grants.has(key) and not same(released,p): return false
			if not released.is_empty() and not same(released,p): return false
			if once(p):grants.erase(key)
		elif demonstrated(d) or d.has("rt") and d.has("resource"): demonstrations[int(d.serial)]=e
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var p:Dictionary=m.get("copied",{})
			if not same(p,grants.get(s.id+"|"+uid,{})): return false
			if not p.is_empty() and (p.source not in s.ids and p.get("mode")!="ASSIST" or p.source==uid and not once(p) or not usable(w,s,actors[uid],p)): return false
			if m.attack.has("copy_origin") and (p.is_empty() or p!=m.attack.copy_origin or m.attack.program!=p.recipe): return false
			if m.attack.has("copy_offer"):
				var offer:Dictionary=m.attack.copy_offer
				var prior:Dictionary=demonstrations.get(int(offer.get("serial",0)),{})
				if m.attack.get("program",{}).get("base")!=offer.get("mode","MIMIC") or offer.size()!=3+int(once(offer)) or not usable(w,s,actors[uid],offer):return false
				if offer.get("mode") in ["METRONOME","SLEEPTALK","NATUREPOWER","ASSIST"]:
					if offer.serial!=0 or (offer.source!=uid if offer.get("mode")!="ASSIST" else not actors.has(offer.source) or actors[offer.source].get("trainer_id","")!=actors[uid].get("trainer_id","") or not actors[offer.source].moves.any(func(slot):return slot.id==offer.recipe.base)):return false
				elif prior.is_empty() or prior.uid!=offer.get("source") or not once(offer) and prior.data.target!=uid or prior.data.session!=s.id or prior.data.move!=offer.get("recipe",{}).get("base"):return false
	return true
