extends RefCounted
## Scalar adaptation of alogos PTC2 (Apache-2.0): select a random pending
## nonterminal, filter by minimum remaining terminal expansion cost,
## expand a randomly selected feasible production. No Python runtime.
## PyshGP (MIT) per-gene addition/deletion and typed subtree replacement.
## Native compiler and skill journal remain the only authority.
const Operations=preload("res://runtime/ecology/ecology_skill_operations.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Grid=preload("res://runtime/ecology/ecology_skill_grid.gd")
const MIN_COST={"seq":2,"op":1}
static func productions(symbol:String)->Array:
	if symbol=="seq": return [{"kind":"single","children":["op"]},{"kind":"sequence","children":["op","seq"]}]
	return [{"kind":"primitive","children":[]},{"kind":"if","children":["seq","seq"]},{"kind":"while","children":["seq"]},{"kind":"await","children":["seq","seq"]}]
static func grow(rng:RandomNumberGenerator,budget:int,symbol:String="seq")->Dictionary:
	var root:Dictionary={"symbol":symbol}
	var pending:Array=[root]; var expansions:=0
	while not pending.is_empty():
		var node:Dictionary=pending.pop_at(rng.randi_range(0,pending.size()-1))
		var reserved:=0
		for other in pending: reserved+=int(MIN_COST[other.symbol])
		var feasible:Array=[]
		for rule in productions(node.symbol):
			var cost:=1
			for child in rule.children: cost+=int(MIN_COST[child])
			if expansions+reserved+cost<=budget: feasible.append(rule)
		if feasible.is_empty(): return {}
		var choice:Dictionary=feasible[rng.randi_range(0,feasible.size()-1)]
		node.kind=choice.kind; node.children=[]
		for child in choice.children:
			var n:Dictionary={"symbol":child}; node.children.append(n); pending.append(n)
		expansions+=1
	return root
static func pick(rng:RandomNumberGenerator,values:Array)->Variant:
	return values[rng.randi_range(0,values.size()-1)]
static func condition(rng:RandomNumberGenerator)->Dictionary:
	var metric:String=pick(rng,Operations.GRAMMAR_THRESHOLDS.keys())
	return {"op":pick(rng,["gte","lte"]),"metric":metric,"value":pick(rng,Operations.GRAMMAR_THRESHOLDS[metric])}
static func primitive(rng:RandomNumberGenerator,forms:Array)->Dictionary:
	return Operations.sample_vm(rng,forms)
static func decode(tree:Dictionary,rng:RandomNumberGenerator,forms:Array)->Array:
	if tree.is_empty(): return []
	var children:Array=tree.children
	match tree.kind:
		"single": return decode(children[0],rng,forms)
		"sequence": return decode(children[0],rng,forms)+decode(children[1],rng,forms)
		"primitive": return [primitive(rng,forms)]
		"if","await":
			var row:Dictionary={"op":tree.kind,"when":condition(rng),"then":decode(children[0],rng,forms),"else":decode(children[1],rng,forms)}
			if tree.kind=="await": row.timeout=rng.randi_range(1,4)
			return [row]
		"while": return [{"op":"while","when":condition(rng),"limit":rng.randi_range(1,3),"body":decode(children[0],rng,forms)}]
	return []
static func collect(code:Array,lists:Array)->void:
	lists.append(code)
	for row in code:
		if row.op in ["if","await"]: collect(row.then,lists); collect(row.else,lists)
		elif row.op=="while": collect(row.body,lists)
		elif row.op=="parallel":
			for lane in row.lanes: collect(lane,lists)
static func vary(rng:RandomNumberGenerator,parent:Array,other:Array,forms:Array,budget:int)->Array:
	var code:Array=parent.duplicate(true); var lists:Array=[]; collect(code,lists)
	var target:Array=pick(rng,lists)
	if target.is_empty(): target.append(primitive(rng,forms))
	else:
		var i:=rng.randi_range(0,target.size()-1)
		match rng.randi_range(0,3):
			0: target.remove_at(i) # PyshGP deletion
			1: target.insert(i,primitive(rng,forms)) # PyshGP addition
			2:
				var graft:=decode(grow(rng,maxi(2,budget/2)),rng,forms)
				target.remove_at(i)
				for j in range(graft.size()): target.insert(i+j,graft[j])
			3:
				var subtrees:Array=[]; collect(other,subtrees)
				var nonempty:=subtrees.filter(func(x):return not x.is_empty())
				if not nonempty.is_empty():
					var donor:Array=pick(rng,nonempty)
					target[i]=pick(rng,donor).duplicate(true)
	if code.is_empty(): code.append(primitive(rng,forms))
	return VM.compile(code)
static func descriptor(p:Dictionary)->Array:
	var ops:=VM.Flow.operations(p.get("vm",[]))
	for child in p.get("split",[]): ops.append_array(VM.Flow.operations(child.get("vm",[])))
	var reactive:=ops.filter(func(x):return x.op in ["track","near","if","await","while","reflect"]).size()
	return [float(ops.size())/VM.MAX_OPS,float(reactive)/maxi(1,ops.size()),float(p.get("split",[]).size())/20.0,float(p.mix.size())/18.0,float(p.get("payload",[]).size())/20.0,float(maxi(0,["body_contact","part_contact","self_boost","self_heal","barrier","sound","area","self_morph","copy","transform"].find(p.carrier)+1))/10.0]
static func novelty(p:Dictionary,known:Array)->float:
	if known.is_empty(): return 1.0
	var d:=descriptor(p); var closest:=10.0
	for other in known:
		var q:=descriptor(other); var n:=0.0
		for i in range(d.size()): n+=absf(d[i]-q[i])
		closest=minf(closest,n)
	return closest
static func partition(rng:RandomNumberGenerator,n:int)->Array:
	var values:Array=[]; var remaining:=20
	for i in range(n):
		var v:=remaining if i==n-1 else rng.randi_range(1,remaining-(n-i-1))
		values.append(v*5); remaining-=v
	return values
static func mixture_width(rng:RandomNumberGenerator,elements:Array)->int:
	# Preserve cheap small experiments while permitting every known element.
	var local:=RandomNumberGenerator.new(); local.seed=rng.state
	if elements.size()>3 and local.randf()<0.35: return local.randi_range(4,elements.size())
	return rng.randi_range(1,mini(3,elements.size()))
static func build(rng:RandomNumberGenerator,w,a:Dictionary,P,budget:int,parents:Array,root:String="")->Dictionary:
	var bases:Array=Operations.known_roots(w,a,P).filter(func(move):return P.ranged(move))
	if bases.is_empty(): return {}
	var base:String=pick(rng,bases) if root=="" else root; var forms:Array=[]
	for form in VM.SHAPES:
		if base==P.Capability.ID:
			if form in P.Capability.Profiles.get_profile(a).techniques: forms.append(form)
		elif form==P.FORMS[base] or P.shape_known(a,form): forms.append(form)
	if forms.is_empty(): return {}
	var elements:Array=P.energy_types(w,a).duplicate()
	if base==P.Capability.ID: elements=P.energy_types(w,a)
	if elements.is_empty(): return {}
	elements.sort()
	var count:=mixture_width(rng,elements)
	var mix:Dictionary={}; var weights:=partition(rng,count)
	for i in range(count):
		var index:=rng.randi_range(0,elements.size()-1)
		mix[elements.pop_at(index)]=weights[i]
	var p:Dictionary={"base":base,"carrier":pick(rng,forms),"mix":mix}
	var code:=decode(grow(rng,budget),rng,forms)
	if not parents.is_empty() and rng.randf()<0.45:
		var parent:Dictionary=pick(rng,parents)
		var second:Dictionary=pick(rng,parents)
		if not parent.get("vm",[]).is_empty(): code=vary(rng,parent.vm,second.get("vm",[]),forms,budget)
	# Each node came from the grammar, not a prewritten recipe. Native
	# compiler rejects impossible combinations, not the research module.
	var canonical:=VM.compile(code)
	if canonical.is_empty(): return {}
	p.vm=canonical
	var payload:Array=[{"kind":"damage","share":100}]
	var available:Array=[]
	for kind in P.Payload.TECHNIQUES:
		for technique in P.Payload.TECHNIQUES[kind]:
			var row:Dictionary={"kind":kind,"share":100,"technique":technique}
			if P.Payload.knows(w,a,p,[row]): available.append(row)
	if not available.is_empty() and rng.randf()<0.65:
		var extra:Dictionary=pick(rng,available).duplicate()
		extra.share=int(pick(rng,[20,30,40,50])); payload[0].share=100-int(extra.share)
		if rng.randf()<0.5: extra.when=condition(rng)
		payload.append(extra)
	p.payload=payload
	if budget>=10 and rng.randf()<0.35:
		p.coalesce=true; p.multi=true
		var n:=rng.randi_range(2,4); var shares:=partition(rng,n); var rows:Array=[]
		for i in range(n):
			var child:=decode(grow(rng,maxi(2,budget/2)),rng,forms)
			rows.append({"angle":i*10,"share":shares[i],"vm":child})
		p.split=rows
		if rng.randf()<0.5: p.couple=true
	return P.compile(p)
## Scalar quality-diversity archive. Real paid journal trials provide
## the objective; no synthetic simulated hits or novelty-as-mastery.
## Uniform sampling over occupied cells follows pyribs sample_elites.
static func archive(w,a:Dictionary,P,records:Dictionary,elites:Dictionary)->Dictionary:
	var cells:Dictionary={}; var family_cells:Dictionary={}
	var efficiency:Dictionary={}
	for e in elites.values():
		var k:String=P.recipe_key(e.solution.recipe)
		efficiency[k]=maxf(float(efficiency.get(k,0.0)),float(e.objective))
	var keys:Array=records.keys(); keys.sort()
	for key in keys:
		var record:Dictionary=records[key]; var p:Dictionary=record.recipe
		if int(record.trials)<=0 or int(record.hits)<=0 or not P.knows(w,a,p): continue
		var d:=descriptor(p)
		var objective:=float(record.hits)/float(record.trials)+minf(1.0,float(efficiency.get(key,0.0)))
		# The original scalar grid is capped at 256 cells. Partition by
		# operation family rather than inflating its dimensional budget.
		var family:=Operations.family(P,p)
		if not family_cells.has(family): family_cells[family]={}
		Grid.add_single(family_cells[family],{"recipe":p,"trials":int(record.trials),"hits":int(record.hits),"serial":int(record.last_serial)},objective,d.slice(0,5),[4,4,4,2,2],[0,0,0,0,0],[1,1,1,1,1])
	for family in family_cells:
		for key in family_cells[family]: cells[family+":"+key]=family_cells[family][key]
	return cells
static func propose(w,a:Dictionary,P,records:Dictionary,elites:Dictionary)->Dictionary:
	var known:Array=[]
	for r in records.values(): known.append(r.recipe)
	var parents:Array=[]
	var cells:=archive(w,a,P,records,elites)
	var occupied:Array=cells.keys(); occupied.sort()
	for key in occupied: parents.append(cells[key].solution.recipe)
	var rng:=RandomNumberGenerator.new()
	# Local deterministic exploration does not advance the world RNG
	# during wants_research queries or change on save/reload.
	var keys:Array=records.keys(); keys.sort()
	rng.seed=hash(str(a.personal_id)+":"+JSON.stringify(keys)+":"+str(a.get("skill_research",{}).get("last_serial",0)))
	var smart:=clampf(float(a.contest.get("smart",0))/255.0,0.0,1.0)
	var budget:=6+roundi(smart*10.0)
	var trials:=10+roundi(smart*10.0)
	var best:Dictionary={}; var best_score:=-1.0
	for i in range(trials):
		var p:=build_any(rng,w,a,P,budget,parents) if not records.is_empty() and i%3==0 else build(rng,w,a,P,budget,parents)
		if p.is_empty(): p=build_any(rng,w,a,P,budget,parents)
		if p.is_empty() or records.has(P.recipe_key(p)) or not P.knows(w,a,p): continue
		var score:=novelty(p,known)+rng.randf()*0.15
		if score>best_score: best=p; best_score=score
	# Separate exploration and evidence-guided exploitation. Use only
	# genuinely successful journal entries as parents; unknown offspring
	# start with zero mastery. Failed neighboring experiments lower ranking.
	if not parents.is_empty() and not records.is_empty():
		var optimize:=RandomNumberGenerator.new(); optimize.seed=rng.state
		var improved:=feedback_candidate(optimize,w,a,P,records,cells,8)
		if not improved.is_empty() and (int(a.get("skill_research",{}).get("trials",0))>=12 or optimize.randf()<0.55): return improved
	return best
static func project_mix(types:Array,values:Array)->Dictionary:
	if types.is_empty() or types.size()!=values.size(): return {}
	var total:=0.0
	for v in values: total+=maxf(0.0,float(v))
	if total<=0.000001: return {}
	var mix:Dictionary={}; var remainder:Array=[]; var used:=0
	for i in range(types.size()):
		var units:=20.0*maxf(0.0,float(values[i]))/total; var whole:=floori(units)
		used+=whole; mix[types[i]]=whole*5; remainder.append({"i":i,"fraction":units-whole})
	remainder.sort_custom(func(a,b):return a.fraction>b.fraction or (a.fraction==b.fraction and a.i<b.i))
	for j in range(20-used): mix[types[remainder[j].i]]+=5
	for t in types:
		if mix[t]==0: mix.erase(t)
	return mix
static func feedback_candidate(rng:RandomNumberGenerator,w,a:Dictionary,P,records:Dictionary,cells:Dictionary,attempts:int)->Dictionary:
	var parents:Array=cells.values().filter(func(x):return x.solution.hits>0 and x.solution.trials>0 and records.has(P.recipe_key(x.solution.recipe)))
	if parents.is_empty(): return {}
	var best:Dictionary={}; var highest:=-INF
	for i in range(attempts):
		var first:Dictionary=pick(rng,parents); var second:Dictionary=pick(rng,parents)
		var p:Dictionary=first.solution.recipe.duplicate(true); var q:Dictionary=second.solution.recipe
		var types:Array=P.energy_types(w,a).duplicate()
		if P.Capability.internal(p.base): types=P.energy_types(w,a)
		types.sort()
		var x:Array=types.map(func(t):return float(p.mix.get(t,0))/100.0)
		var y:Array=types.map(func(t):return float(q.mix.get(t,0))/100.0)
		var new_mix:=project_mix(types,Grid.iso_line(rng,x,y))
		if not new_mix.is_empty(): p.mix=new_mix
		if p.has("vm") and rng.randf()<0.5:
			var forms:Array=[] if P.melee(p.base) else VM.SHAPES.filter(func(f):return P.shape_known(a,f))
			var code:=vary(rng,p.vm,q.get("vm",[]),forms,10)
			if not code.is_empty(): p.vm=code
		if p.has("reaction_interval"): p.reaction_interval=clampi(int(p.reaction_interval)+rng.randi_range(-2,2),1,60)
		var next:Dictionary=P.compile(p)
		if next.is_empty() or records.has(P.recipe_key(next)) or not P.knows(w,a,next): continue
		var score:float=float(first.objective)+0.25*novelty(next,records.values().map(func(r):return r.recipe))+feedback_score(next,records,P)
		if score>highest: highest=score; best=next
	return best
static func feedback_score(p:Dictionary,records:Dictionary,P)->float:
	var score:=0.0; var weight:=0.0; var d:=descriptor(p)
	for r in records.values():
		if int(r.trials)<=0 or Operations.family(P,r.recipe)!=Operations.family(P,p): continue
		var e:=descriptor(r.recipe); var distance:=0.0
		for i in range(d.size()): distance+=absf(d[i]-e[i])
		for t in P.TYPES: distance+=absf(float(p.mix.get(t,0))-float(r.recipe.mix.get(t,0)))/200.0
		var confidence:=minf(1.0,float(r.trials)/4.0)/(1.0+4.0*distance)
		score+=confidence*(2.0*(float(r.hits)+1.0)/(float(r.trials)+2.0)-1.0); weight+=confidence
	return score/weight if weight>0 else 0.0

## Same grammar can choose a native body/self/sound/area operation as a
## root; both carrier and anatomical roots can receive instructions. Native
## compiler remains the authority for energy and effect compatibility.
static func build_any(rng:RandomNumberGenerator,w,a:Dictionary,P,budget:int,parents:Array)->Dictionary:
	var p:=build_any_base(rng,w,a,P,budget,parents)
	if p.is_empty(): return p
	if P.spatial_shift(p.base): return p
	var local:=RandomNumberGenerator.new(); local.seed=rng.state
	var advanced_rng:=RandomNumberGenerator.new(); advanced_rng.seed=int(rng.state)^741852963
	if P.Capability.internal(p.base) and advanced_rng.randf()<0.15:
		var advanced:=advanced_variant(advanced_rng,w,a,P)
		if not advanced.is_empty(): return advanced
	if P.Capability.internal(p.base) and local.randf()<0.20:
		var multi:=compound_variant(local,w,a,P)
		if not multi.is_empty(): return multi
	if P.Capability.internal(p.base) and local.randf()<0.3: return linked_variant(local,w,a,P,p)
	if p.get("materialize",false) and local.randf()<0.45:
		var staged:=p.duplicate(true); staged.reaction_interval=local.randi_range(1,6)
		var valid:Dictionary=P.compile(staged)
		if not valid.is_empty() and P.knows(w,a,valid): p=valid
	if local.randf()<0.3: return expression_variant(local,w,a,P,p)
	if local.randf()<0.35: return sensor_variant(local,w,a,P,p)
	return p
## New constructs enter the same compiler and evidence-based research journal.
## Candidate generation does not grant a hit, mastery, or paid resource.
static func advanced_variant(rng:RandomNumberGenerator,w,a:Dictionary,P,kind:String="")->Dictionary:
	var roots:Array=P.Capability.candidates(a,w).filter(func(x):return x.carrier in VM.SHAPES)
	if roots.is_empty(): return {}
	if kind=="": kind=pick(rng,["fusion","field","compound_field"])
	var raw:Dictionary={}
	if kind=="field":
		raw=pick(rng,roots).duplicate(true)
		raw.materialize=true; raw.multi=true
		raw.vm=[{"op":"velocity","percent":pick(rng,[50,75,100])}]
		raw.delivery={"mode":"pulse","start":rng.randi_range(6,12),"interval":rng.randi_range(8,16),"count":rng.randi_range(2,4),"detach":true,"world":true,"drift":true,"seek":rng.randi_range(3,10),"fuse":true}
	elif kind=="compound_field":
		var mix:Dictionary={}; var lanes:Array=[]
		var body:Array=P.Capability.candidates(a,w).filter(func(x):return x.carrier=="part_contact")
		var first:Dictionary=pick(rng,body if not body.is_empty() else roots)
		var second:Dictionary=pick(rng,roots)
		var share:int=pick(rng,[30,40,50,60])
		for t in first.mix: mix[t]=int(mix.get(t,0))+share
		for t in second.mix: mix[t]=int(mix.get(t,0))+100-share
		var lead:Dictionary={"carrier":first.carrier,"mix":first.mix,"share":share,"angle":0}
		if first.carrier=="part_contact": lead.part=P.Capability.part_for(first.base)
		var lane:Dictionary={"carrier":second.carrier,"mix":second.mix,"share":100-share,"angle":pick(rng,[-15,0,15]),"materialize":true,"vm":[{"op":"velocity","percent":pick(rng,[50,75,100])}],"delivery":{"mode":"pulse","start":rng.randi_range(6,12),"interval":rng.randi_range(8,16),"count":rng.randi_range(2,4),"detach":true,"world":true,"drift":true,"seek":rng.randi_range(3,10),"fuse":true}}
		if rng.randf()<0.5: lane.after={"lane":0,"delay":rng.randi_range(0,3),"inherit":true,"origin":"contact"}
		lanes.append(lead); lanes.append(lane)
		raw={"carrier":"compound","mix":mix,"split":lanes}
	elif kind=="fusion":
		var mix:Dictionary={}; var lanes:Array=[]; var delay:=rng.randi_range(10,16)
		for side in [-1,1]:
			var root:Dictionary=pick(rng,roots)
			for t in root.mix: mix[t]=int(mix.get(t,0))+50
			lanes.append({"carrier":root.carrier,"mix":root.mix,"share":50,"angle":side*135,"materialize":true,"vm":[{"op":"wait","ticks":delay},{"op":"turn","degrees":side*90}],"after_fusion":[{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"track","rate":rng.randi_range(5,10)}]})
		raw={"carrier":"compound","mix":mix,"split":lanes,"coalesce":true,"couple":true}
	else: return {}
	var p:Dictionary=P.compile(raw)
	return p if not p.is_empty() and P.knows(w,a,p) else {}
static func compound_variant(rng:RandomNumberGenerator,w,a:Dictionary,P)->Dictionary:
	var roots:Array=P.Capability.candidates(a,w).filter(func(x):return P.payload_allowed(x.base))
	var body:Array=roots.filter(func(x):return x.carrier=="part_contact")
	var remote:Array=roots.filter(func(x):return x.carrier!="part_contact")
	if roots.size()<2: return {}
	var n:=rng.randi_range(2,mini(4,roots.size()))
	var lanes:Array=[]; var mix:Dictionary={}
	for i in range(n):
		var source:Array=body if i==0 and not body.is_empty() else remote if i==1 and not remote.is_empty() else roots
		var root:Dictionary=pick(rng,source)
		var q:=linked_variant(rng,w,a,P,root)
		var units:=floori(20.0*(i+1)/n)-floori(20.0*i/n)
		var row:Dictionary={"carrier":q.carrier,"angle":pick(rng,[-15,0,0,15]),"share":units*5,"mix":q.mix,"payload":q.get("payload",[{"kind":"damage","share":100}])}
		if q.carrier=="part_contact": row.part=P.Capability.part_for(q.base)
		if q.has("vm"): row.vm=q.vm
		if i>0 and rng.randf()<0.35:
			row.after={"lane":rng.randi_range(0,i-1),"delay":rng.randi_range(0,3),"inherit":true,"origin":"caster" if q.carrier=="part_contact" else pick(rng,["caster","contact"])}
		for t in q.mix: mix[t]=int(mix.get(t,0))+units*5
		lanes.append(row)
	var result:Dictionary=P.compile({"carrier":"compound","mix":mix,"split":lanes})
	if result.is_empty() or not P.knows(w,a,result): return {}
	# Explore the same physical delivery primitives available to ordinary
	# casts. Keep the original RNG and prior legal candidate intact.
	var local:=RandomNumberGenerator.new(); local.seed=int(rng.state)^314159265
	for i in range(lanes.size()):
		if lanes[i].carrier=="part_contact" or local.randf()>=0.45: continue
		var proposal:=result.duplicate(true); var lane:Dictionary=proposal.split[i]
		var mode:String=pick(local,["pulse","attach","pierce","sequence","reflect"])
		match mode:
			"pulse": lane.delivery={"mode":"pulse","start":local.randi_range(5,12),"interval":local.randi_range(3,8),"count":local.randi_range(2,3)}
			"attach": lane.delivery={"mode":"attach","interval":local.randi_range(3,7),"count":2}
			"pierce": lane.delivery={"mode":"pierce","count":2}
			"sequence": lane.delivery={"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":4},{"op":"relaunch","turn":180,"return":true,"vm":[{"op":"inherit"},{"op":"wait","ticks":4},{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"track","rate":10}]}]}
			"reflect":
				if not lane.has("vm"): lane.vm=[]
				lane.vm.push_front({"op":"reflect","count":1})
		var candidate:Dictionary=P.compile(proposal)
		if not candidate.is_empty() and P.knows(w,a,candidate): result=candidate
	return result
## Compose learned-independent actuators, sensing and material-conditioned effects.
static func linked_variant(rng:RandomNumberGenerator,w,a:Dictionary,P,p:Dictionary)->Dictionary:
	if not P.payload_allowed(p.base) or p.has("split") or p.has("delivery") or not P.Capability.internal(p.base): return p
	var q:=p.duplicate(true)
	var sensor:String=pick(rng,["self_hp","self_energy","self_thirst","self_hunger"])
	var prop:String=pick(rng,P.Payload.Chemistry.Properties.LIMITS.keys())
	var code:Array=[{"op":"remember","slot":"r6","value":{"op":"max","left":{"metric":sensor},"right":{"metric":prop}}}]
	if P.melee(p.base):
		code.append({"op":"motion","param":"extension","value":{"metric":"r6"}})
		var parts:Array=P.Capability.Profiles.get_profile(a).get("parts",[])
		if not parts.is_empty(): code.append({"op":"actuate","part":pick(rng,parts)})
	else:
		code.append({"op":"aim","vector":{"x":{"metric":"target_dx"},"y":{"metric":"target_dy"},"z":{"metric":"target_dz"}}})
	code.append_array(q.get("vm",[]))
	q.vm=code
	if not q.get("payload",[]).is_empty():
		var row:Dictionary=q.payload[0]
		var gate:Dictionary={"op":"gte","metric":"r6","value":rng.randi_range(20,70)}
		row.when={"op":"all","items":[row.when,gate]} if row.has("when") else gate
	var valid:Dictionary=P.compile(q)
	return valid if not valid.is_empty() and P.knows(w,a,valid) else p
## Compose existing sensor and material registers with the shared physical
## actuator. All candidates still use the normal compiler and paid trials.
static func expression_variant(rng:RandomNumberGenerator,w,a:Dictionary,P,p:Dictionary)->Dictionary:
	if not P.payload_allowed(p.base) or (not P.ranged(p.base) and not P.melee(p.base)): return p
	if p.has("split") or P.Delivery.detachable(p) or P.Delivery.spread(p): return p
	var q:=p.duplicate(true)
	var sensor:String=pick(rng,["self_hp","target_hp","self_energy","temperature"])
	var material:String=pick(rng,P.Payload.Chemistry.Properties.LIMITS.keys())
	var operator:String=pick(rng,["add","sub","min","max","mul","div"])
	var sensor_tree:=numeric_tree(rng,[sensor,"self_hp","self_energy","target_hp","temperature"],rng.randi_range(0,2),sensor)
	var material_tree:=numeric_tree(rng,P.Payload.Chemistry.Properties.LIMITS.keys(),rng.randi_range(0,2),material)
	var expression:Dictionary={"op":operator,"left":sensor_tree,"right":{"op":"max","left":{"const":1},"right":material_tree}}
	var code:Array=q.get("vm",[]).duplicate(true)
	var motion:Dictionary={"op":"motion","param":pick(rng,["velocity","turn","track","acceleration"]),"value":{"metric":"r0"}}
	var remember:Dictionary={"op":"remember","slot":"r0","value":expression}
	if rng.randf()<0.5:
		var gate:Dictionary={"op":"gte","left":{"metric":sensor},"right":{"const":20}}
		code.push_front({"op":"parallel","lanes":[[remember,motion,{"op":"wait","ticks":rng.randi_range(2,4)}],[{"op":"if","when":gate,"then":[{"op":"contact_on"}],"else":[{"op":"contact_off"}]}]]})
	else:
		code.push_front(motion); code.push_front(remember)
	q.vm=code
	var valid:Dictionary=P.compile(q)
	return valid if not valid.is_empty() and P.knows(w,a,valid) else p
## Typed numeric subtree generation uses the PyshGP-style operation set,
## bounded by the existing expression depth. The required leaf preserves
## real sensor/material dependence instead of replacing it with a constant.
static func numeric_tree(rng:RandomNumberGenerator,metrics:Array,depth:int,required:String="")->Dictionary:
	if depth<=0:
		return {"metric":required} if required!="" else ({"metric":pick(rng,metrics)} if rng.randf()<0.65 else {"const":float(rng.randi_range(1,100))})
	var op:String=pick(rng,VM.Flow.Expr.OPS)
	var left:=numeric_tree(rng,metrics,depth-1,required)
	var right:=numeric_tree(rng,metrics,depth-1)
	if op=="div": right={"op":"max","left":{"const":1},"right":right} if depth==1 else {"const":float(rng.randi_range(1,10))}
	return {"op":op,"left":left,"right":right}
static func build_any_base(rng:RandomNumberGenerator,w,a:Dictionary,P,budget:int,parents:Array)->Dictionary:
	var roots:=Operations.known_roots(w,a,P)
	if roots.is_empty(): return {}
	var base:String=pick(rng,roots)
	if P.spatial_shift(base):
		var available:Array=P.energy_types(w,a) if not P.Capability.internal(base) else P.energy_types(w,a)
		var space_types:Array=available.filter(func(t):return t in ["PSYCHIC","GHOST"])
		if space_types.is_empty(): return {}
		var t:String=pick(rng,space_types)
		var raw:Dictionary={"base":base,"carrier":"self_space","mix":{t:100},"space":{"direction":pick(rng,P.SpaceSkill.MODES),"distance":rng.randi_range(2,12)*8,"phase":rng.randi_range(6,48) if t=="GHOST" and base!="TELEPORT" else 0}}
		if rng.randf()<0.25: raw.condition=pick(rng,["near","unbound"])
		var shifted:Dictionary=P.compile(raw)
		return shifted if not shifted.is_empty() and P.knows(w,a,shifted) else {}
	if P.ranged(base):
		var candidate:=build(rng,w,a,P,budget,parents,base)
		if candidate.is_empty() or rng.randf()>0.5: return material_variant(rng,w,a,P,candidate)
		var varied:=candidate.duplicate(true)
		var mode:String=pick(rng,Operations.DELIVERY_MODES)
		match mode:
			"pierce": varied.delivery={"mode":"pierce","count":rng.randi_range(2,4)}
			"attach": varied.delivery={"mode":"attach","count":rng.randi_range(2,3),"interval":rng.randi_range(3,10)}
			"sequence":
				var continuation:=decode(grow(rng,6),rng,VM.SHAPES.filter(func(f):return P.shape_known(a,f)))
				varied.delivery={"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":4},{"op":"relaunch","turn":int(pick(rng,[-45,0,45])),"vm":continuation}]}
			"pulse":
				varied.delivery={"mode":"pulse","start":rng.randi_range(4,12),"count":rng.randi_range(2,4),"interval":rng.randi_range(3,8)}
				if not varied.has("split") and rng.randf()<0.5:
					# Existing native detach eligibility proves the actual
					# trajectory has anchored before the first pulse.
					varied.erase("couple"); varied.erase("coalesce")
					varied.vm=[{"op":"wait","ticks":2},{"op":"anchor"}]
					varied.delivery.detach=true
					if rng.randf()<0.5 and varied.payload.all(func(x):return x.kind in ["damage","status","heal"]): varied.delivery.world=true
		varied.multi=true
		var compiled_variant:Dictionary=P.compile(varied)
		return material_variant(rng,w,a,P,compiled_variant if not compiled_variant.is_empty() and P.knows(w,a,compiled_variant) else candidate)
	var elements:Array=P.energy_types(w,a)
	if P.Capability.internal(base): elements=P.energy_types(w,a)
	if elements.is_empty(): return {}
	var n:=mixture_width(rng,elements)
	var mix:Dictionary={}; var weights:=partition(rng,n)
	for i in range(n): mix[elements.pop_at(rng.randi_range(0,elements.size()-1))]=weights[i]
	if base=="TACKLE":
		if not mix.has("NORMAL") or mix.size()==1 or int(mix.NORMAL)<20:
			var other:Array=P.energy_types(w,a).filter(func(t):return t!="NORMAL")
			if other.is_empty(): return {}
			var first:String=pick(rng,other); mix={"NORMAL":50}; mix[first]=50
	var p:Dictionary={"base":base,"carrier":P.FORMS[base],"mix":mix}
	if P.payload_allowed(base) and rng.randf()<0.8:
		var available:Array=[]
		for kind in P.Payload.TECHNIQUES:
			for technique in P.Payload.TECHNIQUES[kind]:
				var row:Dictionary={"kind":kind,"share":40,"technique":technique}
				if P.Payload.knows(w,a,p,[row]): available.append(row)
		if not available.is_empty(): p.payload=[{"kind":"damage","share":60},pick(rng,available)]
	if rng.randf()<0.25: p.condition=pick(rng,["near","bound","unbound"])
	var compiled:Dictionary=P.compile(p)
	if compiled.is_empty() or not P.knows(w,a,compiled): return {}
	var variant:=material_variant(rng,w,a,P,compiled)
	if P.melee(base) and P.payload_allowed(base):
		# Isolate the anatomical grammar draw from the existing research RNG.
		var local:=RandomNumberGenerator.new(); local.seed=rng.state
		if local.randf()<0.65:
			var code:=VM.compile(decode(grow(local,mini(budget,10)),local,[]))
			if P.BodySkill.vm_allowed(code):
				var trial:=variant.duplicate(true); trial.vm=code
				var valid:Dictionary=P.compile(trial)
				if not valid.is_empty() and P.knows(w,a,valid): return valid
	return variant
## Material-aware generation is driven by the same reaction and
## sensor registry; no hard-coded catalog of compound skill names.
static func material_variant(rng:RandomNumberGenerator,w,a:Dictionary,P,p:Dictionary)->Dictionary:
	if p.is_empty() or not P.payload_allowed(p.base): return p
	var C=P.Payload.Chemistry
	var raw_material:Dictionary=C.material(p.mix,100)
	var conventional:Dictionary=C.compose(p.mix,100)
	var structure:Dictionary=C.compose(p.mix,100,true)
	if structure==raw_material:return p
	var candidate:=p.duplicate(true); candidate.materialize=true
	if structure!=conventional:candidate.structural=true
	if not candidate.has("payload"): candidate.payload=[{"kind":"damage","share":100}]
	var props:Dictionary=C.properties(candidate)
	if P.ranged(candidate.base) and candidate.has("vm") and not P.Delivery.detachable(candidate) and rng.randf()<0.5:
		var metric_now:String=pick(rng,C.Properties.LIMITS.keys())
		var guard:Dictionary={"op":"gte","metric":metric_now,"value":int(pick(rng,[25,50,75]))}
		candidate.vm.push_front({"op":"if","when":guard,"then":[{"op":"velocity","percent":75}],"else":[{"op":"velocity","percent":25}]})
	var row:Dictionary=pick(rng,candidate.payload)
	var key:String=pick(rng,C.Properties.LIMITS.keys())
	row.when={"op":"gte","metric":key,"value":int(pick(rng,[25,50,75]))}
	var metric:String=pick(rng,["target_distance","visible","self_energy","self_hp"])
	var limits:Dictionary={"target_distance":[32,48,96,192],"visible":[1],"self_energy":[15,30,50],"self_hp":[30,50,75]}
	candidate.condition={"op":"lte" if metric=="target_distance" else "gte","metric":metric,"value":pick(rng,limits[metric])}
	var valid:Dictionary=P.compile(candidate)
	return valid if not valid.is_empty() and P.knows(w,a,valid) else p
## New predicates and contact windows are mutations of legal programs,
## not species-specific prewritten skills. Native capability gates and
## paid research remain the authority for successful mastery.
static func sensor_variant(rng:RandomNumberGenerator,w,a:Dictionary,P,p:Dictionary)->Dictionary:
	if not P.payload_allowed(p.base) or (not P.ranged(p.base) and not P.melee(p.base)): return p
	var q:=p.duplicate(true)
	var metric:String=pick(rng,["self_bound","target_bound","self_hp","target_hp","self_energy","visible","wet","temperature"])
	var thresholds:Dictionary={"self_bound":[0,1],"target_bound":[0,1],"self_hp":[25,50,75],"target_hp":[25,50,75],"self_energy":[15,30,60],"visible":[1],"wet":[0,1],"temperature":[20,30,40]}
	var guard:Dictionary={"op":"eq" if metric in ["visible","wet","self_bound","target_bound"] else str(pick(rng,["lte","gte"])),"metric":metric,"value":pick(rng,thresholds[metric])}
	if not q.has("payload"): q.payload=[{"kind":"damage","share":100}]
	var row:Dictionary=pick(rng,q.payload)
	if int(row.share)>=20 and rng.randf()<0.5:
		var half:=floori(float(row.share)/10.0)*5
		var conditional:=row.duplicate(true); conditional.share=half
		row.share-=half; q.payload.append(conditional); row=conditional
	if row.has("when"):
		row.when={"op":"all","items":[row.when,guard]}
	else: row.when=guard
	if not q.has("topology") and not q.has("merge_after") and not P.Delivery.detachable(q) and not P.Delivery.spread(q) and not q.has("split") and rng.randf()<0.7:
		var code:Array=q.get("vm",[]).duplicate(true)
		code.push_front({"op":"await","when":guard,"timeout":int(pick(rng,[2,3,4])),"then":[{"op":"contact_on"},{"op":"velocity","percent":100}],"else":[{"op":"contact_on"},{"op":"velocity","percent":75}]})
		code.push_front({"op":"contact_off"})
		q.vm=code
	var valid:Dictionary=P.compile(q)
	return valid if not valid.is_empty() and P.knows(w,a,valid) else p
## Typed composite grammar built from actual callable operations.
## Every leaf uses the existing paid native release and receipt cursor.
static func design_chain(w,a:Dictionary,P,seed:int)->Dictionary:
	var available:=Operations.callable_actions(w,a,P).values().filter(func(p):return (not P.Delivery.detachable(p) or P.Delivery.world_field(p)) and P.stage_ready(w,a,p))
	if available.size()<2: return {}
	var rng:=RandomNumberGenerator.new(); rng.seed=seed
	var body:Array=available.filter(func(p):return P.Stamina.brace_allowed(p))
	var advanced:Array=body.filter(func(p):return P.Stamina.advanced_stage(p))
	if body.size()>=2 and not advanced.is_empty():
		var strong:Dictionary=pick(rng,advanced)
		var plain:Array=body.filter(func(p):return P.Energy.battle_cost(w,a,p)<P.Energy.battle_cost(w,a,strong))
		if not plain.is_empty():
			var fallback:Dictionary=pick(rng,plain);var stages:Array=[]
			var remaining:int=P.Stamina.MAX
			var n:int=2+roundi(2.0*clampf(float(a.contest.get("smart",0))/255.0,0.0,1.0))
			for i in range(n):
				var chosen:Dictionary=pick(rng,body)
				if P.Energy.battle_cost(w,a,chosen)>remaining:chosen=fallback
				if P.Energy.battle_cost(w,a,chosen)>remaining:break
				remaining-=P.Energy.battle_cost(w,a,chosen)
				var condition:Dictionary={"op":"eq","metric":"received_hit","value":1} if i==0 else {"op":"gte","metric":"self_anger","value":35}
				stages.append({"when":"always","mode":"selector","steps":[{"when":condition,"recipe":strong},{"when":"always","recipe":chosen}]})
			var composed:Dictionary={"mode":"sequence","steps":stages}
			if stages.size()>=2 and P.plan_allowed(w,a,composed):return composed
	var families:Dictionary={}
	for p in available:
		var family:=Operations.family(P,p)
		if not families.has(family): families[family]=[]
		families[family].append(p)
	if families.size()<2:
		var repeat_steps:Array=[]
		for i in range(2):repeat_steps.append({"when":"always","recipe":pick(rng,available)})
		var repeated:Dictionary={"mode":"sequence","steps":repeat_steps}
		return repeated if P.plan_allowed(w,a,repeated) else {}
	var kinds:=families.keys(); kinds.sort()
	var ordered:Array=[]
	while not kinds.is_empty():
		var key:Variant=kinds.pop_at(rng.randi_range(0,kinds.size()-1))
		ordered.append(pick(rng,families[key]))
	var steps:Array=[]
	for p in ordered:
		# Conditional branches always have a fallback, so a false sensor
		# guard cannot strand a native sequence cursor indefinitely.
		var family:=Operations.family(P,p)
		var guard:Dictionary={"op":"all","items":[{"op":"eq","metric":"visible","value":1},{"op":"lte","metric":"target_distance","value":192}]} if family=="carrier" else {"op":"lte","metric":"target_distance","value":40}
		if P.boost(p.base) or P.barrier(p.base): guard={"op":"gte","metric":"self_energy","value":15}
		if P.recovery(p.base): guard={"op":"lte","metric":"self_hp","value":74}
		var fallback:Dictionary=pick(rng,available.filter(func(x):return Operations.family(P,x)!=family))
		steps.append({"when":"always","mode":"selector","steps":[{"when":guard,"recipe":p},{"when":"always","recipe":fallback}]})
	var plan:Dictionary={"mode":"sequence","steps":steps}
	return plan if P.plan_allowed(w,a,plan) else {}
