extends "res://tools/qa_ecology_skill_capability112.gd"
func new_model()->Model:
	var w:=super.new_model()
	w.individual.load_family(true)
	return w
func run()->void:
	var all_success:bool="--all-success" in OS.get_cmdline_user_args()
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	for v in [a,b]:
		if all_success:w.individual.update_level(v,40)
		v.moves=[]; v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.nature="JOLLY"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var u=w.individual.unit(a);u.learn_move("IRONTAIL");a.merge(u.state,true)
	check(P.Energy.native_known(w,a,"STEEL"),"actual catalog steel permission")
	var raw:Dictionary={"carrier":"compound","mix":{"ELECTRIC":65,"STEEL":35},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":35,"mix":{"STEEL":100},"vm":[{"op":"remember","slot":"r0","value":{"metric":"self_hp"}}]},{"carrier":"part_contact","part":"tail","angle":0,"share":35,"mix":{"ELECTRIC":100},"vm":[{"op":"remember","slot":"r0","value":{"metric":"material_conductivity"}},{"op":"motion","param":"extension","value":{"metric":"r0"}}]},{"carrier":"line","angle":0,"share":30,"mix":{"ELECTRIC":100},"vm":[{"op":"remember","slot":"r0","value":{"metric":"self_hp"}}],"payload":[{"kind":"damage","share":100,"when":{"op":"gte","metric":"r0","value":50}}]}]}
	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p),"independent three-lane recipe")
	if p.is_empty(): quit(1); return
	check(P.same_recipe(P.invention_graph(raw),p),"compound graph roundtrip")
	var bad:=raw.duplicate(true); bad.split[0].share=40
	check(P.compile(bad).is_empty(),"reject overallocated energy")
	bad=raw.duplicate(true); bad.split[0].part="wing"
	check(not P.knows(w,a,P.compile(bad)),"reject unavailable anatomy")
	check(P.configure(w,a,raw) and P.configure(w,b,{"carrier":"line","mix":{"ELECTRIC":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"configure no-slot pair")
	var s:=start(w,a,b); check(not s.is_empty(),"accepted ordinary spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var receipt:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.motors[a.uid].phase=="dash":
			attempted=true; copy=clone(w)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==p.base and e.data.rt.has("branch_rows"))
		if not found.is_empty(): receipt=found[0].data; break
	print("RESULTS ",results(w))
	check(not receipt.is_empty() and receipt.rt.branch_rows.size()==3,"three actual native lane contacts")
	if not receipt.is_empty():
		check(Stamina.valid_cost(receipt,p.base) and releases(w).filter(func(e):return e.uid==a.uid).size()==1,"exactly one SP debit")
		var rows:Dictionary=a.skill_research.get("lane_experience",{})
		check(rows.size()==3 and rows.values().all(func(x):return x.contacts==1) and rows["0"].success==int(all_success) and rows["1"].success==1 and rows["2"].success==1,"each actual lane has distinct earned progress")
		var shares:=P.Energy.success_shares(w,p,receipt,p.mix,true)
		print("LANE_ENERGY ",shares," ",a.get("energy_mastery",{}))
		check(shares==(p.mix if all_success else {"ELECTRIC":65}) and ((P.Energy.row(a,"STEEL").control>0) if all_success else P.Energy.row(a,"STEEL").control==0) and P.Energy.row(a,"ELECTRIC").control>0,"actual resisted lane gains no control while two successful lanes do")
		var missing:Dictionary=receipt.duplicate(true)
		missing.rt.branch_rows=missing.rt.branch_rows.filter(func(x):return P.Delivery.branch(p,int(x.index))!=0)
		var partial:=P.Energy.success_shares(w,p,missing,p.mix,true)
		check(not partial.has("STEEL") and partial.get("ELECTRIC")==65,"removing the resisted lane leaves exact successful shares")
		var forged_lane:=w.snapshot()
		forged_lane.animals[a.uid].skill_research.lane_experience["0"].success=2
		check(not new_model().restore(forged_lane),"forged lane mastery refused")

		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact active and completed save replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.uid==a.uid and e.kind=="battle_action" and e.data.rt.get("branch_partial",false):
				e.data.rt.carrier.share=95; break
		check(not new_model().restore(bad),"forged lane share refused")
	print("SCOPE2_COMPOUND ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
