extends RefCounted
## Temporary native Mimic, adapted to the real-time ecology. A demonstrated
## compatible move is borrowed for this duel only. No permanent slot, mastery,
## IV/EV, identity, HP or second SP pool is created.
const BodySkill=preload("res://runtime/ecology/ecology_skill_body.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const EXCLUDED=["TACKLE","MIMIC","TRANSFORM","MINIMIZE","DIG"]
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
static func offer(w,s:Dictionary,a:Dictionary)->Dictionary:
	if s.get("group",false) or s.has("predator") or s.has("defender") or s.has("bird_conflict") or s.rt.motors[a.uid].has("copied"): return {}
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
	if p.is_empty() or m.has("copied") or not Stamina.valid_cost(m.attack,"MIMIC") or not usable(w,s,a,p): return {}
	if not w.Realtime.Cognition.visible(w,a,w.animals[p.source]): return {}
	p.attack=int(m.attack.id); p.tick=int(s.rt.ticks)
	m.copied=p.duplicate(true)
	return p
static func valid(w,p:Variant)->bool:
	if not p is Dictionary or p.size()!=5 or not p.get("source") is String or p.source.is_empty() or not p.get("recipe") is Dictionary: return false
	for k in ["serial","attack","tick"]:
		if not Stamina.integer(p.get(k)) or p[k]<1: return false
	return p.attack<=6 and p.tick<=1500 and not p.recipe.is_empty() and w.Realtime.Program.same_recipe(p.recipe,native_recipe(w,str(p.recipe.get("base",""))))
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
			if grant.is_empty() or grant!=d.copy_origin or d.attack<=grant.attack or d.tick<grant.tick or d.get("program")!=grant.recipe: return false
			releases[d.session+":"+str(int(d.attack))]=grant
		if e.kind!="battle_action": continue
		var key:String=str(d.get("session",""))+"|"+e.uid
		if d.get("rt",{}).has("copy"):
			var p:Variant=d.rt.copy
			if d.move!="MIMIC" or d.effect!="copy" or not valid(w,p) or p.source!=d.target or p.tick!=d.rt.tick or p.attack!=d.rt.attack or p.serial>=d.serial or grants.has(key): return false
			if p.serial>=floor_serial:
				var prior:Dictionary=demonstrations.get(int(p.serial),{})
				if prior.is_empty() or prior.uid!=p.source or prior.data.target!=e.uid or prior.data.session!=d.session or prior.data.move!=p.recipe.base: return false
			grants[key]=p
		if d.has("copy_origin"):
			var p:Variant=d.copy_origin
			if not valid(w,p) or d.get("program")!=p.recipe or d.rt.attack<=p.attack or d.rt.tick<p.tick: return false
			if grants.has(key) and grants[key]!=p: return false
			if not grants.has(key) and p.serial>=floor_serial: return false
			var released:Dictionary=releases.get(d.session+":"+str(int(d.rt.attack)),{})
			if grants.has(key) and released!=p: return false
			if not released.is_empty() and released!=p: return false
		elif demonstrated(d): demonstrations[int(d.serial)]=e
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var p:Dictionary=m.get("copied",{})
			if p!=grants.get(s.id+"|"+uid,{}): return false
			if not p.is_empty() and (p.source not in s.ids or p.source==uid or not usable(w,s,actors[uid],p)): return false
			if m.attack.has("copy_origin") and (p.is_empty() or p!=m.attack.copy_origin or m.attack.program!=p.recipe): return false
			if m.attack.has("copy_offer"):
				var offer:Dictionary=m.attack.copy_offer
				var prior:Dictionary=demonstrations.get(int(offer.get("serial",0)),{})
				if m.attack.get("program",{}).get("base")!="MIMIC" or offer.size()!=3 or prior.is_empty() or prior.uid!=offer.get("source") or prior.data.target!=uid or prior.data.session!=s.id or prior.data.move!=offer.get("recipe",{}).get("base") or not usable(w,s,actors[uid],offer): return false
	return true
