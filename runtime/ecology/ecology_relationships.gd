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
		if m.kind=="predator_sighted":
			var cell:Variant=m.data.get("cell")
			if not m.data.get("other") is String or not m.data.get("region") is String or not cell is Array or cell.size()!=2:return false
			for v in cell:
				if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(float(v)):return false
	return true
