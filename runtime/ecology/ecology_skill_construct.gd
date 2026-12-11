extends RefCounted
## Construct geometry and sensory range share the paid world-field owner.
const MAX_WIDTH:=24
const MAX_LENGTH:=192
static func bounded(v:Variant,lo:int,hi:int)->bool:
	return (v is int or v is float) and is_finite(float(v)) and v==floor(float(v)) and v>=lo and v<=hi
static func compile(v:Variant)->Dictionary:
	if not v is Dictionary or v.get("mode") not in ["free","tether"] or not bounded(v.get("sense"),32,192) or not bounded(v.get("width"),3,MAX_WIDTH):return {}
	var out:Dictionary={"mode":str(v.mode),"sense":int(v.sense),"width":int(v.width)}
	var extra:=0
	if v.has("behavior"):
		var b:Variant=v.behavior
		if v.mode!="free" or not b is Dictionary or b.size()!=2 or b.get("mode") not in ["seek","orbit","guard","return"] or not bounded(b.get("radius"),16,128):return {}
		out.behavior={"mode":str(b.mode),"radius":int(b.radius)};extra+=1
	if v.has("support"):
		if v.mode!="free" or not v.support is bool or not v.support:return {}
		out.support=true;extra+=1
	if v.has("form"):
		var form:Variant=v.form
		if v.mode!="free" or not form is String or form.length()>32 or not visual_form(form):return {}
		out.form=form;extra+=1
	if v.mode=="free":return out if v.size()==3+extra else {}
	if v.has("mechanics"):
		var m:Variant=v.mechanics
		if not m is Dictionary or m.size()!=3+(1 if m.has("force") else 0) or not bounded(m.get("stiffness"),10,100) or not bounded(m.get("elasticity"),0,30) or not bounded(m.get("strength"),5,192):return {}
		out.mechanics={"stiffness":int(m.stiffness),"elasticity":int(m.elasticity),"strength":int(m.strength)};extra+=1
		if m.has("force"):
			if not bounded(m.force,-100,100) or m.force==0:return {}
			out.mechanics.force=int(m.force)
	if v.size()!=6+extra or not bounded(v.get("length"),32,MAX_LENGTH) or not bounded(v.get("segments"),2,8) or not bounded(v.get("bend"),-80,80):return {}
	out.length=int(v.length);out.segments=int(v.segments);out.bend=int(v.bend)
	return out
static func policy(p:Dictionary)->Dictionary:return p.get("delivery",{}).get("construct",{})
## The existing atlas is a presentation reference, never a species spawn,
## a source of abilities, or a new physics owner.
static func visual_form(id:String)->bool:
	if id.is_empty() or not id.is_valid_identifier():return false
	var profiles=preload("res://runtime/ecology/ecology_profiles.gd")
	return profiles.FAMILY.has(id) and FileAccess.file_exists("res://runtime/ecology/data/"+profiles.asset_group(id)+id+".png")
static func tether(p:Dictionary)->bool:return policy(p).get("mode")=="tether"
static func sense(p:Dictionary)->float:return float(policy(p).get("sense",192))
static func width_shape(p:Dictionary,fallback:String)->String:
	return fallback if policy(p).is_empty() else "attached:"+str(int(policy(p).width)*100)
static func permits(p:Dictionary)->bool:
	if policy(p).is_empty():return true
	var c:=compile(policy(p));var d:Dictionary=p.get("delivery",{})
	return not c.is_empty() and p.get("carrier") in ["ball","line","net","cloud"] and d.get("world",false) and d.get("detach",false) and d.get("drift",false) and d.has("seek") and not d.get("fuse",false) and not p.has("split") and not p.has("formation") and not p.get("coalesce",false) and not p.get("materialize",false) and not p.get("payload",[]).is_empty()
static func surcharge(p:Dictionary)->int:
	var c:=policy(p)
	if c.is_empty():
		var total:=0
		for lane in p.get("split",[]):total+=surcharge(lane)
		return total
	var price:=int(c.width)*12+int(c.sense)*2+(int(c.length)*3+int(c.segments)*25+absi(int(c.bend))*2 if c.mode=="tether" else 240)
	if c.has("mechanics"):price+=int(c.mechanics.stiffness)*2+int(c.mechanics.elasticity)*3+int(c.mechanics.strength)*3
	if c.get("mechanics",{}).has("force"):price+=absi(int(c.mechanics.force))*4
	if c.has("behavior"):price+=int(c.behavior.radius)*2+120
	if c.get("support",false):price+=int(c.width)*int(c.width)*2
	return price
## Contact transport is another application of the existing field sweep.
## No passenger registry, no new movement clock, no synthetic creature.
static func load_capacity(p:Dictionary)->float:
	var c:=policy(p)
	return pow(float(c.get("width",0)),2.0)*0.2 if c.get("support",false) else 0.0
static func carry_contact(w,p:Dictionary,a:Dictionary,from:Vector3,to:Vector3)->bool:
	var capacity:=load_capacity(p)
	if capacity<=0.0 or a.is_empty() or not w.Profiles.mobile(a) or a.energy<=0 or a.attached!="" or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.duel_of(a.uid)!="":return false
	var at:Vector3=w.Motor.point3(w,a)
	if absf(at.z-from.z)>0.01 or absf(to.z-from.z)>0.01 or from.distance_to(at)>float(policy(p).width) or w.Profiles.Size.mass_kg(w,a)>capacity:return false
	var delta:=Vector2(to.x-from.x,to.y-from.y)
	if delta.length()<=0.001 or delta.length()>w.Motor.TEST_MAX_PX*w.Motor.DT+0.001:return false
	return w.Motor.move(w,a,w.Motor.point(a)+delta)
static func curve_raw(root:Vector3,tip:Vector3,c:Dictionary)->Array[Vector3]:
	var delta:=tip-root;var control:Vector3=(root+tip)*0.5+Vector3(-delta.y,delta.x,0.0)*float(c.bend)/100.0
	var points:Array[Vector3]=[]
	for i in range(int(c.segments)+1):
		var t:=float(i)/float(c.segments)
		points.append(root.lerp(control,t).lerp(control.lerp(tip,t),t))
	return points
static func length(points:Array[Vector3])->float:
	var n:=0.0
	for i in range(1,points.size()):n+=points[i-1].distance_to(points[i])
	return n
static func mechanical_state(root:Vector3,goal:Vector3,c:Dictionary)->Dictionary:
	var rest:=float(c.length)
	var span:=length(curve_raw(root,goal,c))
	var m:Dictionary=c.get("mechanics",{})
	var limit:=rest*(1.0+float(m.get("elasticity",0))/100.0)
	var tension:=maxf(0.0,span-rest)*float(m.get("stiffness",0))/100.0
	return {"tip":root.lerp(goal,minf(1.0,limit/maxf(0.001,span))),"tension":tension,"extension":minf(span,limit),"broken":not m.is_empty() and tension>float(m.get("strength",0))+0.001}
static func tip(root:Vector3,goal:Vector3,c:Dictionary)->Vector3:
	return mechanical_state(root,goal,c).tip
## Genuine recorded perception becomes a steering goal, never new energy.
static func steering_goal(origin:Vector3,sample:Array,c:Dictionary,step:int)->Array:
	var b:Dictionary=c.get("behavior",{})
	if b.is_empty() or b.mode=="seek":return sample
	var observed:=Vector3.ZERO
	if sample.size()==3:observed=Vector3(float(sample[0]),float(sample[1]),float(sample[2]))
	if b.mode=="return" and not sample.is_empty():return sample
	if b.mode=="guard" and not sample.is_empty() and observed.distance_to(origin)<=float(b.radius):return sample
	var goal:=origin
	if b.mode=="orbit" and not sample.is_empty():
		var phase:=float(step)*0.10
		goal=observed+Vector3(cos(phase),sin(phase),0)*float(b.radius)
	return [goal.x,goal.y,goal.z]
static func points(root:Vector3,goal:Vector3,c:Dictionary)->Array[Vector3]:return curve_raw(root,tip(root,goal,c),c)
static func xy(v:Vector3)->Vector2:return Vector2(v.x,v.y)
static func contact(w,b:Dictionary,target:Vector3,curve:Array[Vector3],width:String)->bool:
	for i in range(1,curve.size()):
		var from:Vector3=curve[i-1];var to:Vector3=curve[i]
		if absf(target.z-from.z)>w.SpatialMotion.volume(b).z+float(w.Realtime.Carrier.spec(width).width):continue
		if w.Realtime.Carrier.fraction(b,xy(from),xy(to),xy(target),width)>=0:return true
	return false
static func clear(w,curve:Array[Vector3],width:String)->bool:
	for i in range(1,curve.size()):
		if w.Realtime.Carrier.terrain_fraction(w,xy(curve[i-1]),xy(curve[i]),width)>=0:return false
	return true
## A paid contact can transmit an impulse along the tether. Positive pulls,
## negative pushes. One pulse has one displacement budget; no extra body,
## independent constraint solver, or free repeated hits.
static func force(p:Dictionary)->int:return int(policy(p).get("mechanics",{}).get("force",0))
static func force_destination(w,p:Dictionary,b:Dictionary,root:Vector3,at:Vector3,share:int)->Vector2:
	var pos:=xy(at);var direction:=xy(root)-pos
	var signed:=force(p)
	if signed==0 or direction.length()<0.001:return pos
	var distance:float=minf(w.Motor.TEST_MAX_PX*w.Motor.DT,w.Profiles.Size.impulse_response(b,8.0*absf(signed)*float(share)/10000.0,w.Profiles.get_profile(b)))
	if signed>0:distance=minf(distance,direction.length())
	return w.Motor.unpack(w.Motor.pack(pos+direction.normalized()*distance*signf(signed)))
