extends RefCounted
# Bounded individual memory from paid terminal actions. Not a second battle
# ledger: no rewards, damage, resource or skill permission are owned here.
const LIMIT:=24
const STYLES=["close","ranged","compound","support"]
static var signatures:Dictionary={}
static func signature(p:Dictionary)->String:
	var raw:=JSON.stringify(p,"",true)
	if not signatures.has(raw):
		if signatures.size()>=256:signatures.clear()
		signatures[raw]=JSON.stringify(JSON.parse_string(raw),"",true).sha256_text()
	return signatures[raw]
static func key(p:Dictionary,target:String)->String:
	return (signature(p)+"|"+target).sha256_text()
static func style(p:Dictionary)->String:
	if p.get("carrier")=="compound" or p.get("mix",{}).size()>1 or p.has("split"):return "compound"
	if p.get("carrier","body_contact") in ["body_contact","part_contact"]:return "close"
	if p.get("carrier") in ["line","ball","net","cloud","area"]:return "ranged"
	return "support"
static func category(d:Dictionary,ok:bool)->String:
	if ok:return "success"
	if d.get("rt",{}).get("reason","") in ["guard_blocked","blocked","obstacle"]:return "blocked"
	if d.get("effect")=="immune":return "immune"
	if d.get("rt",{}).get("reason","") in ["missed","out_of_range"]:return "miss"
	return "other"
static func shielded(w,a:Dictionary,d:Dictionary)->bool:
	if d.get("rt",{}).get("reason")=="guard_blocked":return true
	if d.get("rt",{}).get("reason") not in ["blocked","branch_multi","missed"]:return false
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]
		if e.kind=="skill_guard_intercepted" and e.data.get("source")==a.uid and e.data.get("session")==d.session and e.data.get("attack")==d.rt.attack:return true
	return false
static func damage(d:Dictionary)->int:
	return maxi(0,int(d.get("branch_damage",d.get("combo_damage",d.get("area_damage",d.get("damage",0))))))
static func recipe(w,d:Dictionary)->Dictionary:
	return d.program if d.has("program") else w.Realtime.Program.native_recipe(w,str(d.get("move","TACKLE")))
static func settle(w,a:Dictionary,d:Dictionary,ok:bool)->void:
	if a.get("is_egg",false) or d.has("copy_origin") or d.has("transform_origin"):return
	var p:=recipe(w,d)
	if p.is_empty():return
	var serial:int=int(d.serial);var target:String=d.get("target","")
	if target=="" or target==a.uid:return
	var ledger:Dictionary=a.get("combat_lessons",{})
	var k:=key(p,target)
	var r:Dictionary=ledger.get(k,{"signature":signature(p),"recipe_key":w.Realtime.Program.recipe_key(p),"target":target,"style":style(p),"last":0,"n":0,"success":0,"miss":0,"immune":0,"blocked":0,"other":0,"damage":0,"spent":0})
	if serial<=int(r.last):return
	if not ledger.has(k) and ledger.size()>=LIMIT:
		var oldest:="";var first:=9223372036854775807
		for id in ledger:
			if int(ledger[id].last)<first:first=int(ledger[id].last);oldest=id
		ledger.erase(oldest)
	var result:=category(d,ok)
	r.last=serial;r.recipe_key=w.Realtime.Program.recipe_key(p)
	if not r.has("shield"):r.shield=0
	if not ok and shielded(w,a,d) and int(r.n)<10000:r.shield+=1
	if int(r.n)<10000:
		r.n+=1;r[result]+=1;r.damage+=damage(d);r.spent+=int(d.stamina_cost)
	ledger[k]=r;a.combat_lessons=ledger
static func lookup(a:Dictionary,p:Dictionary,target:String)->Dictionary:
	if not a.has("combat_lessons"):return {}
	return a.combat_lessons.get(key(p,target),{})
static func utility(a:Dictionary,p:Dictionary,target:String)->float:
	if not a.has("combat_lessons"):return 1.0
	var r:=lookup(a,p,target)
	if int(r.get("n",0))<2:
		# Transfer only a modest preference to unseen opponents, never
		# assume that a new opponent shares the old one's weakness.
		var sig:=signature(p);var seen:=0;var wins:=0
		for old in a.get("combat_lessons",{}).values():
			if old.signature!=sig or old.target==target:continue
			seen+=int(old.n);wins+=int(old.success)
		return clampf(1.0+0.20*(float(wins)/maxf(1.0,seen)-0.5),0.90,1.10) if seen>=3 else 1.0
	var n:float=r.n
	var success:float=(float(r.success)+2.0)/(n+4.0)
	var penalty:float=(float(r.immune)*0.7+float(r.blocked)*0.3+float(r.miss)*0.2)/n
	return clampf(0.65+0.8*success-penalty,0.25,1.35)
static func archive_keys(a:Dictionary,target:String)->Array:
	# No lifetime library scan on every AI tick. Only a bounded local
	# memory shortlist; matching opponent and successful recent use win.
	var ranked:Array=[]
	for r in a.get("combat_lessons",{}).values():
		if not r.has("recipe_key") or int(r.success)<1:continue
		ranked.append(r)
	ranked.sort_custom(func(x,y):
		var x_match:bool=x.target==target
		var y_match:bool=y.target==target
		return x_match if x_match!=y_match else int(x.last)>int(y.last))
	var result:Array=[]
	for r in ranked:
		if r.recipe_key not in result:result.append(r.recipe_key)
		if result.size()>=6:break
	return result
static func summary(a:Dictionary)->Dictionary:
	var out:Dictionary={"n":0,"success":0,"miss":0,"immune":0,"blocked":0,"other":0,"damage":0,"spent":0,"shield":0}
	for r in a.get("combat_lessons",{}).values():
		for k in out:out[k]+=int(r.get(k,0))
	return out
static func style_totals(a:Dictionary)->Dictionary:
	var out:Dictionary={}
	for r in a.get("combat_lessons",{}).values():
		out[r.style]=int(out.get(r.style,0))+int(r.success)
	return out
static func dominant(a:Dictionary)->String:
	var totals:=style_totals(a);var best:="";var n:=2
	for k in STYLES:
		if int(totals.get(k,0))>n:best=k;n=int(totals[k])
	return best
static func w_integer(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and v==floorf(float(v))
static func valid(a:Dictionary,max_serial:int)->bool:
	var ledger:Variant=a.get("combat_lessons",{})
	if not ledger is Dictionary or ledger.size()>LIMIT or (a.get("is_egg",false) and not ledger.is_empty()):return false
	for k in ledger:
		var r:Variant=ledger[k]
		if not k is String or not r is Dictionary or r.size()!=12+(1 if r.has("recipe_key") else 0)+(1 if r.has("shield") else 0) or (r.has("recipe_key") and (not r.recipe_key is String or r.recipe_key.is_empty() or r.recipe_key.length()>16384)) or not r.get("signature") is String or r.signature.length()!=64 or not r.get("target") is String or r.target=="" or r.target==a.uid or r.get("style") not in STYLES:return false
		if k!=(r.signature+"|"+r.target).sha256_text():return false
		for f in ["last","n","success","miss","immune","blocked","other","damage","spent"]:
			var v:Variant=r.get(f)
			if not (v is int or v is float) or not is_finite(float(v)) or v!=floorf(float(v)) or v<0:return false
		if r.has("shield") and (not w_integer(r.shield) or r.shield<0 or r.shield>r.n-r.success):return false
		if r.n<1 or r.n>10000 or r.last<r.n or r.last>max_serial or r.n!=r.success+r.miss+r.immune+r.blocked+r.other or r.spent<r.n or r.spent>6000*r.n or r.damage>100000*r.n:return false
	return true
static func valid_history(w,actors:Dictionary,events:Array)->bool:
	var first:=0;var witnesses:Dictionary={}
	for e in events:
		if e.kind!="battle_action":continue
		var d:Dictionary=e.data
		var serial:int=int(d.get("serial",0))
		if first==0:first=serial
		if not d.get("rt",{}).get("branch_partial",false) and not d.has("copy_origin") and not d.has("transform_origin") and w.Realtime.Stamina.valid_cost(d,str(d.move)):witnesses[serial]=e
	for uid in actors:
		var a:Dictionary=actors[uid]
		for r in a.get("combat_lessons",{}).values():
			if first==0 or r.last<first or r.last<=int(a.get("regional_arrival",{}).get("serial",0)):continue
			var e:Dictionary=witnesses.get(int(r.last),{})
			if e.is_empty() or e.uid!=uid or e.data.get("target")!=r.target:return false
			var p:=recipe(w,e.data)
			if p.is_empty() or signature(p)!=r.signature or style(p)!=r.style or (r.has("recipe_key") and r.recipe_key!=w.Realtime.Program.recipe_key(p)):return false
			if int(r[category(e.data,w.Realtime.Program.successful_terminal(e.data))])<1:return false
	return true
# Failure-directed mutation only proposes new hypotheses. The existing
# compiler, qualification checks and actual training still own mastery.
static func repair(w,a:Dictionary,b:Dictionary,P,records:Dictionary,specific_only:bool=false)->Dictionary:
	var active:Dictionary=a.get("skill_research",{})
	if active.is_empty() or active.get("equipped",false) or active.trials<12 or active.hits>=P.MASTERY_HITS or not w.Realtime.Cognition.visible(w,a,b):return {}
	var p:Dictionary=active.recipe
	var r:=lookup(a,p,b.uid)
	if int(r.get("n",0))<3:return {}
	var variants:Array=[]
	if int(r.immune)>=2 and not p.has("split") and not p.has("materialize"):
		for t in P.energy_types(w,a):
			if t in p.mix or not P.Energy.mastered(w,a,t):continue
			var v:=p.duplicate(true);v.mix={t:100};variants.append(v)
	elif int(r.get("shield",0))>=2:
		# A physical shield is a timing problem, not merely a missed aim.
		if P.ranged(p.base) and not p.has("split") and not p.has("delivery"):
			if p.has("delay"):
				var v:=p.duplicate(true);v.erase("delay");variants.append(v)
			for ticks in [10,20]:
				var v:=p.duplicate(true);v.delay=ticks;variants.append(v)
	elif not specific_only and (int(r.blocked)>=2 or int(r.miss)>=2):
		if P.ranged(p.base) and not p.has("split") and not p.has("delivery") and not p.get("materialize",false):
			for code in [[{"op":"track","rate":10}],[{"op":"turn","degrees":15},{"op":"track","rate":10}],[{"op":"turn","degrees":-15},{"op":"track","rate":10}]]:
				var v:=p.duplicate(true);v.vm=code;variants.append(v)
		if not p.has("condition"):
			var v:=p.duplicate(true);v.condition="near";variants.append(v)
	for raw in variants:
		var v:Dictionary=P.compile(raw)
		if not v.is_empty() and not records.has(P.recipe_key(v)) and P.knows(w,a,v):return v
	return {}
