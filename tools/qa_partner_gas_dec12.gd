extends "res://tools/qa_partner_cycles_dec12.gd"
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
func run()->void:
	var w:=fresh();var p:=point(w)
	var sun:=make(w,p,"VULPIX","DROUGHT","EMBER")
	var gas:=make(w,p+Vector2i.RIGHT,"KOFFING","NEUTRALIZINGGAS","TOXIC")
	var immune:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","IMMUNITY","TACKLE")
	var foe:=make(w,p+Vector2i(2,1),"JIGGLYPUFF","COMPETITIVE","POUND")
	var edges:Array=[{"source":sun.uid,"target":gas.uid,"self_intent":true},{"source":immune.uid,"target":gas.uid,"self_intent":true},{"source":immune.uid,"target":foe.uid,"self_intent":true},{"source":sun.uid,"target":foe.uid,"self_intent":true}]
	for edge in edges:w.event("actor_engagement_intent",edge.source,{"edge":edge.duplicate(true)})
	if not RT.Group.start(w,[sun.uid,gas.uid,immune.uid,foe.uid],true,edges):check(false,"native four-actor encounter");quit(1);return
	var s:Dictionary=w.duels[w.duel_of(gas.uid)]
	check(Ability.ability(w,immune)=="NONE" and immune.ability=="IMMUNITY" and Ability.ability(w,sun)=="NONE","gas suppresses actual ally and enemy abilities without rewriting genes")
	check(RT.Program.EnvironmentSkill.weather(s,w)=="" and s.rt.motors[sun.uid].gas_entry_pending=="DROUGHT","initial Drought cannot fire during gas")
	var initial:=clone(w)
	check(initial!=null,"suppressed native battle restores")
	if initial==null:diagnostics(w);probe_fixture(w)
	RT.Command.bind_direct(w,gas.uid)
	check(RT.Command.issue_direct(w,gas.uid,"move","TOXIC",immune.uid).ok,"actual toxic order")
	var d:=contact(w,s,gas)
	print("GAS_CONTACT ",JSON.stringify(d))
	check(not d.is_empty() and d.target==immune.uid and d.rt.get("status_effect",{}).get("applied",false) and immune.status=="TOXIC","real paid Toxic penetrates suppressed Immunity")
	var status_clone:=clone(w)
	check(status_clone!=null,"status under gas restores")
	if status_clone==null:diagnostics(w)
	if not w.duels.has(s.id):check(false,"encounter remains active");quit(1);return
	check(RT.Group.withdraw_member(w,s,gas.uid,true),"native forced withdrawal retires gas body")
	check(Ability.ability(w,immune)=="IMMUNITY" and immune.ability=="IMMUNITY" and Ability.ability(w,sun)=="DROUGHT","other abilities restore immediately")
	check(immune.status=="NONE" and immune.status_turns==0,"restored Immunity cures poison applied during gas")
	check(RT.Program.EnvironmentSkill.weather(s,w)=="sun" and not s.rt.motors[sun.uid].has("gas_entry_pending"),"deferred Drought starts once on real withdrawal")
	var starts:int=w.recent_events("ability_weather_started").size()
	Ability.resume_entries(w,s)
	check(w.recent_events("ability_weather_started").size()==starts,"no duplicate entry after suppression ends")
	var final_clone:=clone(w)
	check(final_clone!=null,"retired gas and resumed weather survive canonical load")
	if final_clone==null:diagnostics(w)
	print("PARTNER_GAS ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
