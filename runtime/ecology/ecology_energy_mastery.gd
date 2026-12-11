extends RefCounted
## Individual energy knowledge, not a second SP pool. All growth is backed
## by the existing authoritative paid terminal combat receipt.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Ops=preload("res://runtime/ecology/ecology_skill_operations.gd")
const TYPES=Ops.ENERGY_TYPES
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const INSIGHT:=12
const CONTROL:=12
const ATTEMPTS:=3
static var aptitude_cache:Dictionary={}
static func blocked(w,a:Dictionary,t:String)->bool:
	if a.get("species_id","")=="HUMAN":return t not in ["NORMAL","FIGHTING"]
	if t!="GROUND":return false
	var native:Array=w.individual.species(a).get("types",[])
	return "FLYING" in native and not "GROUND" in native
static func native_known(w,a:Dictionary,t:String)->bool:
	for slot in a.get("moves",[]):
		if w.individual.catalog.get_record("moves",str(slot.id)).get("type","")==t:return true
	return false
static func aptitude(w,a:Dictionary,t:String)->int:
	if preload("res://runtime/ecology/ecology_human_skill.gd").is_actor(a):return 100 if t in Profiles.get_profile(a).innate_energy else 0
	if not t in TYPES or blocked(w,a,t):return 0
	if t in Profiles.get_profile(a).get("innate_energy",[]):return 100
	if native_known(w,a,t):return 85
	var species:Dictionary=w.individual.species(a)
	var key:String=str(a.species_id)+"|"+str(species.get("form",0))+"|"+str(w.individual.catalog.tables.get("moves",{}).size())
	if not aptitude_cache.has(key):
		var potentials:Dictionary={}
		var ids:Array=species.get("moves",[]).map(func(x):return x[1])
		ids.append_array(species.get("tutor_moves",[]));ids.append_array(species.get("egg_moves",[]))
		for id in ids:
			var row:Dictionary=w.individual.catalog.get_record("moves",str(id))
			var element:String=str(row.get("type",""))
			if element in TYPES:potentials[element]=65
		aptitude_cache[key]=potentials
	var potential:int=int(aptitude_cache[key].get(t,0))
	if potential>0:
		var native:Array=species.get("types",[])
		for pair in [["FIRE","WATER"],["ELECTRIC","GROUND"],["ICE","FIRE"],["GRASS","FIRE"],["PSYCHIC","DARK"]]:
			if (pair[0] in native and t==pair[1]) or (pair[1] in native and t==pair[0]):return 25
	return potential
static func row(a:Dictionary,t:String)->Dictionary:
	return a.get("energy_mastery",{}).get(t,{})
static func qualified(w,a:Dictionary,t:String)->bool:
	if blocked(w,a,t):return false
	if t in Profiles.get_profile(a).get("innate_energy",[]) or native_known(w,a,t):return true
	var r:=row(a,t)
	return int(r.get("understanding",0))>=INSIGHT and aptitude(w,a,t)>0
static func elements(w,a:Dictionary)->Array:
	var out:Array=[]
	for t in Profiles.get_profile(a).get("innate_energy",[]):
		if not blocked(w,a,t):out.append(t)
	for slot in a.get("moves",[]):
		var t:Variant=w.individual.catalog.get_record("moves",str(slot.id)).get("type")
		if t in TYPES and t not in out and not blocked(w,a,t):out.append(t)
	for t in a.get("energy_mastery",{}):
		if t not in out and qualified(w,a,t):out.append(t)
	return out
static func mastered(w,a:Dictionary,t:String)->bool:
	if blocked(w,a,t):return false
	if t in Profiles.get_profile(a).get("innate_energy",[]) or native_known(w,a,t):return true
	var r:=row(a,t)
	return qualified(w,a,t) and int(r.get("control",0))>=CONTROL and int(r.get("success",0))>=ATTEMPTS
static func can_equip(w,a:Dictionary,p:Dictionary)->bool:
	for t in p.get("mix",{}):
		if t=="NORMAL" and p.get("base")=="TACKLE":continue
		if not mastered(w,a,t):return false
	return true
static func profile(w,a:Dictionary)->Dictionary:
	var p:=Profiles.get_profile(a).duplicate()
	p.innate_energy=elements(w,a)
	return p
## Historical proof only. Ability admission must always use profile().
static func receipt_profile(w,a:Dictionary)->Dictionary:
	if a.get("species_id","")!="HUMAN":return profile(w,a)
	var p:Dictionary=Profiles.declaration("HUMAN").duplicate()
	var learned:Dictionary=preload("res://runtime/ecology/ecology_human_skill.gd").historical_profile({"talents":a.get("human_mind",{}).get("talents",a.get("talents",{}))})
	p.innate_energy=learned.innate_energy;p.techniques=learned.techniques.duplicate()
	p.techniques.append("self_boost")
	return p
static func blank()->Dictionary:
	return {"understanding":0,"control":0,"output":0,"success":0,"last_cast":0,"last_seen":0}
static func grow(w,a:Dictionary,t:String,serial:int,cast:bool,success:bool,share:int)->void:
	if a.get("species_id","")=="HUMAN" and blocked(w,a,t):return
	if not t in TYPES or a.get("is_egg",false) or not a.get("alive",false) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a):return
	var ledger:Dictionary=a.get("energy_mastery",{})
	var r:Dictionary=ledger.get(t,blank())
	var key:="last_cast" if cast else "last_seen"
	if serial<=int(r[key]):return
	var was:=mastered(w,a,t);var known:=qualified(w,a,t);var cap:=aptitude(w,a,t)
	r[key]=serial
	var smart:float=clampf(float(a.get("contest",{}).get("smart",0))/255.0,0,1)
	var talent:float=0.70+0.006*float(a.get("birth_aptitude",{}).get("energy",50))
	var gain:=maxi(1,roundi((4.0+2.0*smart)*float(share)/100.0*talent))
	r.understanding=mini(100,int(r.understanding)+gain)
	if cast and success and cap>0 and known:
		r.success=mini(10000,int(r.success)+1)
		var learning:float={100:1.5,85:1.25,65:1.0,25:0.25}.get(cap,1.0)
		var step:=maxi(1,roundi((4.0+2.0*smart)*float(share)/100.0*learning*talent))
		r.control=maxi(int(r.control),mini(cap,int(r.control)+step));r.output=maxi(int(r.output),mini(cap,int(r.output)+maxi(1,roundi(float(step)*0.75))))
	ledger[t]=r;a.energy_mastery=ledger
	if not known and qualified(w,a,t):w.event("energy_discovered",a.uid,{"type":t,"serial":serial})
	if not was and mastered(w,a,t):w.event("energy_mastered",a.uid,{"type":t,"serial":serial})
static func settle(w,s:Dictionary,a:Dictionary,attack:Dictionary,d:Dictionary,success:bool)->void:
	if attack.has("copy_origin") or attack.has("transform_origin"):return
	var serial:int=int(d.get("serial",0))
	if serial<=0 or serial!=int(w.totals.get("battle_serial",0)) or not w.duels.has(s.id) or not is_same(w.duels[s.id],s) or not is_same(s.rt.motors[a.uid].attack,attack) or not Stamina.valid_cost(attack,str(d.move)):return
	var p:Dictionary=attack.get("program",{})
	var mix:Dictionary=p.get("mix",{})
	if mix.is_empty():
		var t:String=str(w.individual.catalog.get_record("moves",str(d.move)).get("type",""))
		if t in TYPES:mix={t:100}
	var trained:Dictionary=success_shares(w,p,d,mix,success)
	for t in mix:
		# One terminal settlement per element. Failed lanes do not contribute
		# control/output; actual paid successful subshares are accumulated.
		grow(w,a,t,serial,true,trained.has(t),int(trained.get(t,mix[t])))
	var observers:Dictionary={}
	var b:Dictionary=w.animals.get(d.get("target",""),{})
	if not b.is_empty() and b.uid!=a.uid and (int(d.get("damage",0))>0 or w.Realtime.Cognition.visible(w,b,a)):
		observers[b.uid]=true
	for key in ["branch_rows","area_hits","combo_hits"]:
		for hit in d.get("rt",{}).get(key,[]):
			if w.animals.has(hit.get("target","")) and hit.target!=a.uid and (int(hit.get("amount",0))>0 or hit.get("effect","") not in ["","immune","miss"]):observers[hit.target]=true
	for uid in observers:
		for t in mix:grow(w,w.animals[uid],t,serial,false,false,int(mix[t]))
static func success_shares(w,p:Dictionary,d:Dictionary,mix:Dictionary,success:bool)->Dictionary:
	if not success:return {}
	if d.get("effect")!="branch_multi":return mix.duplicate()
	var delivery=w.Realtime.Program.Delivery
	var total:Dictionary={}
	var by_serial:Dictionary={}
	for e in w.recent_events("battle_action"):
		if e.data.get("session")==d.get("session") and e.data.get("rt",{}).get("attack")==d.get("rt",{}).get("attack") and e.data.get("rt",{}).get("branch_partial",false):by_serial[int(e.data.serial)]=e.data
	for row_data in d.rt.branch_rows:
		if row_data.effect in ["immune","miss"]:continue
		var partial:Dictionary=by_serial.get(int(row_data.serial),{})
		if partial.is_empty():continue
		var contact:Dictionary=w.Realtime.Program.Branch.contact(partial.rt)
		var share:int=delivery.share(p,contact)
		var i:int=delivery.branch(p,int(row_data.index))
		var branch_mix:Dictionary=delivery.children(p)[i].get("mix",mix)
		if delivery.merge_age(p)>0:branch_mix=mix
		for t in branch_mix:
			total[t]=minf(float(mix.get(t,0)),float(total.get(t,0))+float(share)*float(branch_mix[t])/100.0)
	for t in total.keys():
		if total[t]<=0:total.erase(t)
		else:total[t]=maxi(1,roundi(total[t]))
	return total
static func precision(w,a:Dictionary,p:Dictionary)->int:
	if w.Realtime.Program.Human.is_actor(a):return w.Realtime.Program.Human.control(w.Realtime.Program,a,p)
	if not a.has("energy_mastery") or p.get("mix",{}).is_empty():return 0
	var score:=100
	for t in p.mix:
		score=mini(score,mini(aptitude(w,a,t),int(row(a,t).get("control",0))))
	return score
static func discount(w,a:Dictionary,p:Dictionary)->int:
	if not Stamina.discountable(p) or a.has("battle_transform"):return 0
	var score:=precision(w,a,p)
	return score if score>=40 else 0
static func battle_cost(w,a:Dictionary,p:Dictionary)->int:
	return Stamina.price(str(p.get("base","TACKLE")),discount(w,a,p),p)
static func fusion_bonus(w,a:Dictionary,p:Dictionary)->float:
	# Weakest component limits mixed-energy coherence. No extra material
	# is generated; this is effective damage per paid contact.
	if p.get("mix",{}).size()<2:return 1.0
	return 1.0+maxf(0.0,float(precision(w,a,p))-40.0)/60.0*0.10
static func factor(w,a:Dictionary,p:Dictionary)->float:
	if not a.has("energy_mastery"):return 1.0
	var bonus:=0.0
	for t in p.get("mix",{}):
		var r:=row(a,t)
		if int(r.get("control",0))<=15 and int(r.get("output",0))<=15:continue
		var cap:=aptitude(w,a,t)
		var trained:=maxf(0.0,0.55*minf(cap,float(r.get("control",0)))+0.45*minf(cap,float(r.get("output",0)))-15.0)
		bonus+=float(p.mix[t])/100.0*trained/85.0*0.20
	return (1.0+bonus)*fusion_bonus(w,a,p)
static func windup(w,a:Dictionary,p:Dictionary,ticks:int)->int:
	if not a.has("energy_mastery"):return ticks
	var reduction:=0.0
	for t in p.get("mix",{}):
		var control:float=float(row(a,t).get("control",0))
		if control<=8:continue
		reduction+=float(p.mix[t])/100.0*maxf(0.0,minf(control,aptitude(w,a,t))-8.0)/92.0*0.30
	return maxi(1,ticks-roundi(float(ticks)*reduction))
# Only the finite world resource owner calls this after actual consumption.
# Environmental contact improves understanding, never self-generation.
static func environment(w,a:Dictionary,t:String,amount:int)->void:
	if a.get("species_id","")=="HUMAN" and blocked(w,a,t):return
	if amount<=0 or not t in TYPES or a.get("is_egg",false) or not a.get("alive",false) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a):return
	var ledger:Dictionary=a.get("energy_mastery",{})
	var r:Dictionary=ledger.get(t,blank())
	if r.has("environment_minute") and int(r.environment_minute)+60>w.minute:return
	var known:=qualified(w,a,t)
	r.environment_minute=w.minute
	r.understanding=mini(100,int(r.understanding)+(1 if t in ["WATER","GRASS"] else mini(3,maxi(1,amount))))
	ledger[t]=r;a.energy_mastery=ledger
	if not known and qualified(w,a,t):w.event("energy_discovered",a.uid,{"type":t,"source":"environment","minute":w.minute})
static func valid(a:Dictionary,max_serial:int,max_minute:int=-1)->bool:
	var ledger:Variant=a.get("energy_mastery",{})
	if not ledger is Dictionary or ledger.size()>TYPES.size() or (a.get("is_egg",false) and not ledger.is_empty()):return false
	for t in ledger:
		var r:Variant=ledger[t]
		if t not in TYPES or not r is Dictionary or r.size()!=6+(1 if r.has("environment_minute") else 0):return false
		if r.has("environment_minute") and (not Stamina.integer(r.environment_minute) or r.environment_minute<0 or (max_minute>=0 and r.environment_minute>max_minute)):return false
		for k in ["understanding","control","output","success","last_cast","last_seen"]:
			var v:Variant=r.get(k)
			if not Stamina.integer(v) or v<0:return false
		if r.understanding>100 or r.control>100 or r.output>100 or r.success>10000 or r.last_cast>max_serial or r.last_seen>max_serial or r.success>r.last_cast or (r.success==0 and (r.control>0 or r.output>0)) or (r.last_cast==0 and r.last_seen==0 and not r.has("environment_minute")):return false
	return true

# Cross-check retained proof against the canonical receipt ring. Older
# evicted records and pre-arrival serials keep their bounded journal data.
static func receipt_mix(w,d:Dictionary)->Dictionary:
	var mix:Dictionary=d.get("program",{}).get("mix",{})
	if not mix.is_empty():return mix
	var t:String=str(w.individual.catalog.get_record("moves",str(d.get("move",""))).get("type",""))
	return {t:100} if t in TYPES else {}
static func valid_history(w,actors:Dictionary,events:Array)->bool:
	var casts:Dictionary={};var exposures:Dictionary={};var first:=0
	var first_minute:int=int(events[0].minute) if not events.is_empty() else -1
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="battle_action":
			var serial:int=int(d.get("serial",0))
			if first==0:first=serial
			if not d.get("rt",{}).get("branch_partial",false) and not d.has("copy_origin") and not d.has("transform_origin") and Stamina.valid_cost(d,str(d.get("move",""))):casts[serial]=e
		var t:String={"drink":"WATER","absorb_charge":"ELECTRIC","absorb_gas":"POISON","absorb_life_energy":"GHOST","absorb_root_light":"GRASS","absorb_fruit":"GRASS"}.get(e.kind,"")
		if e.kind=="local_cohort_drink":
			var amount:int=int(d.get("amount",0));var before:int=int(d.get("stock_before",-1));var after:int=int(d.get("stock_after",-1))
			if amount<=0 or after<0 or before-after!=amount or str(d.get("resource",""))=="" or float(d.get("thirst_before",0))<=float(d.get("thirst_after",100)) or float(d.get("energy",-1))<0:return false
			t="WATER"
		if t!="" and int(d.get("amount",0))>0:exposures[str(e.uid)+"|"+t+"|"+str(int(e.minute))]=true
	for uid in actors:
		var a:Dictionary=actors[uid]
		var arrival:Dictionary=a.get("regional_arrival",{})
		for t in a.get("energy_mastery",{}):
			var r:Dictionary=row(a,t)
			for key in ["last_cast","last_seen"]:
				var serial:int=int(r[key])
				if serial==0 or first==0 or serial<first or serial<=int(arrival.get("serial",0)):continue
				var e:Dictionary=casts.get(serial,{})
				if e.is_empty() or not receipt_mix(w,e.data).has(t):return false
				if key=="last_cast" and e.uid!=uid:return false
				if key=="last_seen":
					if e.uid==uid:return false
					var target:bool=e.data.get("target")==uid
					for list_name in ["branch_rows","area_hits","combo_hits"]:
						if e.data.get("rt",{}).get(list_name,[]).any(func(x):return x.get("target")==uid):target=true
					if not target:return false
			var minute:int=int(r.get("environment_minute",-1))
			if minute>int(arrival.get("minute",-1)) and first_minute>=0 and minute>=first_minute and (events.size()<500 or minute>first_minute) and not exposures.has(str(uid)+"|"+t+"|"+str(minute)):return false
	return true
