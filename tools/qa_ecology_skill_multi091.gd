extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	for mode in ["mixed","damage"]:
		var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
		for actor in actors:
			var u=w.individual.unit(actor); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); actor.merge(u.state,true)
		var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"split":[{"angle":-5,"share":50,"payload":[{"kind":"damage","share":100}]},{"angle":0,"share":50,"vm":[{"op":"anchor"},{"op":"wait","ticks":10},{"op":"resume"}],"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}] if mode=="mixed" else [{"kind":"damage","share":100}]}]}
		check(P.compile(P.graph_for(recipe))==recipe and P.configure(w,a,recipe),mode+" canonical multi recipe")
		var invalid:=recipe.duplicate(true); invalid.erase("split")
		check(P.compile(invalid).is_empty(),mode+" multi needs explicit split")
		check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),mode+" stationary opponent")
		var s:=start(w,a,b); check(not s.is_empty(),mode+" real spar")
		if s.is_empty(): continue
		var copy:Model=null; var attempted:=false; var terminal:Dictionary={}
		for i in range(1100):
			w.advance_realtime(Motor.DT)
			if copy!=null: copy.advance_realtime(Motor.DT)
			if not w.duels.has(s.id): break
			var m:Dictionary=s.rt.motors[a.uid]
			if not attempted and m.attack.get("branch_rows",[]).size()==1:
				attempted=true; copy=clone(w)
				check(copy!=null,mode+" mid-cast between independent hits")
				if copy!=null:
					var bad:=w.snapshot(); bad.duels[s.id].rt.motors[a.uid].attack.branch_rows[0].amount+=1
					check(not copy.restore(bad),mode+" forged pending outcome rejected")
			var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
			if not found.is_empty(): terminal=found[0].data; break
		check(not terminal.is_empty(),mode+" one terminal cast summary")
		if terminal.is_empty(): continue
		print("MULTI_RECEIPT ",mode," ",terminal)
		var rows:Array=terminal.rt.branch_rows
		check(rows.size()==2 and rows[0].index!=rows[1].index and terminal.effect=="branch_multi",mode+" both actual child contacts")
		if rows.size()!=2: continue
		check(rows[0].amount>0 and (rows[1].effect=="speed" if mode=="mixed" else rows[1].amount>0),mode+" independent effects")
		var paid:=releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack)
		check(paid.size()==1 and Stamina.valid_cost(terminal,"SHADOWBALL") and a.skill_research.trials==1 and a.skill_research.hits==1,mode+" one SP debit and one research trial")
		check(terminal.branch_damage==P.Branch.total(rows),mode+" real summed HP damage")
		var archive:=P.observed_archive(w,a)
		check(archive.size()==1 and archive.values()[0].solution.serial==terminal.serial and is_equal_approx(float(archive.values()[0].objective),float(terminal.branch_damage)*60.0/float(terminal.stamina_cost)),mode+" research measures one completed paid cast")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),mode+" deterministic continuation")
		var restored:=clone(w); check(restored!=null,mode+" final save restore")
		if restored!=null:
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("branch_rows"):
					e.data.rt.branch_rows[1].index=e.data.rt.branch_rows[0].index; break
			check(not restored.restore(bad),mode+" duplicate branch rejected")
	print("SKILL091_MULTI_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
