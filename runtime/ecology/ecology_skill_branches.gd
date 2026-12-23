extends RefCounted
## Reuses the existing Combo/Group paid-cast receipt pattern and
## GodotProjectileEngine's bounded target-deduplication principle.
## No extra SP pool, HP owner, or release per child.
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const Compound=preload("res://runtime/ecology/ecology_skill_compound.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const EFFECTS=["damage","speed","status","heal","defense","immune","miss"]
static func unique_ids(ids:Array)->bool:
	var found:Dictionary={}
	for uid in ids:
		if found.has(uid): return false
		found[uid]=true
	return true
static func seen(rows:Array,index:int)->bool:
	return rows.any(func(r):return int(r.index)==index)
static func success(rows:Array)->bool:
	return rows.any(func(r):return r.effect not in ["immune","miss"])
static func total(rows:Array)->int:
	var amount:=0
	for r in rows: amount+=int(r.amount)
	return amount
static func contact(r:Dictionary)->Dictionary:
	return r.get("carrier",r.get("air_contact",r.get("body",{})))
static func row(d:Dictionary,hit:int)->Dictionary:
	return {"index":Delivery.contact_index(d.program,contact(d.rt)),"serial":int(d.serial),"hit":hit,"amount":int(d.damage),"effect":d.effect,"target":d.target}
static func valid_rows(p:Dictionary,rows:Variant,mask:int=-1)->bool:
	if not p.get("multi",false) or not rows is Array or rows.size()>Delivery.children(p).size()*Delivery.stride(p): return false
	var last:=0; var used:Dictionary={}; var prior_targets:Dictionary={}
	for x in rows:
		if not x is Dictionary or x.size()!=6 or not x.get("target") is String or x.target.is_empty() or x.get("effect") not in EFFECTS: return false
		for k in ["index","serial","hit","amount"]:
			if not Stamina.integer(x.get(k)): return false
		var bi:=Delivery.branch(p,int(x.index)); var si:=Delivery.slot(p,int(x.index))
		if x.index<0 or bi>=Delivery.children(p).size() or Delivery.merge_age(p)>0 and bi!=0 or si>=Delivery.count(p,bi) or used.has(int(x.index)) or x.serial<=last or x.amount<0 or x.hit<0 or (x.amount>0)!=(x.hit>0) or (x.effect=="damage")!=(x.amount>0): return false
		if mask>=0 and not Delivery.active(p) and not mask&(1<<int(x.index)): return false
		if Delivery.fanout(p,bi)>1:
			var targets:=Delivery.pulse_targets(p,rows.slice(0,rows.find(x)),bi,si)
			if Delivery.rank(p,int(x.index))!=targets.size() or x.target in targets: return false
		var mode:String=Delivery.policy(p,bi).get("mode","")
		if mode in ["pierce","attach","sequence"]:
			var targets:Array=prior_targets.get(bi,[])
			var policy_row:=Delivery.policy(p,bi); var op:=Delivery.operation(policy_row,si)
			if si!=targets.size() or (op in ["pierce","relaunch"] and x.target in targets and not Delivery.return_step(policy_row,si)) or (Delivery.return_step(policy_row,si) and (targets.is_empty() or x.target!=targets.back())) or (op=="attach" and not targets.is_empty() and x.target!=targets[Delivery.attach_base(policy_row,si)]): return false
			targets.append(x.target); prior_targets[bi]=targets
		used[int(x.index)]=true; last=int(x.serial)
	return true
static func same_rows(a:Array,b:Array)->bool:
	if a.size()!=b.size(): return false
	for i in range(a.size()):
		for k in ["index","serial","hit","amount","effect","target"]:
			if a[i].get(k)!=b[i].get(k): return false
	return true
static func valid_proof(d:Dictionary)->bool:
	var p:Dictionary=d.get("program",{}); var r:Dictionary=d.rt
	if not p.get("multi",false):
		return not r.has("branch_partial") and not r.has("branch_rows") and not d.has("branch_damage")
	if r.has("branch_partial"):
		return r.branch_partial==true and r.branch_partial is bool and not r.has("branch_rows") and not d.has("branch_damage") and r.reason in ["contact","guard_blocked"] and Stamina.integer(contact(r).get("branch")) and Delivery.valid_contact(p,contact(r))
	if d.has("attacker") or not valid_rows(p,r.get("branch_rows")): return false
	return r.reason==("branch_multi" if not r.branch_rows.is_empty() else "missed") and d.get("branch_damage")==total(r.branch_rows) and d.get("effect")==("branch_multi" if success(r.branch_rows) else "miss") and d.get("damage")==0
static func key(id:String,attack:int)->String:
	return id+":"+str(attack)
static func matching_hit(e:Dictionary,uid:String,d:Dictionary)->bool:
	return e.kind=="hit" and e.uid==d.target and e.data.get("attacker")==uid and e.data.get("session")==d.session and e.data.get("move")==d.move and e.data.get("amount")==d.damage and e.data.get("rt",{}).get("attack")==d.rt.attack and e.data.rt.get("branch_partial",false) and Delivery.contact_index(d.program,contact(e.data.rt))==Delivery.contact_index(d.program,contact(d.rt)) and e.data.rt.tick==d.rt.tick and JSON.stringify(contact(e.data.rt),"",true)==JSON.stringify(contact(d.rt),"",true)
static func actual_rows(events:Array,rows:Array,uid:String,id:String,attack:int)->bool:
	for x in rows:
		var found:=false
		for e in events:
			if e.kind!="battle_action" or e.uid!=uid: continue
			var d:Dictionary=e.data
			if d.get("session")!=id or d.get("serial")!=x.serial or d.get("rt",{}).get("attack")!=attack or not d.rt.get("branch_partial",false): continue
			if not same_rows([x],[row(d,int(x.hit))]): return false
			if x.hit>0 and not events.any(func(h):return h.data.get("serial")==x.hit and matching_hit(h,uid,d)): return false
			found=true; break
		if not found: return false
	return true
static func finish(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,_reason:String)->void:
	if not m.attack.has("branch_rows"): return
	var rows:Array=m.attack.branch_rows.duplicate(true); var move:String=m.attack.program.base
	var proof:Dictionary=w.Realtime.evidence(w,s,a,b,m,"branch_multi" if not rows.is_empty() else "missed")
	proof.branch_rows=rows
	if s.get("airborne_combat",false):
		proof.source_z=float(m.attack.origin[2]) if m.attack.get("detached",false) else Motor.point3(w,a).z; proof.target_z=Motor.point3(w,b).z
	if s.has("cave"): proof.cave=s.cave
	var serial:int=int(w.totals.get("battle_serial",0))+1; w.totals.battle_serial=serial
	var receipt:Dictionary={"serial":serial,"session":s.id,"turn":s.turn,"move":move,"target":b.uid,"from":a.cell.duplicate(),"to":b.cell.duplicate(),"effect":"branch_multi" if success(rows) else "miss","hp_before":int(b.hp),"hp_after":int(b.hp),"damage":0,"branch_damage":total(rows),"physical_spacing":true,"rt":proof,"program":m.attack.program.duplicate(true)}
	for k in ["resource","stamina_before","stamina_after","stamina_cost","cooldown_ticks"]: receipt[k]=m.attack[k]
	for k in ["copy_origin","transform_origin","native_origin"]:
		if m.attack.has(k): receipt[k]=m.attack[k]
	if s.has("cave"): receipt.from=a.underground.cell.duplicate(); receipt.to=b.underground.cell.duplicate()
	if proof.get("water_combat",false):
		receipt.from=w.xy(Vector2i(roundi(float(proof.source[0])/32),roundi(float(proof.source[1])/32))); receipt.to=w.xy(Vector2i(roundi(float(proof.target[0])/32),roundi(float(proof.target[1])/32)))
	if proof.get("detached",false): receipt.from=w.xy(Vector2i(roundi(float(proof.source[0])/32.0),roundi(float(proof.source[1])/32.0)))
	receipt.merge(w.Combat.size_receipt(a,b,true))
	w.Realtime.Program.settle(w,s,a,m.attack,receipt)
	w.event("battle_action",a.uid,receipt)
	if total(rows)>0:
		var damaging:Array=rows.filter(func(x):return x.hit>0)
		w.Realtime.Items.after_move(w,s,a,int(damaging.back().hit),total(rows))
		if not w.Realtime.Program.dangerous(s):
			var participants:Dictionary={a.uid:a}
			for x in damaging: participants[x.target]=w.animals[x.target]
			for x in participants.values():
				x.entertainment=minf(100,float(x.entertainment)+3.0); x.social=minf(100,float(x.social)+2.0)
				w.Realtime.Traits.practice(x,"sparring",5)
				if x.uid!=a.uid:
					w.Realtime.Relations.contact(x,a.uid,5,w.minute)
					w.Realtime.Relations.contact(a,x.uid,5,w.minute)
	if a.hp==0 or b.hp==0: w.Realtime.note_knockout(s)
	s.turn=int(s.turn)+1; s.last_action=w.minute
	m.attack={}; m.phase="recovery"; m.age=0; m.velocity=[0.0,0.0]
	if s.get("airborne_combat",false): m.air_velocity=[0.0,0.0,0.0]
	a.activity="rest" if a.hp>0 else "knockdown"
static func opposing(edges:Array,a:String,b:String)->bool:
	return a!=b and edges.any(func(e):return a in [e.source,e.target] and b in [e.source,e.target])
static func valid_history(duels:Dictionary,events:Array)->bool:
	var paid:Dictionary={}; var actual:Dictionary={}; var closed:Dictionary={}; var hits:Dictionary={}; var used_hits:Dictionary={}
	var merges:Dictionary={}; var blocked:Dictionary={}; var orphan_merges:Dictionary={}
	var floor_serial:=0; var groups:Dictionary={}; var conflicts:Dictionary={}; var friendly:Dictionary={}; var prior_contacts:Dictionary={}; var last_contact_age:Dictionary={}; var lock_prefix:Dictionary={}; var resumed_prefix:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind in ["group_spar_started","group_conflict_started"]:
			groups[d.session]=d.participants
			if e.kind=="group_conflict_started": conflicts[d.session]=d.edges
			else: friendly[d.session]=true
		if e.kind=="group_member_joined":
			if not d.get("session") is String or not d.get("edges") is Array:return false
			if not groups.has(d.session):continue
			groups[d.session]=groups[d.session]+[e.uid];conflicts[d.session]=conflicts[d.session]+d.edges
		if e.kind=="battle_action" and floor_serial==0: floor_serial=int(d.serial)
		if e.kind=="rt_move_released" and d.get("program",{}).get("multi",false):
			var k:=key(d.session,int(d.attack))
			if paid.has(k): return false
			if d.has("branch_group"):
				if not d.branch_group is Array or (d.branch_group.size()<2 if d.has("branch_edges") else d.branch_group.size() not in [3,4]) or e.uid not in d.branch_group or not d.branch_group.all(func(x):return x is String) or not unique_ids(d.branch_group): return false
				if groups.has(d.session) and groups[d.session]!=d.branch_group: return false
				groups[d.session]=d.branch_group
				if friendly.has(d.session) and d.has("branch_edges"): return false
				if conflicts.has(d.session) and d.get("branch_edges",[])!=conflicts[d.session]: return false
				if d.has("branch_edges") and not conflicts.has(d.session):
					if not d.branch_edges is Array or not d.branch_edges.all(func(x):return x is Dictionary and x.get("source") in d.branch_group and x.get("target") in d.branch_group and x.source!=x.target and Stamina.integer(x.get("hit"))): return false
					conflicts[d.session]=d.branch_edges
			elif groups.has(d.session) or d.has("branch_edges"): return false
			paid[k]=e
		if e.kind in ["skill_material_contact","skill_guard_intercepted"]:
			var cast:=key(d.session,int(d.attack))
			blocked[cast]=true
			if paid.has(cast):
				var p:Dictionary=paid[cast].data.program
				var bi:=int(d.branch); var slot_now:=Delivery.seen_targets(p,actual.get(cast,[]),bi).size()
				var n:=Delivery.relaunch_slot(Delivery.policy(p,bi),slot_now)
				var sweep:Dictionary=d.get("sweep",{})
				if p.get("carrier")=="compound":
					if sweep.has("activation")!=p.split[bi].has("after"): return false
					if sweep.has("activation"):
						var activation:Dictionary=sweep.activation
						var prev:Dictionary=prior_contacts.get(int(activation.get("serial",0)),{})
						if prev.get("session")!=d.session or prev.get("rt",{}).get("attack")!=d.attack or not Compound.activation_link(p,bi,activation,prev): return false
				var needs:=n>=0
				if sweep.get("resume",{}).get("fusion",false):
					if not p.get("couple",false) or needs: return false
				elif sweep.has("resume")!=needs: return false
				if needs:
					var v:Dictionary=sweep.resume
					var first:Dictionary=prior_contacts.get(int(v.serial),{})
					if not Delivery.resume_shape(v,int(sweep.age)) or not Delivery.resume_link(p,bi,v,first,d.session,int(d.attack),slot_now): return false
					var owner:String=paid[cast].uid
					if not Delivery.resume_lock_valid(p,bi,v,first,actual.get(cast,[]),groups.get(d.session,[owner,first.target]),owner,conflicts.get(d.session,[])): return false
		if e.kind=="skill_merged":
			var cast:=key(d.session,int(d.attack))
			if merges.has(cast) or closed.has(cast) or blocked.has(cast): return false
			if paid.has(cast):
				if paid[cast].uid!=e.uid or not Delivery.valid_merge(d,paid[cast].data): return false
			else:
				if events.size()!=500: return false
				orphan_merges[cast]=e.uid
			merges[cast]=d
		if e.kind=="hit" and d.get("rt",{}).get("branch_partial",false):
			var k:=key(d.session,int(d.rt.attack))
			if closed.has(k) or hits.has(int(d.serial)): return false
			hits[int(d.serial)]=e
		if e.kind!="battle_action" or not d.get("program",{}).get("multi",false): continue
		var k:=key(d.session,int(d.rt.attack))
		if closed.has(k): return false
		if groups.has(d.session) and (e.uid not in groups[d.session] or d.target not in groups[d.session]): return false
		if conflicts.has(d.session) and not opposing(conflicts[d.session],e.uid,d.target): return false
		if paid.has(k):
			var release:Dictionary=paid[k]
			if release.uid!=e.uid or JSON.stringify(release.data.program,"",true)!=JSON.stringify(d.program,"",true) or release.data.tick>d.rt.tick: return false
			if (Delivery.active(d.program) or d.program.get("carrier")=="compound") and d.rt.get("branch_partial",false) and int(d.rt.tick)-int(release.data.tick)!=Delivery.age(contact(d.rt))+int(d.program.get("delay",0)): return false
		if d.rt.get("branch_partial",false):
			var c:=contact(d.rt)
			if d.program.get("carrier")=="compound" and c.has("activation"):
				var activation:Dictionary=c.activation
				var prev:Dictionary=prior_contacts.get(int(activation.get("serial",0)),{})
				if prev.is_empty():
					if paid.has(k) or int(activation.get("serial",0))>=floor_serial: return false
				elif prev.get("session")!=d.session or prev.get("rt",{}).get("attack")!=d.rt.attack or not Compound.activation_link(d.program,int(c.branch),activation,prev): return false
			if Delivery.merge_age(d.program)>0:
				if int(c.branch)!=0 or c.share!=100: return false
				if merges.has(k):
					if int(d.rt.tick)<int(merges[k].tick): return false
				elif paid.has(k) or events.size()!=500: return false
				if orphan_merges.has(k):
					var md:Dictionary=merges[k]
					var source_tick:=int(d.rt.tick)-int(c.age)-int(d.program.get("delay",0))
					var source_heading:Array=c.get("base_heading",[])
					var source_origin:Array=c.get("origin",[])
					if orphan_merges[k]!=e.uid or not Delivery.valid_merge(md,{"program":d.program,"session":d.session,"attack":d.rt.attack,"tick":source_tick,"merge_origin":source_origin,"merge_heading":source_heading}): return false
					orphan_merges.erase(k)
			var contact_trace:Dictionary=c.get("native",c).get("trace",{})
			if contact_trace.has("locks"):
				var locks:Array=contact_trace.locks
				if not groups.has(d.session) or locks.is_empty() or locks.back()!=d.target or not locks.all(func(uid):return uid in groups[d.session] and uid!=e.uid and (not conflicts.has(d.session) or opposing(conflicts[d.session],e.uid,uid))): return false
				var trace_key:String=k+":"+str(int(c.branch))
				var previous:Array=lock_prefix.get(trace_key,[])
				if locks.size()<previous.size() or locks.slice(0,previous.size())!=previous: return false
				lock_prefix[trace_key]=locks.duplicate()
			elif groups.has(d.session) and not contact_trace.is_empty() and c.get("shape")!="part_contact" and d.program.get("carrier")!="part_contact": return false
			var rows:Array=actual.get(k,[]); var idx:=Delivery.contact_index(d.program,c)
			if seen(rows,idx): return false
			if Delivery.active(d.program):
				var life_key:String=k+":"+str(int(c.branch))
				var age_now:=Delivery.age(c)
				var prior_age:=int(last_contact_age.get(life_key,0))
				if age_now<prior_age or (age_now==prior_age and Delivery.fanout(d.program,int(c.branch))==1): return false
				if Delivery.fanout(d.program,int(c.branch))>1:
					var targets:=Delivery.pulse_targets(d.program,rows,int(c.branch),Delivery.contact_slot(c))
					if int(c.pulse_rank)!=targets.size() or d.target in targets: return false
				last_contact_age[life_key]=age_now
			var native:Dictionary=c.get("native",c)
			if native.has("resume") and not native.resume.get("fusion",false):
				var v:Dictionary=native.resume
				var first:Dictionary=prior_contacts.get(int(v.serial),{})
				if first.is_empty():
					if int(v.serial)>=floor_serial or paid.has(k): return false
				elif not Delivery.resume_link(d.program,int(c.branch),v,first,d.session,int(d.rt.attack),Delivery.contact_slot(c)): return false
				if v.has("trace"):
					if v.trace.uid!=d.target or v.trace.uid==e.uid or (groups.has(d.session) and v.trace.uid not in groups[d.session]): return false
					if not first.is_empty() and not Delivery.resume_lock_valid(d.program,int(c.branch),v,first,rows,groups.get(d.session,[e.uid,d.target]),e.uid,conflicts.get(d.session,[])): return false
					var resume_key:=k+":"+str(int(v.serial))
					var earlier:Dictionary=resumed_prefix.get(resume_key,{})
					if not earlier.is_empty() and (not Delivery.VM.sensor_prefix(earlier,v.trace) or earlier.uid!=v.trace.uid or earlier.targets.size()>v.trace.targets.size() or JSON.stringify(earlier.targets,"",true)!=JSON.stringify(v.trace.targets.slice(0,earlier.targets.size()),"",true)): return false
					resumed_prefix[resume_key]=v.trace.duplicate(true)
			var attachment:Dictionary=c.get("native",c).get("attachment",{})
			if not attachment.is_empty():
				var first:Dictionary=prior_contacts.get(int(attachment.serial),{})
				if first.is_empty():
					if int(attachment.serial)>=floor_serial or paid.has(k): return false
				elif not Delivery.linked(c,d,first): return false
			prior_contacts[int(d.serial)]=d
			var hit:=0
			if d.damage>0:
				for n in hits:
					if used_hits.has(n) or not matching_hit(hits[n],e.uid,d): continue
					hit=int(n); break
				# The ring can cut off a hit immediately preceding its first
				# retained contact. Require evidence for all later contacts.
				if hit==0 and d.serial!=floor_serial: return false
				if hit>0: used_hits[hit]=true
			rows.append(row(d,hit)); actual[k]=rows
		else:
			if orphan_merges.has(k):
				var md:Dictionary=merges[k]
				var source:Array=d.rt.source.duplicate()
				source.append(d.rt.get("source_z",0.0))
				if orphan_merges[k]!=e.uid or not Stamina.integer(md.get("tick")) or not Stamina.integer(md.get("age")) or int(d.rt.tick)<int(md.tick) or not Delivery.valid_merge(md,{"program":d.program,"session":d.session,"attack":d.rt.attack,"tick":int(md.tick)-int(md.age)-int(d.program.get("delay",0)),"merge_origin":source,"merge_heading":md.get("heading",[])}): return false
				orphan_merges.erase(k)
			var rows:Array=d.rt.branch_rows
			if rows.any(func(x):return x.target==e.uid or (groups.has(d.session) and x.target not in groups[d.session]) or (conflicts.has(d.session) and not opposing(conflicts[d.session],e.uid,x.target)) or (not groups.has(d.session) and paid.has(k) and x.target!=d.target)): return false
			var kept:Array=rows.filter(func(x):return int(x.serial)>=floor_serial)
			var found:Array=actual.get(k,[])
			# At the single ring boundary only the earlier hit can be lost.
			for x in found:
				if x.serial==floor_serial and x.amount>0 and x.hit==0:
					for y in kept:
						if y.serial==x.serial: x.hit=y.hit
			if not same_rows(kept,found): return false
			closed[k]=true
	for s in duels.values():
		if s.phase!="realtime": continue
		var pending:Array=[]
		for uid in s.ids: pending.append({"owner":uid,"attack":s.rt.motors[uid].attack})
		pending.append_array(s.rt.get("fields",{}).values())
		for entry in pending:
			var uid:String=entry.owner; var p:Dictionary=entry.attack
			if not p.get("program",{}).get("multi",false): continue
			var k:=key(s.id,int(p.id))
			if closed.has(k) or not paid.has(k) or paid[k].uid!=uid or (paid[k].data.get("branch_group",[])!=s.ids if s.get("group",false) else paid[k].data.has("branch_group")) or not same_rows(p.branch_rows,actual.get(k,[])) or not actual_rows(events,p.branch_rows,uid,s.id,int(p.id)): return false
			if p.get("merged",false)!=merges.has(k): return false
			if merges.has(k) and (p.origin!=merges[k].origin or int(s.rt.ticks)<int(merges[k].tick)): return false
			if s.get("hostile",false) and paid[k].data.get("branch_edges",[])!=s.conflict_edges: return false
			if not s.get("hostile",false) and paid[k].data.has("branch_edges"): return false
			if not Delivery.valid_resume_cache(p,s,uid,prior_contacts): return false
			if p.program.get("carrier")=="compound":
				for bi in p.get("compound_traces",{}):
					var tr:Dictionary=p.compound_traces[bi]
					if tr.has("locks"):
						if not s.get("group",false) or not tr.locks.all(func(x):return x in s.ids and x!=uid and (not s.get("hostile",false) or opposing(s.conflict_edges,uid,x))): return false
						var prefix:Array=lock_prefix.get(k+":"+str(bi),[])
						if tr.locks.size()<prefix.size() or tr.locks.slice(0,prefix.size())!=prefix: return false
				for bi in p.get("compound_activations",{}):
					var activation:Dictionary=p.compound_activations[bi]
					var prev:Dictionary=prior_contacts.get(int(activation.serial),{})
					if prev.get("session")!=s.id or prev.get("rt",{}).get("attack")!=p.id or not Compound.activation_link(p.program,int(bi),activation,prev): return false
			for x in p.branch_rows:
				if x.target not in s.ids or x.target==uid or (s.get("hostile",false) and not opposing(s.conflict_edges,uid,x.target)): return false
			for bi in p.get("vm_traces",{}):
				var tr:Dictionary=p.vm_traces[bi]
				if tr.has("locks"):
					var previous:Array=lock_prefix.get(k+":"+str(bi),[])
					if tr.locks.size()<previous.size() or tr.locks.slice(0,previous.size())!=previous: return false
			closed[k]=true
	if not orphan_merges.is_empty(): return false
	for k in actual:
		if not closed.has(k): return false
	for n in hits:
		if not used_hits.has(n): return false
	return true
