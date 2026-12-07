extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Pure bounded instruction executor. MMSpellbook component dispatch and
## Hex Casting operation-budget/continuation model adapted to a 60 Hz
## swept carrier. Replaying a canonical instruction stream is the state;
## the combat owner alone pays SP and settles effects.
const SHAPES=["ball","line","net","cloud"]
const SPEEDS={"ball":180.0,"line":192.0,"net":144.0,"cloud":108.0}
const Operations=preload("res://runtime/ecology/ecology_skill_operations.gd")
const MaterialProperties=preload("res://runtime/ecology/ecology_skill_properties.gd")
const Flow=preload("res://runtime/ecology/ecology_skill_control.gd")
const MAX_OPS:=64
const MAX_TICKS:=60
const REGISTER_METRICS={"r0":1000000,"r1":1000000,"r2":1000000,"r3":1000000,"r4":1000000,"r5":1000000,"r6":1000000,"r7":1000000}
const MOTION_PARAMS=["velocity","turn","track","acceleration","extension"]
static func integer(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and int(v)==v
static func compile(code:Variant)->Array:
	if not code is Array or code.is_empty() or code.size()>MAX_OPS: return []
	var flat:Array=[]; var cursor:=[0]
	if not expand(code,flat,cursor,0) or Flow.operations(flat).size()>MAX_OPS or Flow.work_bound(flat)>MAX_OPS: return []
	return flat
static func expand(code:Array,flat:Array,cursor:Array,depth:int)->bool:
	if depth>=Flow.MAX_NESTING_DEPTH-1 or code.is_empty() or code.size()>MAX_OPS: return false
	for row in code:
		if not row is Dictionary or not row.get("op") is String or not Operations.vm_operation(row.op): return false
		match row.op:
			"repeat":
				if row.size()!=3 or not integer(row.get("count")) or row.count<2 or row.count>4 or not row.get("body") is Array: return false
				for i in range(int(row.count)):
					if not expand(row.body,flat,cursor,depth+1): return false
			"parallel":
				if row.size()!=2 or not row.get("lanes") is Array or row.lanes.size()<2 or row.lanes.size()>4: return false
				var lanes:Array=[]; var duration:=0
				for lane in row.lanes:
					if not lane is Array: return false
					var branch:Array=[]; var waits:=[0]
					if not expand(lane,branch,waits,depth+1): return false
					lanes.append(branch); duration=maxi(duration,waits[0])
				cursor[0]+=duration
				if cursor[0]>=MAX_TICKS: return false
				flat.append({"op":"parallel","lanes":lanes})
			"while":
				if row.size()!=4 or not integer(row.get("limit")) or row.limit<1 or row.limit>8 or not row.get("body") is Array or row.body.is_empty(): return false
				var c:=Flow.condition(row.get("when"),0,extra_metrics())
				if c.is_empty(): return false
				var body:Array=[]; var waits:=[0]
				if not expand(row.body,body,waits,depth+1): return false
				cursor[0]+=int(row.limit)*waits[0]
				if cursor[0]>=MAX_TICKS: return false
				flat.append({"op":"while","when":c,"limit":int(row.limit),"body":body})
			"if","await":
				if row.size()!=(5 if row.op=="await" else 4) or not row.get("then") is Array or row.then.is_empty() or not row.get("else") is Array: return false
				var c:=Flow.condition(row.get("when"),0,extra_metrics())
				if c.is_empty(): return false
				var yes:Array=[]; var no:Array=[]; var y:=[0]; var n:=[0]
				if not expand(row.then,yes,y,depth+1): return false
				if not row.else.is_empty() and not expand(row.else,no,n,depth+1): return false
				var node:Dictionary={"op":row.op,"when":c,"then":yes,"else":no}
				cursor[0]+=maxi(y[0],n[0])
				if row.op=="await":
					if not integer(row.get("timeout")) or row.timeout<1 or row.timeout>=MAX_TICKS: return false
					node.timeout=int(row.timeout); cursor[0]+=node.timeout
				if cursor[0]>=MAX_TICKS: return false
				flat.append(node)
			"wait":
				if row.size()!=2 or not integer(row.get("ticks")) or row.ticks<1 or row.ticks>59: return false
				cursor[0]+=int(row.ticks)
				if cursor[0]>=MAX_TICKS: return false
				flat.append({"op":"wait","ticks":int(row.ticks)})
			"turn":
				if row.size()!=2 or not integer(row.get("degrees")) or row.degrees==0 or absf(row.degrees)>90 or int(row.degrees)%5!=0: return false
				flat.append({"op":"turn","degrees":int(row.degrees)})
			"velocity":
				if row.size()!=2 or not integer(row.get("percent")) or row.percent<10 or row.percent>100 or int(row.percent)%5!=0: return false
				flat.append({"op":"velocity","percent":int(row.percent)})
			"shape":
				if row.size()!=2 or row.get("form") not in SHAPES: return false
				flat.append({"op":"shape","form":row.form})
			"actuate":
				if row.size()!=2 or row.get("part") not in Operations.BODY_PARTS: return false
				flat.append({"op":"actuate","part":row.part})
			"aim":
				if row.size()!=2 or not row.get("vector") is Dictionary or row.vector.size()!=3: return false
				var vector:Dictionary={}
				for axis in ["x","y","z"]:
					var expr:=Flow.Expr.compile(row.vector.get(axis),Operations.CARRIER_METRICS.merged(extra_metrics()))
					if expr.is_empty(): return false
					vector[axis]=expr
				flat.append({"op":"aim","vector":vector})
			"track":
				if row.size()!=2 or not integer(row.get("rate")) or row.rate<1 or row.rate>10: return false
				flat.append({"op":"track","rate":int(row.rate)})
			"untrack":
				if row.size()!=1: return false
				flat.append({"op":"untrack"})
			"near":
				if row.size()!=2 or not integer(row.get("distance")) or row.distance<8 or row.distance>128: return false
				flat.append({"op":"near","distance":int(row.distance)})
			"distance":
				if row.size()!=2 or not integer(row.get("pixels")) or row.pixels<1 or row.pixels>192: return false
				flat.append({"op":"distance","pixels":int(row.pixels)})
			"accelerate":
				if row.size()!=3 or not integer(row.get("rate")) or row.rate<5 or row.rate>300 or not integer(row.get("percent")) or row.percent<10 or row.percent>100: return false
				flat.append({"op":"accelerate","rate":int(row.rate),"percent":int(row.percent)})
			"after_bounce":
				if row.size()!=2 or not integer(row.get("count")) or row.count<1 or row.count>2: return false
				flat.append({"op":"after_bounce","count":int(row.count)})
			"reflect":
				if row.size()!=2 or not integer(row.get("count")) or row.count<1 or row.count>2: return false
				flat.append({"op":"reflect","count":int(row.count)})
			"anchor","resume","contact_on","contact_off","inherit":
				if row.size()!=1: return false
				flat.append({"op":row.op})
			"remember","motion":
				if row.size()!=3: return false
				if row.op=="remember" and not REGISTER_METRICS.has(row.get("slot")): return false
				if row.op=="motion" and row.get("param") not in MOTION_PARAMS: return false
				var expr:=Flow.Expr.compile(row.get("value"),Operations.CARRIER_METRICS.merged(extra_metrics()))
				if expr.is_empty(): return false
				flat.append({"op":row.op,"slot":row.slot,"value":expr} if row.op=="remember" else {"op":row.op,"param":row.param,"value":expr})
			_: return false
		if Flow.operations(flat).size()>MAX_OPS or Flow.work_bound(flat)>MAX_OPS: return false
	return true
## Direct scalar port: AzyrGames/GodotProjectileEngine (MIT),
## projectile_direction_homing.gd, OVERRIDE branch; target binding and
## fixed step are supplied by the authoritative ecology combat owner.
static func steer(value:Vector2,projectile_position:Vector2,target_pos:Vector2,steer_speed:float,delta:float)->Vector2:
	var desired_direction:Vector2=projectile_position.direction_to(target_pos)
	var new_direction:Vector2=value.move_toward(desired_direction,steer_speed*delta)
	return new_direction.normalized() if new_direction.length_squared()>0.000001 else value
## Direct scalar port: projectile_bouncing_reflect.gd.
static func reflected(direction:Vector2,normal:Vector2)->Vector2:
	return direction.reflect(normal)*-1.0
static func reactive(code:Array)->bool:
	return Flow.operations(code).any(func(row):return row.op in ["track","untrack","near","reflect","after_bounce"] or (row.op in ["if","await","while"] and Flow.reactive(row.when)) or (row.op=="motion" and row.param=="track") or row_metrics(row).any(func(k):return k=="target_distance" or Operations.LIVE_METRICS.has(k) or Operations.MOTION_METRICS.has(k)))
static func inherits(code:Array)->bool:
	return not code.is_empty() and code[0] is Dictionary and code[0].get("op")=="inherit"
static func registers_valid(v:Variant)->bool:
	return v is Dictionary and v.keys().all(func(k):return REGISTER_METRICS.has(k) and Flow.Expr.finite_number(v[k]))
static func registers_equal(a:Dictionary,b:Dictionary)->bool:
	return a.size()==b.size() and registers_valid(a) and registers_valid(b) and a.keys().all(func(k):return b.has(k) and absf(float(a[k])-float(b[k]))<0.000001)
static func row_metrics(row:Dictionary)->Array:
	if row.has("when"): return Flow.metrics_used(row.when)
	if row.op in ["remember","motion"]: return Flow.Expr.metrics(row.value)
	if row.op=="aim":
		var keys:Array=[]
		for axis in ["x","y","z"]:
			for key in Flow.Expr.metrics(row.vector[axis]):
				if key not in keys: keys.append(key)
		return keys
	return []
static func target_at(trace:Dictionary,tick:int)->Variant:
	var list:Array=trace.get("targets",[])
	if tick>=list.size(): return null
	var xy:Array=list[tick]
	if xy.is_empty(): return null
	return Vector3(float(xy[0]),float(xy[1]),float(xy[2])) if xy.size()==3 else Vector2(float(xy[0]),float(xy[1]))
static func sample(code:Array,initial:String,origin:Vector2,heading:Vector2,age:int,trace:Dictionary={})->Dictionary:
	return sample_cached(code,initial,origin,heading,age,trace)
static func sample3(code:Array,initial:String,origin:Vector3,heading:Vector3,age:int,trace:Dictionary={})->Dictionary:
	return sample_cached(code,initial,origin,heading,age,trace)
## Pure, bounded continuation cache for default world-space sampling.
## A checkpoint is usable only with exactly the same immutable program
## and every consumed sensor/target/bounce row. A changed past observation
## invalidates it; no live effect or payment is cached.
static var sample_checkpoints:Dictionary={}
static var checkpoint_enabled:=true
static var checkpoint_hits:=0
static var checkpoint_ticks_saved:=0
static func consumed_trace(trace:Dictionary,ticks:int)->Dictionary:
	return {"targets":trace.get("targets",[]).slice(0,ticks),"sensors":trace.get("sensors",[]).slice(0,ticks),"bounces":trace.get("bounces",[]).filter(func(r):return int(r.age)<=ticks)}
static func sample_cached(code:Array,initial:String,origin:Variant,heading:Variant,age:int,trace:Dictionary)->Dictionary:
	if not checkpoint_enabled or code.is_empty():return sample_spatial(code,initial,origin,heading,age,trace)
	var end:=clampi(age,0,MAX_TICKS)
	var signature:Array=[code,initial,origin,heading]
	var key:=hash(signature)
	var bucket:Dictionary=sample_checkpoints.get(key,{})
	if bucket.is_empty() or bucket.signature!=signature:
		if sample_checkpoints.size()>=128:sample_checkpoints.clear()
		bucket={"signature":signature.duplicate(true),"states":[]};sample_checkpoints[key]=bucket
	var best:Dictionary={}
	for row in bucket.states:
		if int(row.tick)>end or (not best.is_empty() and int(row.tick)<=int(best.tick)):continue
		if row.trace==consumed_trace(trace,int(row.tick)):best=row
	if not best.is_empty():
		checkpoint_hits+=1;checkpoint_ticks_saved+=int(best.tick)
		if int(best.tick)==end:return best.state.duplicate(true)
	var checkpoint:Dictionary={}
	var result:=sample_spatial(code,initial,origin,heading,age,trace,1.0,false,Callable(),"",{},0,best,checkpoint)
	checkpoint.trace=consumed_trace(trace,end).duplicate(true)
	if bucket.states.size()>=4:bucket.states.pop_front()
	bucket.states.append(checkpoint)
	return result
## The identical instruction interpreter owns 2D and 3D continuation.
static func sample_spatial(code:Array,initial:String,origin:Variant,heading:Variant,age:int,trace:Dictionary,initial_speed:float=1.0,initial_anchor:bool=false,local_point:Callable=Callable(),initial_part:String="",initial_registers:Dictionary={},world_seek:int=0,resume:Dictionary={},capture:Variant=null,release_at:int=0)->Dictionary:
	var spatial:=origin is Vector3
	var local:=local_point.is_valid(); var phase:=0.0
	var extension:=1.0
	var part:=initial_part
	var point:Variant=local_point.call(heading,phase,extension,part) if local else origin; var form:=initial; var speed:=initial_speed; var anchored:=initial_anchor
	var sweep_from:Variant=point
	var contact_enabled:=true
	var registers:Dictionary=initial_registers.duplicate(true) if registers_valid(initial_registers) else {}
	var pc:=0; var root_task:=Flow.task_for(code); var last_heading:Variant=heading; var tracking:=0.0; var reflect_left:=0; var reflected_count:=0; var travel:=0.0; var acceleration:=0.0; var goal_speed:=1.0
	var begin:=0;var end:=clampi(age,0,180 if world_seek>0 else MAX_TICKS)
	if not resume.is_empty() and not local and world_seek==0:
		begin=int(resume.tick)
		var state:Dictionary=resume.state
		point=state.point;form=state.shape;last_heading=state.heading;anchored=state.anchored;reflect_left=int(state.reflect_left);pc=int(state.pc);travel=float(state.travel);speed=float(state.speed);reflected_count=int(state.bounces);contact_enabled=state.contact_enabled
		registers=state.registers.duplicate(true);extension=float(state.extension);part=state.part;sweep_from=state.sweep_from;acceleration=float(state.acceleration);goal_speed=float(state.goal_speed)
		tracking=float(resume.tracking);phase=float(resume.phase);root_task=resume.root_task.duplicate(true)
	for tick in range(begin,end):
		if local and release_at>0 and tick>=release_at:
			# Retain the actual endpoint, task stack, registers, steering,
			# velocity and contact gate. Only the actuator changes.
			local=false;form="ball"
		sweep_from=point
		var target:Variant=target_at(trace,tick)
		while pc<MAX_OPS:
			var task:=Flow.next_task(root_task,tick)
			if task.is_empty(): break
			var frames:Array=task.frames
			var frame:=Flow.next_frame(frames)
			if frame.is_empty() or not Flow.budget_permits(frames.size(),pc): break
			var row:Dictionary=frame.code[frame.pc]
			if row.op in ["if","await","while"]:
				var context:Dictionary={"age":tick,"travel":travel,"target_distance":point.distance_to(target) if target!=null else null,"bounces":reflected_count,"speed":speed*100.0,"height":point.z if spatial else 0.0,"anchored":1 if anchored else 0}
				context.merge(observation_context(trace,tick,point,target),true)
				context.merge(registers,true)
				context.body_part=Operations.BODY_PARTS.find(part)+1
				context.extension=extension*100.0 if local else 0.0
				var passed:=Flow.matches(row.when,context)
				if row.op=="while":
					pc+=1
					if passed and int(frame.iterations)<int(row.limit):
						frame.iterations+=1
						if not Flow.push_frame(frames,row.body): break
					else:
						frame.pc+=1; frame.iterations=0; frame.since=-1
					continue
				if row.op=="await" and not passed:
					if frame.since<0: frame.since=tick
					if tick-int(frame.since)<int(row.timeout):
						task.wake=tick+1; continue
				frame.pc+=1; frame.since=-1; pc+=1
				if not Flow.push_frame(frames,row.then if passed else row.else): break
				continue
			if row.op=="near" and (target==null or point.distance_to(target)>float(row.distance)):
				task.wake=tick+1; continue
			# GodotProjectileEngine LIFE_DISTANCE threshold, with PC as the one-shot trigger.
			if row.op=="distance" and travel<float(row.pixels):
				task.wake=tick+1; continue
			if row.op=="after_bounce" and reflected_count<int(row.count):
				task.wake=tick+1; continue
			pc+=1; frame.pc+=1; frame.since=-1
			match row.op:
				"wait": task.wake=tick+int(row.ticks)
				"parallel":
					for lane in row.lanes: task.children.append(Flow.task_for(lane))
				"turn":
					last_heading=last_heading.rotated(Vector3.BACK,deg_to_rad(float(row.degrees))) if spatial else last_heading.rotated(deg_to_rad(float(row.degrees)))
				"velocity":
					speed=float(row.percent)/100.0; acceleration=0.0
				"accelerate":
					acceleration=float(row.rate)/100.0; goal_speed=float(row.percent)/100.0
				"shape": form=row.form
				"actuate":
					if not local: contact_enabled=false; anchored=true
					elif part!=row.part:
						# A different limb starts from its own resting surface.
						# Do not sweep the gap between separate appendages.
						part=row.part; phase=0.0; point=local_point.call(last_heading,phase,extension,part); sweep_from=point
				"anchor": anchored=true
				"resume": anchored=false
				"contact_on": contact_enabled=true
				"contact_off": contact_enabled=false
				"track": tracking=float(row.rate)
				"untrack": tracking=0.0
				"reflect": reflect_left=mini(int(row.count),2-reflected_count)
				"aim":
					var context:Dictionary={"age":tick,"travel":travel,"target_distance":point.distance_to(target) if target!=null else null,"bounces":reflected_count,"speed":speed*100.0,"height":point.z if spatial else 0.0,"anchored":1 if anchored else 0,"body_part":Operations.BODY_PARTS.find(part)+1,"extension":extension*100.0 if local else 0.0}
					context.merge(observation_context(trace,tick,point,target),true); context.merge(registers,true)
					var values:Array=[]
					for axis in ["x","y","z"]: values.append(Flow.Expr.evaluate(row.vector[axis],context))
					# The existing swept movement owner still advances the
					# point; a vector expression sets direction, never position.
					if values.has(null) or (not spatial and absf(float(values[2]))>0.000001):
						contact_enabled=false; anchored=true
					else:
						var direction:Variant=Vector3(values[0],values[1],values[2]) if spatial else Vector2(values[0],values[1])
						if direction.length_squared()<0.000001: contact_enabled=false; anchored=true
						else: last_heading=direction.normalized(); tracking=0.0
				"remember","motion":
					var context:Dictionary={"age":tick,"travel":travel,"target_distance":point.distance_to(target) if target!=null else null,"bounces":reflected_count,"speed":speed*100.0,"height":point.z if spatial else 0.0,"anchored":1 if anchored else 0}
					context.merge(observation_context(trace,tick,point,target),true); context.merge(registers,true)
					context.body_part=Operations.BODY_PARTS.find(part)+1
					context.extension=extension*100.0 if local else 0.0
					var value:Variant=Flow.Expr.evaluate(row.value,context)
					if row.op=="remember":
						if value==null: registers.erase(row.slot)
						else: registers[row.slot]=value
					elif value==null:
						contact_enabled=false; anchored=true
					else:
						match row.param:
							"velocity": speed=clampf(float(value),10.0,100.0)/100.0; acceleration=0.0
							"turn":
								var angle:=deg_to_rad(clampf(float(value),-90.0,90.0))
								last_heading=last_heading.rotated(Vector3.BACK,angle) if spatial else last_heading.rotated(angle)
							"track": tracking=clampf(float(value),0.0,10.0)
							"acceleration": acceleration=clampf(float(value),0.0,300.0)/100.0; goal_speed=1.0
							"extension":
								if local: extension=clampf(float(value),0.0,100.0)/100.0
								else: contact_enabled=false; anchored=true
		if world_seek>0 and tick>=int(trace.get("seek_start",0)): tracking=float(world_seek)
		if tracking>0.0 and target!=null and point.distance_to(target)>=1.0:
			if spatial:
				var next:Vector3=last_heading.move_toward(point.direction_to(target),tracking/60.0)
				if next.length_squared()>0.000001: last_heading=next.normalized()
			else: last_heading=steer(last_heading,point,target,tracking,1.0/60.0)
		if not anchored:
			# GodotProjectileEngine ProjectileSpeedAcceleration scalar port.
			if acceleration>0.0: speed=move_toward(speed,goal_speed,acceleration/60.0)
			var bounced:=false
			for row in trace.get("bounces",[]):
				if int(row.age)!=tick+1 or reflect_left<=0: continue
				var normal:Variant=Vector3(float(row.normal[0]),float(row.normal[1]),float(row.normal[2])) if spatial else Vector2(float(row.normal[0]),float(row.normal[1]))
				last_heading=last_heading.bounce(normal) if spatial else reflected(last_heading,normal); reflect_left-=1; reflected_count+=1; bounced=true; break
			if not bounced:
				if local:
					phase+=speed
					var next_point:Variant=local_point.call(last_heading,phase,extension,part)
					travel+=point.distance_to(next_point); point=next_point
				else:
					var step:Variant=last_heading*float(SPEEDS[form])*speed/60.0
					point+=step; travel+=step.length()
	var result:Dictionary={"point":point,"shape":form,"heading":last_heading,"anchored":anchored,"reflect_left":reflect_left,"pc":pc,"travel":travel,"speed":speed,"bounces":reflected_count,"contact_enabled":contact_enabled,"registers":registers,"extension":extension,"part":part,"sweep_from":sweep_from,"acceleration":acceleration,"goal_speed":goal_speed}
	if release_at>0 and end<=release_at:result.contact_enabled=false
	if capture is Dictionary:
		capture.merge({"tick":end,"state":result.duplicate(true),"root_task":root_task.duplicate(true),"tracking":tracking,"phase":phase},true)
	return result
## A completed nonreactive world carrier continues with its final velocity
## and acceleration. This is the closed-form sum of the very same 60 Hz
## move_toward integration, not a second movement or energy owner.
static func coast(st:Dictionary,ticks:int)->Dictionary:
	if ticks<=0 or st.anchored: return st
	var speed:float=st.speed; var step:float=st.acceleration/60.0
	var goal:float=st.goal_speed; var sum:float=speed*ticks
	if step>0.0:
		var n:=mini(ticks,maxi(0,ceili(absf(goal-speed)/step)-1))
		sum=speed*n+signf(goal-speed)*step*n*(n+1)/2.0+goal*(ticks-n)
		st.speed=move_toward(speed,goal,step*ticks)
	var distance:=sum*float(SPEEDS[st.shape])/60.0
	st.point+=st.heading*distance; st.travel+=distance
	return st
static func canonical(code:Variant)->bool:
	var compiled:=compile(code)
	return not compiled.is_empty() and JSON.stringify(JSON.parse_string(JSON.stringify(compiled)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(code)),"",true)

static func trace_shape(trace:Variant,age:int)->bool:
	if not trace is Dictionary or trace.size()!=(3 if trace.has("locks") else 2)+(1 if trace.has("sensors") else 0) or not trace.get("targets") is Array or trace.targets.size()!=age or age<0 or age>MAX_TICKS or not trace.get("bounces") is Array or trace.bounces.size()>2: return false
	if trace.has("locks"):
		if not trace.locks is Array or trace.locks.size()!=age or not trace.locks.all(func(uid):return uid is String and not uid.is_empty()): return false
	for xy in trace.targets:
		if not xy is Array or xy.size()!=2: return false
		for x in xy:
			if not (x is int or x is float) or not is_finite(float(x)) or absf(float(x))>Coordinates.MAX_COORD: return false
	var last:=0
	for b in trace.bounces:
		if not b is Dictionary or b.size()!=4 or not integer(b.get("age")) or b.age<=last or b.age>age or not normal_valid(b.get("normal")) or not b.get("cell") is Array or b.cell.size()!=2 or not b.cell.all(func(v):return integer(v) and v>=0 and v<=192) or not b.get("extent") is Array or b.extent.size()!=2: return false
		for x in b.extent:
			if not (x is int or x is float) or not is_finite(float(x)) or x<=0 or x>128: return false
		last=int(b.age)
	return true

static func normal_valid(n:Variant)->bool:
	return n is Array and n.size()==2 and n.all(func(x):return integer(x) and absf(float(x))<=1) and absf(float(n[0]))+absf(float(n[1]))==1.0

## Material predicates are immutable for the lifetime of one physical
## segment. Lower them against the actual source descriptor at release,
## and again against the new descriptor at collision/relaunch. This
## keeps the native replay/trace language unchanged and verifiable.
static func material_predicate(g:Dictionary)->bool:
	return Flow.metrics_used(g).any(func(k):return MaterialProperties.LIMITS.has(k))
static func has_material(code:Array)->bool:
	return Flow.operations(code).any(func(row):return row_metrics(row).any(func(k):return MaterialProperties.LIMITS.has(k)))
static func lower_guard(g:Dictionary,properties:Dictionary)->Dictionary:
	if g.op in ["all","any"]: return {"op":g.op,"items":g.items.map(func(x):return lower_guard(x,properties))}
	if g.op=="not": return {"op":"not","item":lower_guard(g.item,properties)}
	if g.has("left"):
		return {"op":g.op,"left":Flow.Expr.substitute(g.left,properties),"right":Flow.Expr.substitute(g.right,properties)}
	if not MaterialProperties.LIMITS.has(g.get("metric")): return g
	if properties.get(g.metric) is Dictionary:
		return {"op":g.op,"left":properties[g.metric].duplicate(true),"right":{"const":float(g.value)}}
	# Native VM elapsed time is always 0..60. The existing legal age
	# comparison represents a constant without adding a new opcode.
	return {"op":"gte","metric":"age","value":0 if Flow.matches(g,properties) else 180}
static func lower_material(code:Array,properties:Dictionary)->Array:
	if not has_material(code): return code
	var out:=code.duplicate(true)
	for row in Flow.operations(out):
		if row.has("when"): row.when=lower_guard(row.when,properties)
		if row.op in ["remember","motion"]: row.value=Flow.Expr.substitute(row.value,properties)
		if row.op=="aim":
			for axis in ["x","y","z"]: row.vector[axis]=Flow.Expr.substitute(row.vector[axis],properties)
	return out

## Read only the declared live observations, and derive relative motion
## from the existing target trace. No independent perception simulation.
static func has_contact_window(code:Array)->bool:
	return Flow.operations(code).any(func(x):return x.op in ["contact_on","contact_off"])
static func extra_metrics()->Dictionary:
	return MaterialProperties.LIMITS.merged(Operations.LIVE_METRICS).merged(Operations.MOTION_METRICS).merged(REGISTER_METRICS)
static func live_keys(code:Array)->Array:
	var keys:Array=[]
	for row in Flow.operations(code):
		for k in row_metrics(row):
			if Operations.LIVE_METRICS.has(k) and k not in keys: keys.append(k)
	keys.sort()
	return keys
static func record_sensors(w,a:Dictionary,b:Dictionary,code:Array,tr:Dictionary)->void:
	var keys:=live_keys(code)
	if keys.is_empty(): return
	if not tr.has("sensors"): tr.sensors=[]
	if tr.sensors.size()<tr.targets.size():
		tr.sensors.append(Operations.live_sample(w,a,b,keys))
static func sensors_valid(code:Array,tr:Dictionary,age:int)->bool:
	var keys:=live_keys(code)
	if keys.is_empty(): return not tr.has("sensors")
	if not tr.get("sensors") is Array or tr.sensors.size()!=age: return false
	return tr.sensors.all(func(row):return Operations.valid_sample(row,keys))
static func observation_context(tr:Dictionary,tick:int,point:Variant,target:Variant)->Dictionary:
	var rows:Array=tr.get("sensors",[])
	var out:Dictionary=rows[tick].duplicate() if tick>=0 and tick<rows.size() else {}
	if target==null: return out
	var delta:Variant=target-point
	out.target_dx=delta.x; out.target_dy=delta.y; out.target_dz=delta.z if target is Vector3 else 0.0
	out.target_elevation=absf(target.z-point.z) if target is Vector3 else 0.0
	if tick<=0: return out
	var before:Variant=target_at(tr,tick-1)
	if before==null: return out
	var velocity:Variant=(target-before)*60.0
	out.target_vx=clampf(velocity.x,-200.0,200.0); out.target_vy=clampf(velocity.y,-200.0,200.0); out.target_vz=clampf(velocity.z,-200.0,200.0) if target is Vector3 else 0.0
	out.target_speed=minf(200.0,before.distance_to(target)*60.0)
	# 200 is neutral; approaching is >200, retreating is <200.
	out.closing_speed=clampf(200.0+(point.distance_to(before)-point.distance_to(target))*60.0,0,400)
	return out
static func sensor_prefix(old:Dictionary,now:Dictionary)->bool:
	if old.has("sensors")!=now.has("sensors"): return false
	if not old.has("sensors"): return true
	return old.sensors.size()<=now.sensors.size() and JSON.stringify(old.sensors,"",true)==JSON.stringify(now.sensors.slice(0,old.sensors.size()),"",true)

static func same_code(a:Array,b:Array)->bool:
	# The saved VM contains JSON floats; lowering adds integer constants.
	# Compare compiled semantics instead of their host numeric spelling.
	if a.is_empty() or b.is_empty(): return a.is_empty() and b.is_empty()
	var first:=compile(a); var second:=compile(b)
	return not first.is_empty() and not second.is_empty() and first==second
