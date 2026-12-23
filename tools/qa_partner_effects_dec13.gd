extends "res://tools/qa_partner_growth_dec13.gd"
func probe_fixture(w)->void:
	var src:=FileAccess.get_file_as_string("res://runtime/ecology/caterpie_world.gd").split("\n")
	var inside:=false
	for i in range(src.size()):
		if src[i].begins_with("func "):inside=src[i].begins_with("func restore(")
		if inside:src[i]=src[i].replace("return false","return _qa_reject("+str(i+1)+")")
	var script:=GDScript.new()
	script.source_code="\n".join(src)+"\nfunc _qa_reject(line:int)->bool:\n\tprint(\"GAS_RESTORE_LINE \",line)\n\treturn false\n"
	if script.reload()!=OK:return
	var c=script.new()
	c.spatial_motion_enabled=true;c.realtime_combat_enabled=true;c.continuous_ground_enabled=true
	c.individual.load_kanto()
	print("GAS_PROBE ",c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))))
func powder()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"BULBASAUR","OVERGROW","SLEEPPOWDER")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","THICKFAT","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"powder bodies");return
	learn(a,w,"STUNSPORE");learn(a,w,"TACKLE");prepare(w,a,"training",10)
	var s:=duel(w,a,b)
	check(not s.is_empty() and Partner.legacy_identity(w,a)=="","ordinary trained Bulbasaur is not an exclusive partner")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","defend")
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","SLEEPPOWDER",b.uid).ok,"paid sleep order")
	var sleep:=result_for(w,s,a,"SLEEPPOWDER")
	print("SLEEP ",JSON.stringify(sleep))
	check(not sleep.is_empty() and b.status=="SLEEP","actual powder induced sleep")
	if b.status!="SLEEP":return
	ready(w,s,a)
	print("POWDER_DIAG ",JSON.stringify({"ready":Partner.effect_ready(w,s,a,"powder"),"traits":Partner.combat_specialties(w,a),"energy":a.energy,"status":b.status,"turns":b.status_turns,"minute":w.minute,"tick":s.rt.ticks,"events":w.recent_events("battle_action")}))
	check(not Partner.powder_witness(w,s,a,b).is_empty(),"same current source witness")
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","STUNSPORE",b.uid).ok,"paid second powder")
	var converted:=result_for(w,s,a,"STUNSPORE")
	print("CONVERSION ",JSON.stringify(converted))
	check(not converted.is_empty() and b.status=="PARALYSIS" and converted.rt.status_effect.has("conversion"),"actual contact replaced sleep")
	check(not Partner.effect_ready(w,s,a,"powder"),"once per session")
	check(clone(w)!=null,"conversion and provenance restore")
func recharge_case(ko:bool)->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"SNORLAX","THICKFAT","HYPERBEAM")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","THICKFAT","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"recharge bodies");return
	prepare(w,a,"victory",5);w.individual.update_level(b,35);b.hp=Vitals.maximum(b)
	var s:=duel(w,a,b)
	if s.is_empty():check(false,"recharge native duel");return
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","defend")
	if ko:b.hp=1
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","HYPERBEAM",b.uid).ok,"paid hyper beam")
	var d:=result_for(w,s,a,"HYPERBEAM")
	print("RECHARGE ",ko," ",JSON.stringify(d)," cooldown=",Stamina.cooldown(a,"HYPERBEAM"))
	check(not d.is_empty() and d.damage>0 and (d.hp_after==0)==ko,"actual contact and intended KO branch")
	check(Stamina.recharging(a)!=ko and Stamina.cooldown(a,"HYPERBEAM")>0 and w.recent_events("partner_tactical_effect").size()==int(ko),"KO alone clears recharge, retains paid cooldown")
	var c:=clone(w)
	if c==null:diagnostics(w);probe_fixture(w)
	check(c!=null,"recharge restore")
func field_training()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"CHARMANDER","BLAZE","EMBER")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","THICKFAT","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"field training bodies");return
	prepare(w,a,"company",3)
	var recipe:=RT.Program.native_recipe(w,"EMBER")
	check(RT.Program.configure(w,a,recipe),"select known native move for training")
	var s:=duel(w,a,b)
	if s.is_empty():check(false,"field training bout");return
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","defend")
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","EMBER",b.uid).ok,"paid native move order")
	var d:=result_for(w,s,a,"EMBER")
	print("FIELD_TRAINING ",JSON.stringify(d))
	check(not d.is_empty() and d.damage>0 and a.skill_research.hits==1 and Partner.count(a,w.Trainer.PLAYER,"training")==1,"real combat develops selected recipe and training specialty")
	check(not Partner.earned(w,a,w.Trainer.PLAYER,"training","repeat",b.uid,720),"no repeated training reward")
	check(clone(w)!=null,"field training canonical restore")
func run()->void:
	powder();recharge_case(false);recharge_case(true);field_training()
	print("PARTNER_EFFECTS ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
