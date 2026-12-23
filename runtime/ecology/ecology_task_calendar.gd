extends RefCounted
## One derived calendar for scheduled world work. Phase is an execution
## barrier, not a new clock. Minute phases and fixed motor ticks retain
## the canonical world's units; no job owns an independent timer.
## Job payloads remain in their authoritative resource/actor/group rows.
var phases:Dictionary={}

func lane(phase:String)->Dictionary:
	if not phases.has(phase):phases[phase]={"times":[],"buckets":{},"members":{}}
	return phases[phase]

func cancel(phase:String,id:String)->void:
	if not phases.has(phase):return
	var q:Dictionary=phases[phase]
	if not q.members.has(id):return
	var at:int=q.members[id]
	q.members.erase(id);q.buckets[at].erase(id)
	if q.buckets[at].is_empty():
		q.buckets.erase(at);q.times.remove_at(q.times.bsearch(at))

func schedule(phase:String,id:String,at:int)->void:
	if at<0:cancel(phase,id);return
	var q:=lane(phase)
	if int(q.members.get(id,-1))==at:return
	cancel(phase,id)
	if not q.buckets.has(at):
		q.times.insert(q.times.bsearch(at),at);q.buckets[at]={}
	q.buckets[at][id]=true;q.members[id]=at

func next_due(phase:String)->int:
	var q:Dictionary=phases.get(phase,{})
	return -1 if q.is_empty() or q.times.is_empty() else int(q.times[0])

func due(phase:String,through:int)->Dictionary:
	var out:Dictionary={}
	var q:Dictionary=phases.get(phase,{})
	if q.is_empty():return out
	for at in q.times:
		if int(at)>through:break
		out.merge(q.buckets[at],true)
	return out

func take(phase:String,at:int)->Array:
	var q:Dictionary=phases.get(phase,{})
	if q.is_empty() or not q.buckets.has(at):return []
	var ids:Array=q.buckets[at].keys()
	for id in ids:cancel(phase,id)
	ids.sort()
	return ids

func clear_phase(phase:String)->void:
	phases.erase(phase)
