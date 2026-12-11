extends RefCounted
## Adapted from Showdown Counter: only a prior physical hit is eligible.
## The ecological adapter still needs an actual local body sweep.
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const WINDOW=180
const RULES={"COUNTER":0,"MIRRORCOAT":1,"METALBURST":-1}
static func multiplier(move:String)->float:return 1.5 if move=="METALBURST" else 2.0
static func category_allowed(w,move:String,prior:String)->bool:
	return w.individual.catalog.has_record("moves",prior) and (RULES[move]==-1 or int(w.individual.catalog.get_record("moves",prior).category)==RULES[move])
static func offer(w,s:Dictionary,a:Dictionary,move:String="COUNTER")->Dictionary:
	if not RULES.has(move):return {}
	var used:Dictionary={}
	for e in w.events:
		if e.kind=="rt_move_released" and e.uid==a.uid and e.data.get("session")==s.id and e.data.has("counter"): used[int(e.data.counter.serial)]=true
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]; var d:Dictionary=e.data
		if e.kind!="hit" or e.uid!=a.uid or d.get("session")!=s.id or not d.has("rt") or d.get("amount",0)<=0 or used.has(int(d.serial)) or d.attacker not in s.ids: continue
		var age:int=int(s.rt.ticks)-int(d.rt.tick)
		if age<0 or age>WINDOW or not category_allowed(w,move,d.move): continue
		return {"serial":int(d.serial),"attack":int(d.rt.attack),"tick":int(d.rt.tick),"amount":int(d.amount),"source":d.attacker,"move":d.move}
	return {}
static func valid_claim(p:Variant,tick:int)->bool:
	if not p is Dictionary or p.size()!=6 or not p.get("source") is String or not p.get("move") is String: return false
	for k in ["serial","attack","tick","amount"]:
		if not Stamina.integer(p.get(k)) or p[k]<1: return false
	return p.attack<=6 and p.tick<=tick and tick-p.tick<=WINDOW and p.amount<=100000
static func matches(p:Dictionary,e:Dictionary,uid:String,id:String)->bool:
	var d:Dictionary=e.data
	return e.kind=="hit" and e.uid==uid and d.get("session")==id and d.get("serial")==p.serial and d.get("attacker")==p.source and d.get("amount")==p.amount and d.get("move")==p.move and d.get("rt",{}).get("attack")==p.attack and d.rt.tick==p.tick
static func damage(w,a:Dictionary,b:Dictionary,recipe:Dictionary,p:Dictionary)->int:
	var factor:=0.0
	for t in recipe.mix: factor+=float(recipe.mix[t])/100.0*w.Combat.effectiveness(w,a,b,t)
	return floori(float(p.amount)*multiplier(recipe.base)*minf(1.0,factor))
static func valid_history(w,duels:Dictionary,events:Array)->bool:
	var hits:Dictionary={}; var releases:Dictionary={}; var used:Dictionary={}
	var first_hit:=0
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="hit":
			if first_hit==0: first_hit=int(d.serial)
			hits[int(d.serial)]=e
		if e.kind=="rt_move_released" and RULES.has(d.get("move")):
			var p:Variant=d.get("counter")
			if not valid_claim(p,int(d.tick)) or p.source==e.uid: return false
			if not category_allowed(w,d.move,p.move): return false
			if int(p.serial)>=first_hit and (not hits.has(int(p.serial)) or not matches(p,hits[int(p.serial)],e.uid,d.session)): return false
			var key:String=d.session+":"+e.uid+":"+str(int(p.serial))
			if used.has(key): return false
			used[key]=true; releases[d.session+":"+str(int(d.attack))]=p
		if RULES.has(d.get("move")) and d.has("rt") and e.kind in ["hit","battle_action"]:
			var p:Variant=d.rt.get("counter")
			if not p is Dictionary or not valid_claim(p,maxi(int(p.get("tick",0)),int(d.rt.tick)-(60 if RULES[d.move]!=0 else 12))) or p.tick>d.rt.tick or not category_allowed(w,d.move,p.move): return false
			var k:String=d.session+":"+str(int(d.rt.attack))
			if releases.has(k) and releases[k]!=p: return false
			var source_uid:String=d.attacker if e.kind=="hit" else e.uid
			if int(p.serial)>=first_hit and (not hits.has(int(p.serial)) or not matches(p,hits[int(p.serial)],source_uid,d.session)): return false
			if e.kind=="hit" and d.amount>multiplier(d.move)*p.amount: return false
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var a:Dictionary=s.rt.motors[uid].attack
			if not RULES.has(a.get("program",{}).get("base")): continue
			var key:String=s.id+":"+str(int(a.id))
			if not valid_claim(a.get("counter"),int(a.start)) or releases.get(key,{})!=a.counter: return false
	return true
