extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
## Contextual derived values; contest remains the only canonical 0..255 ledger.
const Needs=preload("res://runtime/ecology/ecology_needs.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const KEYS=["cool","beauty","cute","smart","tough"]
const NATURES={"HARDY":[0,0,0],"LONELY":[-0.18,0.05,-0.16],"BRAVE":[0,0.22,0.04],"ADAMANT":[0.02,0.14,-0.05],"NAUGHTY":[0.14,0.12,-0.16],"BOLD":[0.08,0.20,0.02],"DOCILE":[0,0,0.10],"RELAXED":[-0.08,0,0.13],"IMPISH":[0.12,0.05,-0.08],"LAX":[-0.04,-0.04,0.04],"TIMID":[-0.12,-0.24,0.03],"HASTY":[0.14,0.03,-0.08],"SERIOUS":[0,0,0],"JOLLY":[0.22,0.04,0.12],"NAIVE":[0.10,0.10,0.12],"MODEST":[-0.06,-0.03,0.08],"MILD":[-0.02,-0.08,0.12],"QUIET":[-0.20,-0.02,0.06],"BASHFUL":[-0.20,-0.12,0.05],"RASH":[0.08,0.16,-0.15],"CALM":[-0.04,0.02,0.12],"GENTLE":[0.04,-0.06,0.20],"SASSY":[0.07,0.10,-0.15],"CAREFUL":[-0.06,-0.05,0.05],"QUIRKY":[0.06,0.02,0.01]}
# Lived skills use the existing validated practice ledger. These bounded
# counts are experience, not new genes, move licenses, or stats.
const LIFE_KEYS=["contact","ranged","guard","escape","resolve","research","team","explore","upset","cold","heat","trauma","invention","bottleneck","rivalry","legend_escape","legend_upset"]
const LIFE_NAMES={"contact":"近身磨练","ranged":"远程磨练","guard":"防护磨练","escape":"险境生还","resolve":"伤后恢复","research":"技能突破","team":"伙伴协作","explore":"独立探索","upset":"以弱胜强","cold":"寒冷适应","heat":"高温适应","trauma":"险境创伤","invention":"自研突破","bottleneck":"研究瓶颈","rivalry":"友好竞争","legend_escape":"多次脱险证明","legend_upset":"多次逆境胜利证明"}
static func lived(a:Dictionary,key:String)->int:
	return int(a.get("practice_minutes",{}).get("life:"+key,0))
static func learn_lived(a:Dictionary,key:String,amount:int)->void:
	if key not in LIFE_KEYS or amount<=0 or not a.get("alive",false) or a.get("is_egg",false) or a.has("projection"):return
	var rows:Dictionary=a.get("practice_minutes",{});var id:="life:"+key
	if not rows.has(id) and rows.size()>=100:return
	rows[id]=mini(100000,lived(a,key)+amount);a.practice_minutes=rows
static func proficiency(a:Dictionary,key:String)->float:
	var amount:=lived(a,key)
	if amount<=0:return 0.0
	return 1.0-exp(-float(amount)/(4.0 if key in ["resolve","research","invention","upset","escape","rivalry"] else 120.0))
# A survivor reacts earlier to a perceived threat, not faster than its
# physical body. Both simulation tiers consume this same learned readiness.
static func danger_readiness(a:Dictionary)->float:
	return 1.0+0.18*proficiency(a,"escape")
static func acclaim(a:Dictionary)->String:
	# A title has observable prerequisites; no random legendary roll.
	if lived(a,"legend_upset")>0:return "逆境战将"
	if lived(a,"legend_escape")>0 and lived(a,"resolve")>=2:return "荒野幸存者"
	if lived(a,"invention")>=3:return "自研达人"
	if lived(a,"research")>=3:return "技艺达人"
	return ""
static func thermal_bonus(a:Dictionary,signed_deviation:float)->float:
	var key:="cold" if signed_deviation<0 else "heat"
	return minf(2.0,float(lived(a,key))/1440.0)+float(a.get("birth_acclimation",{}).get(key,0))*0.1
static func thermal_exposure(a:Dictionary,signed_deviation:float,base:float)->float:
	var limit:=base+thermal_bonus(a,signed_deviation)
	# Adaptation comes from actual tolerable exposure, not injury or an
	# inventory action. Even adapted bodies still have a dangerous limit.
	if absf(signed_deviation)>base and absf(signed_deviation)<=base+3.0 and a.get("energy",0)>=25 and a.get("hunger",100)<65 and a.get("thirst",100)<65:
		learn_lived(a,"cold" if signed_deviation<0 else "heat",5)
	return limit
static func fear(a:Dictionary,foe:String,now:int)->float:
	# Only a witnessed serious hostile injury from this exact individual.
	# A later successful escape or victory resolves that encounter memory.
	if lived(a,"trauma")==0:return 0.0
	for i in range(a.get("memories",[]).size()-1,-1,-1):
		var m:Dictionary=a.memories[i];var d:Dictionary=m.data
		if m.kind=="life_overcame" and d.get("foe","")==foe:return 0.0 if d.get("reason")=="upset" else 0.08*clampf(1.0-float(now-int(m.minute))/1440.0,0.0,1.0)
		if m.kind!="life_trauma" or d.get("foe","")!=foe:continue
		return 0.30*clampf(1.0-float(now-int(m.minute))/10080.0,0.0,1.0)
	return 0.0
static func fraction(a:Dictionary,key:String)->float:
	return float(posmod(hash(str(int(a.personal_id))+":"+key),1001))/1000.0
static func traits(a:Dictionary)->Dictionary:
	var n:Array=NATURES.get(a.nature,[0,0,0]); var individuality:=0.28*(fraction(a,"temperament")-0.5)
	return {"social":clampf(0.5+float(n[0])+individuality,0.1,0.9),"courage":clampf(0.5+float(n[1])+0.28*(fraction(a,"courage")-0.5)+0.10*proficiency(a,"resolve"),0.1,0.9),"cooperation":clampf(0.5+float(n[2])+0.28*(fraction(a,"cooperation")-0.5)+0.12*proficiency(a,"team"),0.1,0.9),"curiosity":clampf(0.3+0.4*fraction(a,"curiosity")+float(n[1])*0.3,0.1,0.9)}
static func interest(a:Dictionary,category:String)->float:
	# The old interest table was entirely deterministic from identity and
	# nature; compute it instead of storing eight extra attributes.
	return 0.75+float(posmod(hash(str(int(a.personal_id))+":"+str(a.nature)+":"+category),51))/100.0
static func curiosity(a:Dictionary)->float:
	# Novelty seeking uses temperament, current entertainment need, and
	# time since an actual new observation, not a second writable need bar.
	var elapsed:=maxf(0.0,float(a.age)-float(a.get("last_discovery_age",0)))
	return clampf(25.0+35.0*float(traits(a).curiosity)+(100.0-float(a.entertainment))*0.30+minf(32.0,elapsed*0.026)+10.0*proficiency(a,"research")+5.0*proficiency(a,"explore"),0,100)
static func defaults(a:Dictionary)->void:
	if not a.has("practice_minutes"): a.practice_minutes={}
	if not a.has("invitation_retry"): a.invitation_retry=0
static func valid(a:Dictionary)->bool:
	if not a.practice_minutes is Dictionary or a.practice_minutes.size()>100 or not (a.invitation_retry is int or a.invitation_retry is float) or a.invitation_retry<0: return false
	for k in a.practice_minutes:
		var n:Variant=a.practice_minutes[k]
		# GDScript dot-written dictionaries can contain StringName keys; JSON
		# restores the same textual keys as String. Both are valid practice IDs.
		if not (k is String or k is StringName) or str(k).is_empty() or not (n is int or n is float) or not is_finite(float(n)) or n<0 or n!=floor(float(n)): return false
		if str(k).begins_with("life:") and (str(k).trim_prefix("life:") not in LIFE_KEYS or n>100000):return false
	return true
static func practice(a:Dictionary,mode:String,minutes:int)->void:
	if minutes>0: a.practice_minutes[mode]=int(a.practice_minutes.get(mode,0))+minutes
static func skill(a:Dictionary,mode:String)->float:
	return 1.0-exp(-float(a.practice_minutes.get(mode,0))*(1.0+0.65*contest(a,"smart"))*(0.65+0.007*float(a.get("birth_aptitude",{}).get("learning",50)))/240.0)
static func contest(a:Dictionary,key:String)->float:
	return clampf(float(a.contest.get(key,0))/255.0,0,1)
static func preferences(observer:Dictionary,context:String)->Dictionary:
	var weights:Dictionary={}; var total:=0.0
	for key in KEYS:
		var w:=0.25+fraction(observer,context+":"+key)*1.8
		if context=="courtship" and key=="beauty": w*=1.3
		if context=="performance" and key=="cool": w*=1.3
		weights[key]=w; total+=w
	for k in weights: weights[k]/=total
	return weights
static func attraction(observer:Dictionary,subject:Dictionary,context:String)->float:
	var weights:=preferences(observer,context); var appeal:=0.0
	for k in KEYS: appeal+=float(weights[k])*contest(subject,k)
	var rel:Dictionary=observer.relationships.get(subject.uid,{})
	var affinity:=float(rel.get("affinity",0))/100.0; var trust:=float(rel.get("trust",0))/100.0
	# Baseline biological attraction is not zero for untrained wild Pokemon.
	return clampf(0.27+0.26*appeal+0.12*float(subject.cleanliness)/100+0.12*float(Vitals.percent(subject))/100+0.09*Needs.mood(subject)/100+0.07*affinity+0.04*trust+0.07*fraction(observer,"preference:"+str(int(subject.personal_id))),0,1)
static func performance(a:Dictionary,mode:String)->float:
	return clampf(0.20+0.20*contest(a,"cool")+0.18*contest(a,"beauty")+0.08*contest(a,"cute")+0.22*skill(a,mode)+0.12*Needs.mood(a)/100,0,1)
static func derived(w,a:Dictionary)->Dictionary:
	var t:=traits(a); var stats:Dictionary=w.individual.stats(a); var trust:=0.0
	for r in a.relationships.values(): trust+=float(r.trust)/100.0
	trust/=maxi(1,a.relationships.size())
	return {"performance":performance(a,"dance"),"warmth":clampf(float(t.cooperation)*0.55+Needs.mood(a)/100*0.25+trust*0.20,0,1),"intimidation":clampf(float(stats.ATTACK+stats.SPECIAL_ATTACK)/200.0*0.45+float(t.courage)*0.30+contest(a,"tough")*0.10,0,1),"learning":clampf(float(t.curiosity)*0.55+contest(a,"smart")*0.15+skill(a,"observe")*0.30,0,1),"courage":clampf(float(t.courage)*0.65+Needs.safety(a)/100*0.35,0,1),"leadership":clampf(float(t.cooperation)*0.35+trust*0.35+skill(a,"dance")*0.30,0,1)}
static func willing(observer:Dictionary,subject:Dictionary,context:String)->bool:
	if observer.uid==subject.uid or not observer.alive or not subject.alive or observer.is_egg or subject.is_egg: return false
	if Profiles.prey_for(observer,subject,true) or Profiles.prey_for(subject,observer,true): return false
	if context=="social" and Profiles.solitary(observer) and int(observer.relationships.get(subject.uid,{}).get("trust",0))<45: return false
	var t:=traits(observer); var threshold:=0.44+0.16*(1.0-float(t.social))+0.12*float(observer.stress)/100-0.09*(1.0-float(observer.social)/100)
	if context=="courtship": threshold+=0.02
	return attraction(observer,subject,context)>=threshold
