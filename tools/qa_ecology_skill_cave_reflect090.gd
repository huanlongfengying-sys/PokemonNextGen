extends "res://tools/qa_cave035_combat.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=W.new()
	w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.setup(20261204)
	var actors:Array=[]
	for a in w.animals.values():
		if a.species_id=="RATTATA": actors.append(a)
		if actors.size()==2: break
	if actors.size()!=2: check(false,"fixture"); quit(1); return
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]; var c:Dictionary=w.caves["burrow:0001"]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"turn","degrees":-90},{"op":"reflect","count":1},{"op":"after_bounce","count":1},{"op":"shape","form":"line"},{"op":"track","rate":10}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in actors:
		p.size_value=0.5; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.stress=0.0; p.social=10.0; p.cleanliness=100.0; p.nature="JOLLY"
		for k in p.contest: p.contest[k]=200
		var unit=w.individual.unit(p)
		var j:=0
		for move in ["SHADOWBALL","GUST"]:
			if not unit.state.moves.any(func(m):return m.id==move): unit.learn_move(move,-1 if unit.state.moves.size()<4 else j)
			j+=1
		p.merge(unit.state,true)
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"learned reflection recipe")
		p.cell=c.portals[0].surface.duplicate()
		check(C.enter(w,p,c.id,0),"actual cave entrance")
		p.underground.cell=[4,7] if p.uid==a.uid else [5,7]; p.activity="rest"
	a.direction=6; b.direction=4
	check(C.tile(c,Vector2i(4,6)).is_empty() and not C.tile(c,Vector2i(4,7)).is_empty(),"actual solid rock beside room")
	check(C.start_spar(w,a,b),"actual underground spar")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var copy:W=null; var bounced:=false; var changed:=false; var attempted:=false
	for i in range(1100):
		w.advance_realtime(M.DT)
		if copy!=null: copy.advance_realtime(M.DT)
		if not w.duels.has(id): break
		var m:Dictionary=w.duels[id].rt.motors[a.uid]
		if m.phase!="dash" or not m.attack.get("vm_traces",{}).has("0"): continue
		var child:=Carrier.branch_attack(m.attack,0)
		if child.trace.bounces.is_empty(): continue
		if not attempted:
			attempted=true; bounced=true
			var row:Dictionary=child.trace.bounces[0]
			var h:=M.unpack(m.heading); var n:=int(row.age)
			check(C.tile(c,w.pos(row.cell)).is_empty(),"reflection is from real rock cell")
			check(Carrier.point(child,h,n).distance_to(Carrier.point(child,h,n-1))<0.001,"collision does not penetrate rock")
			check(Carrier.valid_trace(child,int(m.age),h),"swept reflection proof")
			copy=clone(w); check(copy!=null,"live reflection saves")
			if copy!=null:
				var bad:=w.snapshot(); bad.duels[id].rt.motors[a.uid].attack.vm_traces["0"].bounces[0].normal=[0,0]
				check(not copy.restore(bad),"forged normal rejected")
		elif Carrier.current_shape(child,int(m.age))=="line":
			changed=true; break
	check(bounced and w.events.any(func(e):return e.kind=="skill_reflected" and e.uid==a.uid),"actual cave reflection")
	check(changed,"after-bounce instruction changes shape")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"deterministic post-bounce continuation")
	print("SKILL090_CAVE_REFLECT_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
