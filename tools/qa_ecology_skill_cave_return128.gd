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
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":[{"kind":"damage","share":100}],"multi":true,"delivery":{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":5},{"op":"relaunch","turn":180,"return":true,"vm":[{"op":"wait","ticks":4},{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"track","rate":10}]},{"op":"attach","interval":5}]}}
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
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"learned re-entry recipe")
		p.cell=c.portals[0].surface.duplicate()
		check(C.enter(w,p,c.id,0),"actual cave entrance")
		p.underground.cell=[4,7] if p.uid==a.uid else [5,7]; p.activity="rest"
	a.direction=6; b.direction=4
	check(C.tile(c,Vector2i(4,6)).is_empty() and not C.tile(c,Vector2i(4,7)).is_empty(),"actual solid rock beside room")
	check(C.start_spar(w,a,b),"actual underground spar")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var copy:W=null; var attempted:=false; var clear:=false; var terminal:Dictionary={}
	for i in range(1100):
		w.advance_realtime(M.DT)
		if copy!=null: copy.advance_realtime(M.DT)
		if not w.duels.has(id): break
		var m:Dictionary=w.duels[id].rt.motors[a.uid]
		if m.attack.get("branch_rows",[]).size()==2:
			var seed:=P.Delivery.resume_for(w,m,0)
			if seed.has("trace"):
				var pos:Vector2=P.Delivery.resume_state(seed,recipe.carrier,int(m.age)).point
				if Carrier.fraction(b,pos,pos,M.point(b),recipe.carrier)<0:
					clear=true
					if not attempted:
						attempted=true; copy=clone(w); check(copy!=null,"actual underground resumed trajectory restores")
		var found:=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(clear,"actual departure from underground host")
	var parts:=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("branch_partial",false))
	check(not terminal.is_empty() and parts.size()==4 and parts.all(func(e):return e.data.target==b.uid and e.data.rt.cave==c.id),"four actual cave contacts")
	if parts.size()==4:
		var seed:Dictionary=parts[2].data.rt.carrier.resume
		check(seed.origin==parts[1].data.rt.carrier.attachment.center and seed.trace.uid==b.uid and parts[3].data.rt.carrier.attachment.serial==parts[2].data.serial,"actual cave reflight and reattachment")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact underground continuation")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.rt.get("carrier",{}).has("resume"): e.data.rt.carrier.resume.origin[0]+=32; break
		check(not W.new().restore(bad),"forged underground origin rejected")
	print("SKILL128_CAVE_RETURN_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
