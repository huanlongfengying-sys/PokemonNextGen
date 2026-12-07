extends RefCounted
## Bounded numeric expressions for the authoritative skill replay.
## Arithmetic adapted from PyshGP numeric.py (MIT); unlike a general
## Push stack, this typed tree rejects invalid inputs and cannot mutate world state.
const MAX_DEPTH:=4
const MAX_MAGNITUDE:=1000000.0
const OPS:=["add","sub","mul","div","min","max"]

static func finite_number(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and absf(float(v))<=MAX_MAGNITUDE

static func compile(v:Variant,allowed:Dictionary,depth:int=0)->Dictionary:
	if depth>MAX_DEPTH or not v is Dictionary: return {}
	if v.size()==1 and v.has("const") and finite_number(v.const):
		return {"const":float(v.const)}
	if v.size()==1 and v.has("metric") and v.metric is String and allowed.has(v.metric):
		return {"metric":v.metric}
	if v.size()==2+(1 if v.has("offset") else 0) and v.get("curve") is Array and v.curve.size()>=1 and v.curve.size()<=721 and finite_number(v.get("step")) and int(v.step)==v.step and v.step>=1 and v.step<=60 and v.curve.all(func(x):return finite_number(x) and x>=0 and x<=100):
		var curve:Dictionary={"curve":v.curve.map(func(x):return float(x)),"step":int(v.step)}
		if v.has("offset"):
			if not finite_number(v.offset) or int(v.offset)!=v.offset or v.offset<0 or v.offset>14400: return {}
			curve.offset=int(v.offset)
		return curve
	if v.size()!=3 or v.get("op") not in OPS: return {}
	var left:=compile(v.get("left"),allowed,depth+1)
	var right:=compile(v.get("right"),allowed,depth+1)
	if left.is_empty() or right.is_empty(): return {}
	return {"op":v.op,"left":left,"right":right}

static func metrics(node:Dictionary)->Array:
	if node.has("metric"): return [node.metric]
	if node.has("const"): return []
	if node.has("curve"): return ["age"]
	var out:=metrics(node.left)
	for k in metrics(node.right):
		if k not in out: out.append(k)
	return out

static func substitute(node:Dictionary,values:Dictionary)->Dictionary:
	if node.has("metric"):
		var v:Variant=values.get(node.metric)
		if v is Dictionary and v.has("curve"): return v.duplicate(true)
		return {"const":float(v)} if finite_number(v) else node.duplicate(true)
	if node.has("const") or node.has("curve"): return node.duplicate(true)
	return {"op":node.op,"left":substitute(node.left,values),"right":substitute(node.right,values)}

static func evaluate(node:Dictionary,context:Dictionary)->Variant:
	if node.has("const"): return node.const if finite_number(node.const) else null
	if node.has("curve"):
		var age:Variant=context.get("age")
		if not finite_number(age): return null
		return node.curve[clampi(floori((float(age)+int(node.get("offset",0)))/int(node.step)),0,node.curve.size()-1)]
	if node.has("metric"):
		var v:Variant=context.get(node.metric)
		return float(v) if finite_number(v) else null
	var a:Variant=evaluate(node.left,context)
	var b:Variant=evaluate(node.right,context)
	if a==null or b==null: return null
	var result:float
	match node.op:
		"add": result=float(a)+float(b)
		"sub": result=float(a)-float(b)
		"mul": result=float(a)*float(b)
		"div":
			if float(b)==0.0: return null
			result=float(a)/float(b)
		"min": result=minf(float(a),float(b))
		"max": result=maxf(float(a),float(b))
		_: return null
	return result if finite_number(result) else null
