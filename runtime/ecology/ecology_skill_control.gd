extends RefCounted
## MIT donor adaptations: LiGameAcademy gameplay_event_dispatcher.gd
## shared chain work/depth budget; Caduceus continuation.clj frame stack.
## Conditions read only the authoritative replay sample, never write HP/SP.
const MAX_EVENTS_PER_CHAIN:=64
const MAX_NESTING_DEPTH:=8
const Operations=preload("res://runtime/ecology/ecology_skill_operations.gd")
const Expr=preload("res://runtime/ecology/ecology_skill_expression.gd")
const METRICS=Operations.CARRIER_METRICS
static func metrics_used(c:Dictionary)->Array:
	if c.op in ["all","any"]:
		var keys:Array=[]
		for item in c.items:
			for k in metrics_used(item):
				if k not in keys: keys.append(k)
		return keys
	if c.op=="not": return metrics_used(c.item)
	if c.has("left"):
		var keys:=Expr.metrics(c.left)
		for k in Expr.metrics(c.right):
			if k not in keys: keys.append(k)
		return keys
	return [c.metric]
static func live_keys(c:Dictionary)->Array:
	return metrics_used(c).filter(func(k):return Operations.LIVE_METRICS.has(k))
static func integer(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and int(v)==v
static func condition(v:Variant,depth:int=0,extra:Dictionary={})->Dictionary:
	if depth>=4 or not v is Dictionary: return {}
	var op:Variant=v.get("op")
	if op in ["all","any"]:
		if v.size()!=2 or not v.get("items") is Array or v.items.size()<2 or v.items.size()>4: return {}
		var items:Array=[]
		for x in v.items:
			var c:=condition(x,depth+1,extra)
			if c.is_empty(): return {}
			items.append(c)
		return {"op":op,"items":items}
	if op=="not":
		if v.size()!=2: return {}
		var child:=condition(v.get("item"),depth+1,extra)
		return {"op":"not","item":child} if not child.is_empty() else {}
	if op in ["gte","lte","eq"] and v.size()==3 and v.has("left") and v.has("right"):
		var allowed:=METRICS.duplicate()
		allowed.merge(extra,true)
		var left:=Expr.compile(v.left,allowed)
		var right:=Expr.compile(v.right,allowed)
		if left.is_empty() or right.is_empty(): return {}
		return {"op":op,"left":left,"right":right}
	if op not in ["gte","lte","eq"] or v.size()!=3 or not METRICS.has(v.get("metric")) and not extra.has(v.get("metric")) or not integer(v.get("value")): return {}
	var value:int=int(v.value)
	var max_value:int=METRICS.get(v.metric,extra.get(v.metric,0))
	if value<0 or value>max_value: return {}
	return {"op":op,"metric":v.metric,"value":value}
static func reactive(c:Dictionary)->bool:
	return metrics_used(c).any(func(k):return k=="target_distance" or Operations.LIVE_METRICS.has(k) or Operations.MOTION_METRICS.has(k))
static func observed(c:Dictionary,context:Dictionary)->bool:
	if c.op in ["all","any"]: return c.items.all(func(x):return observed(x,context))
	if c.op=="not": return observed(c.item,context)
	if c.has("left"): return Expr.evaluate(c.left,context)!=null and Expr.evaluate(c.right,context)!=null
	return context.get(c.metric)!=null
static func matches(c:Dictionary,context:Dictionary)->bool:
	match c.op:
		"all": return c.items.all(func(x):return matches(x,context))
		"any": return c.items.any(func(x):return matches(x,context))
		"not":
			# Unknown observations must not authorize a negative condition.
			if not observed(c.item,context): return false
			return not matches(c.item,context)
	var v:Variant=Expr.evaluate(c.left,context) if c.has("left") else context.get(c.metric)
	var rhs:Variant=Expr.evaluate(c.right,context) if c.has("right") else c.value
	if v==null or rhs==null: return false
	match c.op:
		"gte": return float(v)>=float(rhs)
		"lte": return float(v)<=float(rhs)
		"eq": return absf(float(v)-float(rhs))<0.00001
	return false
## Same bottom-to-top frame push/next semantics as donor continuation.
static func push_frame(frames:Array,code:Array)->bool:
	if frames.size()>=MAX_NESTING_DEPTH: return false
	if not code.is_empty(): frames.push_back({"code":code,"pc":0,"since":-1,"iterations":0})
	return true
static func next_frame(frames:Array)->Dictionary:
	while not frames.is_empty():
		var frame:Dictionary=frames.back()
		if frame.pc<frame.code.size(): return frame
		frames.pop_back()
	return {}
static func budget_permits(depth:int,delivered:int)->bool:
	return depth<=MAX_NESTING_DEPTH and delivered<MAX_EVENTS_PER_CHAIN
## Extend the existing bounded continuation stack to cooperative branches.
## Each branch retains its own wait and frame cursor; shared world motion is
## advanced once per tick. Sibling order is stable for simultaneous writes.
static func task_for(code:Array)->Dictionary:
	var frames:Array=[]
	push_frame(frames,code)
	return {"frames":frames,"wake":0,"children":[]}
static func task_done(task:Dictionary,tick:int)->bool:
	return tick>=int(task.wake) and task.children.is_empty() and next_frame(task.frames).is_empty()
static func next_task(task:Dictionary,tick:int)->Dictionary:
	if tick<int(task.wake): return {}
	for i in range(task.children.size()-1,-1,-1):
		if task_done(task.children[i],tick): task.children.remove_at(i)
	if not task.children.is_empty():
		for child in task.children:
			var active:=next_task(child,tick)
			if not active.is_empty(): return active
		# Nested joins may have completed while traversing children.
		for i in range(task.children.size()-1,-1,-1):
			if task_done(task.children[i],tick): task.children.remove_at(i)
		if not task.children.is_empty(): return {}
	return {} if next_frame(task.frames).is_empty() else task
static func operations(code:Array)->Array:
	var out:Array=[]
	for row in code:
		out.append(row)
		if row.op in ["if","await"]:
			out.append_array(operations(row.then)); out.append_array(operations(row.get("else",[])))
		elif row.op=="while": out.append_array(operations(row.body))
		elif row.op=="parallel":
			for lane in row.lanes: out.append_array(operations(lane))
	return out
## Conservative total work, including every possible bounded loop check.
## The actual interpreter uses the same cap, so no branch can overrun it.
static func work_bound(code:Array)->int:
	var n:=0
	for row in code:
		n+=1
		if row.op in ["if","await"]: n+=maxi(work_bound(row.then),work_bound(row.else))
		elif row.op=="while": n+=int(row.limit)*(1+work_bound(row.body))
		elif row.op=="parallel":
			for lane in row.lanes: n+=work_bound(lane)
		if n>MAX_EVENTS_PER_CHAIN: return n
	return n
