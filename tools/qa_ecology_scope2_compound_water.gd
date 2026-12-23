extends "res://tools/qa_ecology_scope1_native.gd"
const Water=preload("res://runtime/ecology/ecology_skill_water.gd")
func fresh()->Model:
	var w:=super.fresh()
	w.continuous_space_enabled=true; w.continuous_ground_enabled=true
	return w
func run()->void:
	var mode:="compound"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="):mode=arg.trim_prefix("--case=")
	if mode not in ["compound","body","line"]:quit(2);return
	var species:="HORSEA" if mode=="line" else "SEAKING"
	var w:=fresh(); w.minute=420
	var a:Dictionary={}; var b:Dictionary={}
	for cell in w.water_cells.values():
		var p:=w.pos(cell)
		if w.Entities.water_depth(w,p)<2: continue
		for d in w.DIRS:
			var q:Vector2i=p+d
			if w.Entities.water_depth(w,q)<2: continue
			a=actor(w,species,p); b=actor(w,species,q)
			if not a.is_empty() and not b.is_empty() and Motor.queue_dive(w,a,p) and Motor.queue_dive(w,b,q): break
			if not a.is_empty(): w.animals.erase(a.uid)
			if not b.is_empty(): w.animals.erase(b.uid)
			a={}; b={}
		if not a.is_empty() and not b.is_empty(): break
	check(not a.is_empty() and not b.is_empty(),"two native aquatic bodies enter legal water-origin dive routes")
	if a.is_empty() or b.is_empty(): quit(1); return
	var start_a:=w.pos(a.cell); var start_b:=w.pos(b.cell)
	for i in range(90):
		Motor.advance_space(w,a); Motor.advance_space(w,b)
		if Water.ready(a) and Water.ready(b): break
	check(Water.ready(a) and Water.ready(b) and not a.rt_space.has("breath_used") and not b.rt_space.has("breath_used"),"actual submerged water breathers without air hypoxia ledger")
	if not Water.ready(a) or not Water.ready(b): quit(1); return
	check(Water.segment(w,Motor.point3(w,a),Motor.point3(w,b)),"physical shared liquid segment")
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var prior:Dictionary={"carrier":"part_contact","part":"mouth","mix":{"WATER":100},"condition":{"op":"gte","left":{"metric":"material_moisture"},"right":{"metric":"self_thirst"}},"vm":[{"op":"remember","slot":"r0","value":{"op":"sub","left":{"metric":"material_moisture"},"right":{"metric":"self_thirst"}}},{"op":"actuate","part":"tail"},{"op":"motion","param":"extension","value":{"metric":"r0"}},{"op":"aim","vector":{"x":{"metric":"target_dx"},"y":{"metric":"target_dy"},"z":{"metric":"target_dz"}}}],"payload":[{"kind":"damage","share":100,"when":{"op":"all","items":[{"op":"gte","metric":"r0","value":50},{"op":"eq","metric":"body_part","value":5}]}}]}
	var raw:Dictionary={"carrier":"compound","mix":{"WATER":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":50,"vm":prior.vm,"payload":prior.payload},{"carrier":"line","angle":0,"share":50,"after":{"lane":0,"delay":1,"inherit":true,"origin":"contact"},"vm":[{"op":"motion","param":"velocity","value":{"metric":"r0"}}]}]}
	if mode=="body":raw=prior
	elif mode=="line":
		raw=prior.duplicate(true);raw.carrier="line";raw.erase("part");raw.vm.remove_at(1);raw.vm[1].param="velocity";raw.payload[0].when={"op":"gte","metric":"r0","value":50}
	# Configure is allowed on the actual actors, not an imaginary move slot.
	check(P.configure(w,a,raw,"grammar") and P.configure(w,b,raw,"grammar"),"base-free vector water recipe and register effect")
	check(w.Combat.start_water(w,a,b),"native underwater spar starts")
	var id:=w.duel_of(a.uid)
	if id=="": quit(1); return
	var copy:Model=clone(w)
	check(copy!=null,"submerged real session restores")
	var receipt:Dictionary={}; var contacts:Array=[]
	for i in range(130):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.get("rt",{}).get("water_combat",false) and e.data.damage>0: receipt=e.data
		if not w.duels.has(id): break
	if mode=="compound":
		contacts=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("water_combat",false) and e.data.rt.get("branch_partial",false)); print("WATER_LANES ",contacts); check(contacts.size()>=2 and contacts[0].data.rt.air_contact.shape=="part_contact" and contacts[1].data.rt.air_contact.shape=="line" and contacts[1].data.rt.air_contact.has("activation") and Stamina.valid_cost(receipt,Cap.ID) and a.moves.is_empty() and b.moves.is_empty(),"actual native underwater body to remote transition")
	else:
		check(not receipt.is_empty() and Stamina.valid_cost(receipt,Cap.part_id("mouth") if mode=="body" else Cap.ID) and (mode!="body" or receipt.rt.air_contact.shape=="part_contact") and a.moves.is_empty() and b.moves.is_empty(),"actual native underwater hit, paid and no named move")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"actual underwater replay and contact history")
	for i in range(240):
		Motor.advance_space(w,a); Motor.advance_space(w,b)
		if not a.has("rt_space") and not b.has("rt_space"): break
	check(not a.has("rt_space") and not b.has("rt_space") and w.pos(a.cell)==start_a and w.pos(b.cell)==start_b and Motor.point3(w,a).z==0 and Motor.point3(w,b).z==0,"original aquatic dive resumes and returns to its water cell")
	print({"compound":"SCOPE2_COMPOUND_WATER ","body":"SCOPE2_WATER_BODY_QA ","line":"SCOPE2_WATER_QA "}[mode],checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
