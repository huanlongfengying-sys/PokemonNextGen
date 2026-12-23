extends RefCounted
## Showdown move multihit semantics, adapted to independent real swept
## strikes with a single paid budget. Fixed counts are initial design limits.
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const BodySkill=preload("res://runtime/ecology/ecology_skill_body.gd")
const COUNTS=preload("res://runtime/ecology/ecology_skill_registry.gd").COMBOS
const INTERVAL=18
const RAMP=["ROLLOUT"]
const RAMPAGE=["OUTRAGE","THRASH","PETALDANCE"]
static func repeated(move:String)->bool:return move in RAMP or move in RAMPAGE or move=="UPROAR"
static func count(move:String)->int:
	var value:Variant=COUNTS.get(move,0)
	return int(value[1]) if value is Array else int(value)
static func variable(move:String)->bool:
	return COUNTS.get(move,0) is Array
static func choose(w,a:Dictionary,move:String)->int:
	if not variable(move):return count(move)
	if move in RAMPAGE:return w.rng.randi_range(2,3)
	if w.Realtime.TransformSkill.ability(a,w)=="SKILLLINK":return count(move)
	var r:int=w.rng.randi_range(1,20)
	return 2 if r<=7 else 3 if r<=14 else 4 if r<=17 else 5
static func valid_count(move:String,n:Variant)->bool:
	return Stamina.integer(n) and (int(n)>=2 and int(n)<=count(move) if variable(move) else int(n)==count(move))
static func ranged(move:String)->bool:
	return count(move)>0 and not BodySkill.PARTS.has(move)
static func interval(move:String)->int:
	return 60 if ranged(move) or repeated(move) else INTERVAL
static func actual(move:String,p:Dictionary)->int:
	return int(p.get("combo_count",count(move)))
static func display_motor(m:Dictionary)->Dictionary:
	var move:String=m.get("attack",{}).get("program",{}).get("base","")
	if not ranged(move) and not repeated(move):return m
	var sampled:=m.duplicate(false)
	sampled.age=local_age(int(m.age),move)
	if seen(m.attack.combo_hits,index(int(m.age),move)):sampled.age=0
	return sampled
static func index(age:int,move:String="")->int:
	return floori(float(maxi(0,age-1))/interval(move))
static func local_age(age:int,move:String="")->int:
	return (maxi(0,age-1)%interval(move))+1
static func share(move:String,i:int,n:int=-1)->int:
	if n<0:n=count(move)
	if n<=0 or i<0 or i>=n: return 0
	return floori(float(100*(i+1))/n)-floori(float(100*i)/n)
static func budget(move:String,i:int,n:int=-1)->int:
	if n<0:n=count(move)
	if n<=0 or i<0 or i>=n: return 0
	return floori(float(Stamina.cost(move)*(i+1))/n)-floori(float(Stamina.cost(move)*i)/n)
static func strike(move:String,i:int,n:int=-1)->Dictionary:
	if n<0:n=count(move)
	return {"index":i,"count":n,"share":share(move,i,n),"budget":budget(move,i,n)}
static func valid_strike(move:String,p:Variant)->bool:
	if not p is Dictionary or not valid_count(move,p.get("count")) or not Stamina.integer(p.get("index")) or p.index<0 or p.index>=p.count: return false
	var expected:=strike(move,int(p.index),int(p.count))
	if p.size()!=expected.size(): return false
	for k in expected:
		if not Stamina.integer(p.get(k)) or int(p[k])!=int(expected[k]): return false
	return true
static func seen(rows:Array,i:int)->bool:
	return rows.any(func(r):return int(r.index)==i)
static func total(rows:Array)->int:
	var result:=0
	for r in rows: result+=int(r.amount)
	return result
static func same_rows(a:Array,b:Array)->bool:
	if a.size()!=b.size(): return false
	for i in range(a.size()):
		for k in ["index","serial","amount"]:
			if a[i].get(k)!=b[i].get(k): return false
	return true
static func valid_rows(move:String,rows:Variant,n:int=-1)->bool:
	if n<0:n=count(move)
	if not valid_count(move,n) or n<=0 or not rows is Array or rows.size()>n: return false
	var previous_index:=-1; var previous_serial:=0
	for r in rows:
		if not r is Dictionary or r.size()!=3: return false
		for k in ["index","serial","amount"]:
			if not Stamina.integer(r.get(k)): return false
		if r.index<=previous_index or r.index>=n or r.serial<=previous_serial or r.amount<1: return false
		previous_index=int(r.index); previous_serial=int(r.serial)
	return true
static func matches(row:Dictionary,e:Dictionary,uid:String,target:String,id:String,attack:int,move:String)->bool:
	var d:Dictionary=e.data
	return e.kind=="hit" and e.uid==target and d.get("attacker")==uid and d.get("session")==id and d.get("move")==move and d.get("serial")==row.serial and d.get("amount")==row.amount and d.get("rt",{}).get("attack")==attack and valid_strike(move,d.rt.get("combo_strike")) and d.rt.combo_strike.index==row.index
static func actual_rows(events:Array,rows:Array,uid:String,target:String,id:String,attack:int,move:String)->bool:
	if not valid_rows(move,rows): return false
	for r in rows:
		if not events.any(func(e):return matches(r,e,uid,target,id,attack,move)): return false
	return true
static func valid_history(duels:Dictionary,events:Array)->bool:
	var paid:Dictionary={}; var actual:Dictionary={}; var closed:Dictionary={}
	var hit_floor:int=0
	for e in events:
		if e.kind=="hit": hit_floor=int(e.data.serial); break
	for e in events:
		var d:Dictionary=e.data
		var move:String=d.get("move","")
		if count(move)==0: continue
		if e.kind=="rt_move_released":
			var key:String=d.session+":"+str(int(d.attack))
			if paid.has(key) or not valid_count(move,d.get("combo_count")): return false
			paid[key]=e
		elif e.kind=="hit":
			var key:String=d.session+":"+str(int(d.rt.attack))
			if closed.has(key) or not valid_strike(move,d.rt.get("combo_strike")): return false
			if paid.has(key) and (paid[key].uid!=d.attacker or paid[key].data.move!=move or d.rt.combo_strike.count!=paid[key].data.combo_count or int(d.rt.tick)<int(paid[key].data.tick)): return false
			var list:Array=actual.get(key,[])
			if seen(list,int(d.rt.combo_strike.index)): return false
			list.append({"index":int(d.rt.combo_strike.index),"serial":int(d.serial),"amount":int(d.amount)})
			actual[key]=list
		elif e.kind=="battle_action":
			var key:String=d.session+":"+str(int(d.rt.attack))
			var n:int=int(d.rt.get("combo_count",count(move)))
			if not valid_count(move,n) or closed.has(key) or not valid_rows(move,d.rt.get("combo_hits"),n): return false
			if paid.has(key) and n!=paid[key].data.combo_count:return false
			var rows:Array=d.rt.combo_hits
			if not same_rows(rows.filter(func(r):return int(r.serial)>=hit_floor),actual.get(key,[])): return false
			if total(rows)!=d.get("combo_damage") or (d.effect=="combo")!=not rows.is_empty(): return false
			if paid.has(key) and (paid[key].uid!=e.uid or paid[key].data.move!=move): return false
			closed[key]=true
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var p:Dictionary=m.attack
			var move:String=p.get("program",{}).get("base","")
			if count(move)==0: continue
			var key:String=s.id+":"+str(int(p.id)); var target:String=s.ids[1] if uid==s.ids[0] else s.ids[0]
			if closed.has(key) or not paid.has(key) or paid[key].uid!=uid or int(p.get("combo_count",count(move)))!=paid[key].data.combo_count or not valid_rows(move,p.get("combo_hits"),int(paid[key].data.combo_count)) or not same_rows(p.get("combo_hits",[]),actual.get(key,[])) or not actual_rows(events,p.combo_hits,uid,target,s.id,int(p.id),move): return false
			for r in p.combo_hits:
				if r.index>index(int(m.age),move): return false
	return true
