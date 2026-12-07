extends RefCounted
## Collision coupling is optional because many spell patterns intentionally
## pass through one another. Each source retains its paid payload. The
## common trajectory is computed from simultaneous native swept volumes
## and remaining source-weighted movement, not an invented new cast.
const M=preload("res://runtime/ecology/ecology_motor.gd")
const D=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const VM=D.VM
const Chemistry=preload("res://runtime/ecology/ecology_skill_chemistry.gd")
static func compatible(a:Array,b:Array)->bool:
	if a.is_empty() or b.is_empty(): return false
	var x:Dictionary=a[0]; var y:Dictionary=b[0]
	if x.region!=y.region: return false
	return a.all(func(row):return row.get("couple",false) and not row.separate and row.units>0) and b.all(func(row):return row.get("couple",false) and not row.separate and row.units>0)
static func cleared(w,a:Dictionary,b:Dictionary)->bool:
	var x:Dictionary=a.resume; var y:Dictionary=b.resume
	var elapsed:=int(a.age)-int(x.age)
	if elapsed!=int(b.age)-int(y.age): return false
	for i in range(1,elapsed):
		var p:=D.resume_state(x,a.initial,int(x.age)+i)
		var q:=D.resume_state(y,b.initial,int(y.age)+i)
		var delta:Variant=(p.point-q.point).abs()
		var width:float=float(w.Realtime.Carrier.spec(p.shape).width)+float(w.Realtime.Carrier.spec(q.shape).width)
		if delta.x>width+0.002 or delta.y>width+0.002 or (delta is Vector3 and delta.z>width+0.002): return true
	return false
static func solution(w,a:Array,b:Array)->Dictionary:
	if not compatible(a,b): return {}
	var owners:Dictionary={}
	for row in a+b: owners[row.owner]=true
	if owners.size()<2 and not (a+b).all(func(row):return row.get("compound",false)): return {}
	# Siblings from a prior coupling must physically clear each other
	# before a new collision is possible. Replaying their actual shapes
	# and continuations allows re-entry, not permanent exclusion.
	var first:Dictionary=a[0].get("resume",{})
	if first.get("fusion",false) and (a+b).all(func(row):return row.get("resume",{}).get("serial")==first.serial and row.get("resume",{}).get("origin")==first.origin):
		if not cleared(w,a[0],b[0]): return {}
	var x:Dictionary=a[0].segment; var y:Dictionary=b[0].segment
	var relative:Vector3=x.from-y.from; var end:Vector3=x.to-y.to
	var delta:=end-relative
	if delta.length_squared()<0.000001 or relative.dot(delta)>=-0.000001: return {}
	var width:float=float(w.Realtime.Carrier.spec(x.shape).width)+float(w.Realtime.Carrier.spec(y.shape).width)
	if owners.size()<2 and first.is_empty() and maxf(absf(relative.x),maxf(absf(relative.y),absf(relative.z)))<=width+0.002: return {}
	var t:float=w.Realtime.AirSkill.fraction(relative,end,Vector3.ZERO,Vector3.ONE*width)
	if t<0.0 or t>1.0: return {}
	var ua:=0; var ub:=0
	for row in a: ua+=int(row.units)
	for row in b: ub+=int(row.units)
	if ua<=0 or ub<=0: return {}
	var total:=float(ua+ub)
	var center:Vector3=(x.from.lerp(x.to,t)*ua+y.from.lerp(y.to,t)*ub)/total
	# Shared shape derives from the paid contribution in each physical
	# form. Equal energy uses a stable lexical tie break. No new source.
	var form:String=x.shape if ua>ub or (ua==ub and str(x.shape)<str(y.shape)) else y.shape
	var chemistry:=Chemistry.react(a+b)
	form=Chemistry.form(chemistry,form)
	var velocity:Vector3=((x.to-x.from)*ua+(y.to-y.from)*ub)/total
	velocity=velocity.limit_length(float(VM.SPEEDS[form])*M.DT)
	var answer:Dictionary={"fraction":snappedf(t,0.000001),"center":M.pack3(center),"velocity":M.pack3(velocity),"shape":form}
	if not chemistry.is_empty(): answer.chemistry=chemistry
	return answer
static func clear_path(w,row:Dictionary,answer:Dictionary)->bool:
	var f:Vector3=row.segment.from; var at:Vector3=f.lerp(row.segment.to,float(answer.fraction))
	var center:=M.unpack3(answer.center)
	return clear_segment(w,row,f,at) and clear_segment(w,row,at,center) and (answer.shape==row.segment.shape or clear_segment(w,row,center,center,answer.shape))
static func clear_segment(w,row:Dictionary,f:Vector3,center:Vector3,form:String="")->bool:
	var shape:String=row.segment.shape if form=="" else form
	var a:Dictionary=row.a; var b:Dictionary=row.b; var s:Dictionary=row.s
	if row.spatial:
		if not w.Realtime.AirSkill.obstacle(w,a,b,f,center,shape).is_empty(): return false
		if w.Realtime.AirSkill.fraction(f,center,M.point3(w,b),w.Realtime.AirSkill.extent(b,shape))>=0: return false
	else:
		var start:=Vector2(f.x,f.y); var end:=Vector2(center.x,center.y)
		if w.Realtime.Carrier.first_blocker(w,a,b,start,end,shape)>=0: return false
		if w.Realtime.Carrier.fraction(b,start,end,M.point(b),shape)>=0: return false
		if not a.has("underground") and not w.Realtime.Carrier.Reactions.choose(w,a,start,end,shape,row.get("recipe",row.m.attack.program),row.get("resume",{})).is_empty(): return false
	# A live guard takes priority. Its original native sweep performs
	# the debit; this query never changes the guard's remaining energy.
	for uid in s.ids:
		if not w.Realtime.Group.opposing(s,a.uid,uid): continue
		var guard:Dictionary=s.rt.motors[uid].get("guard_field",{})
		if not w.Realtime.Program.Payload.Guard.active(guard,int(s.rt.ticks)) or int(guard.remaining)<int(row.units): continue
		var radius:=float(guard.radius)+float(w.Realtime.Carrier.spec(shape).width)
		var pos:=M.point3(w,w.animals[uid])
		if row.spatial:
			if w.Realtime.AirSkill.fraction(f,center,pos,Vector3.ONE*radius)>=0: return false
		elif w.Realtime.Carrier.swept_box(Vector2(f.x,f.y),Vector2(center.x,center.y),Vector2(pos.x,pos.y),Vector2.ONE*radius)>=0: return false
	return true
static func seed(row:Dictionary,answer:Dictionary,frame:int)->Dictionary:
	var v:=M.unpack3(answer.velocity); var h:=v.normalized() if v.length()>0.000001 else Vector3.RIGHT
	var at:=M.unpack3(answer.center)
	var spatial:bool=row.get("spatial",row.region in ["air","water"])
	var result:Dictionary={"serial":frame+1,"age":int(row.age),"origin":M.pack3(at) if spatial else M.pack(Vector2(at.x,at.y)),"heading":M.pack3(h) if spatial else M.pack(Vector2(h.x,h.y)),"fusion":true,"velocity":M.pack3(v) if spatial else M.pack(Vector2(v.x,v.y)),"form":answer.shape,"vm":row.get("fusion_code",[]).duplicate(true)}
	if answer.has("chemistry"): result.materials=answer.chemistry.sources[row.key].duplicate(true)
	if VM.inherits(result.vm): result.registers=row.get("registers",{}).duplicate(true)
	if VM.has_material(result.vm):
		var material:Dictionary=result.get("materials",row.get("materials",{}))
		var interval:int=row.get("reaction_interval",0)
		result.vm=VM.lower_material(result.vm,Chemistry.material_curves(material,interval,0,row.get("structural",false)) if interval>0 else Chemistry.Properties.properties(material))
	return result
static func valid_seed(v:Variant,age:int)->bool:
	return D.fusion_seed_valid(v,age)
