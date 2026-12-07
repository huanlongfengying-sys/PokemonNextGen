extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func leaf(p:Dictionary,guard:String="always")->Dictionary:
	return {"when":guard,"recipe":p}
func run()->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for x in actors:
		var unit=w.individual.unit(x); unit.learn_move("STRINGSHOT"); unit.learn_move("EMBER"); x.merge(unit.state,true)
	var net:=P.native_recipe(w,"STRINGSHOT"); var fire:=P.native_recipe(w,"EMBER"); var tackle:=P.native_recipe(w,"TACKLE")
	check(not tackle.is_empty() and P.native_valid(w,tackle),"ordinary Tackle is a chain leaf")
	# Two nested composites, seven non-damaging leaves and final real fire.
	var plan:Dictionary={"mode":"sequence","steps":[leaf(net),{"when":"always","mode":"selector","steps":[leaf(fire,"wounded"),{"when":"always","mode":"sequence","steps":[leaf(net),leaf(net),leaf(net),leaf(net),leaf(net),leaf(net)]}]},leaf(fire)]}
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible,"actual tree editor entrance")
	ed.open_tree(); check(ed.tree_dialog.visible,"actual advanced tree dialog")
	# Use actual editor controls to create and extend a composite. Then
	# load the larger test plan into the same editor for submission.
	ed.tree_path=[]; ed.edit_tree("selector")
	check(P.chain_shape(ed.tree_plan) and ed.tree_plan.steps.back().mode=="selector","editor creates nested selector")
	ed.tree_plan=plan.duplicate(true); ed.tree_path=[]; ed.rebuild_tree()
	check(not ed.tree_dialog.get_ok_button().disabled,"nested eight executed leaves admitted")
	ed.tree_dialog.confirmed.emit(); ed.tree_dialog.hide(); ed.hide()
	check(a.get("skill_chain",{})==plan,"actual UI commits nested plan")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[leaf(net),leaf(net)]}),"non-damaging partner chain")
	var observed:Array=[]; var sessions:Dictionary={}; var replay_ok:=true
	for bout in range(8):
		if bout>0:
			# Controlled recovery fixture: advances actual elapsed clock,
			# normal rest and ordinary invitation gates. Never edits progress.
			var limit:int=w.minute+1440
			while w.minute<limit and (not Combat.eligible(w,a) or not Combat.eligible(w,b)) and w.duels.is_empty():
				w.tick()
				for x in actors:
					for i in range(48): Stamina.step(x)
			if not w.duels.is_empty(): Combat.finish(w,w.duels.keys()[0],"interrupted")
			# A controlled next spar uses the same identity, SP ledger and
			# legal venue; set fixture readiness only, not receipts/cursor.
			for x in actors:
				if x.leisure_id!="": w.Leisure.remove(w,x,"interrupted")
				x.activity="rest"; x.energy=98.0; x.hunger=5.0; x.thirst=5.0; x.sleep_pressure=0.0; x.stress=0.0; x.spar_retry=w.minute
				if x.attached!="": w.detach(x)
			# Legal positions are from the original fixture; no live save.
			var p:=point(w)
			for j in range(actors.size()):
				var x:Dictionary=actors[j]
				x.cell=w.xy(p+Vector2i(j,0)); x.erase("rt_position"); x.erase("rt_walk"); x.erase("rt_space")
		var s:=start(w,a,b)
		check(not s.is_empty(),"real bout %d admitted"%(bout+1))
		if s.is_empty():
			for x in actors: print("BLOCKED_ACTOR ",x.uid," eligible=",Combat.eligible(w,x)," hp=",x.hp," injury=",w.Injury.needs_rest(x)," act=",x.activity," leisure=",x.leisure_id," play=",x.play_partner," court=",x.courtship," defense=",x.get("defense",{})," pos=",x.cell," energy=",x.energy," minute=",w.minute," retry=",x.get("spar_retry")," native_ready=",RT.native_ready(x)," rel=",x.relationships)
			print("BLOCKED_VENUE ",Combat.venue(w,a,b)," duels=",w.duels)
			break
		var copy:Model=null; var attempted:=false
		for i in range(1700):
			w.advance_realtime(Motor.DT)
			if copy!=null: copy.advance_realtime(Motor.DT)
			elif not attempted and releases(w).any(func(e):return e.uid==a.uid and e.data.get("session")==s.id and e.data.has("chain")):
				attempted=true; copy=clone(w)
			if not w.duels.has(s.id): break
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.get("session")==s.id)
		for e in rows:
			if not e.data.has("chain"): replay_ok=false
			else: observed.append(e.data.chain.path.duplicate()); sessions[s.id]=true
		replay_ok=replay_ok and copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null
		print("NEST_BOUT ",bout+1," paths=",observed," progress=",a.get("skill_chain_progress",{}))
		if observed.size()>=8: break
	var expected:Array=[[0],[1,1,0],[1,1,1],[1,1,2],[1,1,3],[1,1,4],[1,1,5],[2]]
	check(observed.size()>=8 and observed.slice(0,8)==expected and sessions.size()>1,"all eight actual paid instructions in order across bouts")
	check(replay_ok,"no fallback tackle, deterministic per-bout save and resume")
	check(results(w).any(func(e):return e.uid==a.uid and e.data.move=="EMBER" and e.data.has("chain")),"final fire release really settles")
	var copy:=clone(w); check(copy!=null,"persistent final chain reload")
	if copy!=null:
		var bad:=w.snapshot(); bad.animals[a.uid].skill_chain_progress.path=[1,1,0] if a.skill_chain_progress.path==[0] else [0]
		check(not copy.restore(bad),"forged progress refused")
	scene.free(); print("SKILL083_TREE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
