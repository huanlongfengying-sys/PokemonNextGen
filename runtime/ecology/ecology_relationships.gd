extends RefCounted
## One affinity record per pair, plus bounded individual experience memory.
## Familiarity is accumulated contact, trust is earned by completed encounters;
## legacy affinity alone does not invent historical contact duration or trust.
const MEMORY_LIMIT:=32
static func defaults(a:Dictionary)->void:
	if not a.has("relationships"):
		a.relationships={}
		for id in a.get("friends",{}):
			a.relationships[id]={"affinity":int(a.friends[id]),"contact_minutes":0,"trust":0,"last_contact":-1}
	a.erase("friends")
	if not a.has("memories"): a.memories=[]

static func affinity(a:Dictionary,id:String)->int:
	return int(a.relationships.get(id,{}).get("affinity",0))

static func contact(a:Dictionary,id:String,minutes:int,now:int,completed:bool=false)->void:
	if id==a.uid or minutes<0: return
	var r:Dictionary=a.relationships.get(id,{"affinity":0,"contact_minutes":0,"trust":0,"last_contact":-1})
	r.contact_minutes=int(r.contact_minutes)+minutes; r.last_contact=now
	if completed: r.affinity=mini(100,int(r.affinity)+5); r.trust=mini(100,int(r.trust)+2)
	a.relationships[id]=r

static func remember(a:Dictionary,event:Dictionary)->void:
	if not a.has("memories"): a.memories=[]
	a.memories.append(event.duplicate(true))
	if a.memories.size()>MEMORY_LIMIT: a.memories.pop_front()

# Signed contact is a real individual experience; never modify unrelated
# individuals or invent a global species reputation.
static func interaction(a:Dictionary,id:String,reason:String,weight:int,now:int)->void:
	if id==a.uid or weight==0:return
	if weight>0:
		for n in range(weight):contact(a,id,0,now,true)
	else:
		contact(a,id,0,now)
		var r:Dictionary=a.relationships[id]
		r.affinity=maxi(0,int(r.affinity)+5*weight);r.trust=maxi(0,int(r.trust)+2*weight)
	remember(a,{"kind":"trainer_interaction","minute":now,"data":{"trainer":id,"reason":reason,"weight":weight}})
static func interaction_attitude(a:Dictionary,id:String,now:int)->int:
	var m:=interaction_record(a,id,now)
	return 0 if m.is_empty() else signi(int(m.data.weight))
static func interaction_record(a:Dictionary,id:String,now:int)->Dictionary:
	# Most recent lived experience wins over earlier assistance. Memories
	# have the original bounded actor ledger and expire for this behavior.
	for i in range(a.get("memories",[]).size()-1,-1,-1):
		var m:Dictionary=a.memories[i]
		if m.kind!="trainer_interaction" or m.data.get("trainer","")!=id:continue
		if now-int(m.minute)>=4320:return {}
		return m
	return {}
static func validate(a:Dictionary,all_ids:Dictionary,now:int,trainers:Dictionary={})->bool:
	if not a.get("relationships") is Dictionary or not a.get("memories") is Array or a.memories.size()>MEMORY_LIMIT: return false
	for id in a.relationships:
		if id==a.uid or (not all_ids.has(id) and not trainers.has(id)) or not a.relationships[id] is Dictionary: return false
		var r:Dictionary=a.relationships[id]
		for k in ["affinity","contact_minutes","trust","last_contact"]:
			var v:Variant=r.get(k)
			if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(float(v)): return false
		if r.affinity<0 or r.affinity>100 or r.trust<0 or r.trust>100 or r.contact_minutes<0 or r.last_contact< -1 or r.last_contact>now: return false
	for m in a.memories:
		if not m is Dictionary or not m.get("kind") is String or not m.get("data") is Dictionary or not (m.get("minute") is int or m.get("minute") is float) or not is_finite(float(m.minute)) or m.minute!=floor(float(m.minute)) or m.minute<0 or m.minute>now: return false
		if m.kind in ["life_trauma","life_overcame","life_rivalry","life_rescue_intent","life_attention","life_attention_arrived","life_research_plan","life_excursion"]:
			var life:Dictionary=m.data
			for k in (["foe"] if m.kind in ["life_trauma","life_overcame","life_rivalry"] else ["owner","foe","protected"] if m.kind=="life_rescue_intent" else ["owner","other"] if m.kind in ["life_attention","life_attention_arrived"] else ["recipe"] if m.kind=="life_research_plan" else ["owner"]):
				if not life.get(k) is String or life[k].is_empty() or life[k].length()>4096:return false
			if m.kind=="life_trauma" and (not life.get("hit") is float and not life.get("hit") is int or life.hit<1 or life.hit!=floor(float(life.hit))):return false
			if m.kind=="life_overcame" and life.get("reason") not in ["escape","upset"]:return false
			if m.kind=="life_excursion":
				if life.get("phase") not in ["outbound","returning","returned","interrupted"] or not life.get("region") is String:return false
				for k in ["anchor","goal"]:
					if not life.get(k) is Array or life[k].size()!=2 or not life[k].all(func(v):return (v is int or v is float) and is_finite(float(v)) and v==floor(float(v)) and v>=0 and v<=4096):return false
				for k in ["started","until"]:
					if not (life.get(k) is int or life.get(k) is float) or not is_finite(float(life[k])) or life[k]!=floor(float(life[k])):return false
				if life.started<0 or life.started>m.minute or life.until!=life.started+180:return false
		if m.kind=="hazard_sighted":
			var d:Dictionary=m.data
			if d.get("hazard") not in ["fire","flood","rockfall"] or not d.get("region") is String or not d.get("cell") is Array or d.cell.size()!=2 or not d.cell.all(func(v):return (v is int or v is float) and is_finite(float(v)) and v==floorf(float(v)) and v>=0 and v<=4096):return false
		if m.kind in ["revenge_departure","reunion_departure"]:
			var d:Dictionary=m.data
			for k in ["trainer","target","from","to"]:
				if not d.get(k) is String or d[k].is_empty() or d[k].length()>96:return false
			for k in ["goal","witness"]:
				if not d.get(k) is Array or d[k].size()!=2 or not d[k].all(func(v):return (v is int or v is float) and is_finite(float(v)) and v==floorf(float(v)) and v>=0 and v<=4096):return false
		if m.kind=="trainer_interaction":
			if not m.data.get("trainer") is String or m.data.trainer.is_empty() or m.data.trainer.length()>96 or not m.data.get("reason") is String or m.data.reason.is_empty() or m.data.reason.length()>96:return false
			var weight:Variant=m.data.get("weight")
			if not (weight is int or weight is float) or not is_finite(weight) or weight!=floorf(weight) or weight==0 or absf(weight)>8:return false
		if m.kind=="predator_sighted":
			var cell:Variant=m.data.get("cell")
			if not m.data.get("other") is String or not m.data.get("region") is String or not cell is Array or cell.size()!=2:return false
			for v in cell:
				if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(float(v)):return false
	return true
