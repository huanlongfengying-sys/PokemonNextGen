extends "res://tools/qa_ecology_realtime_tackle.gd"
const Cognition=preload("res://runtime/ecology/ecology_combat_cognition.gd")
const Experience=preload("res://runtime/ecology/ecology_experience.gd")
func trial(smart:int,fast:bool,familiar:bool,obstacle:bool=false,level:int=1)->Dictionary:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	a.iv.SPEED=0; b.iv.SPEED=31 if fast else 0; b.ev.SPEED=252 if fast else 0; b.contest.smart=smart; b.nature="TIMID"
	if level>1:
		if not w.individual.update_level(b,level): return {}
		b.hp=Vitals.maximum(b)
	if familiar:
		# Explicit history fixture, not a fake reward path. Real learning
		# and duplicate prevention are tested independently below.
		b.move_memory={"TACKLE":{"seen":20,"hit":5,"avoided":5,"last_serial":20}}
		w.totals.battle_serial=20
	var s:=start(w,a,b)
	if s.is_empty(): return {}
	# A genuinely prepared attack is already visible before the next
	# physics frame. The defender still has an available Tackle.
	check(RT.arm(w,s,a,b),"attacker actually prepares")
	var before:=Motor.point(b); var hp:int=b.hp; var sp:=Stamina.units(b)
	if obstacle: w.player_obstacle=w.pos(b.cell)+Vector2i.DOWN
	var saved:=false; var deterministic:=true; var copy:Model=null; var legal:=true
	for i in range(160):
		var old:=Motor.point(b)
		w.advance_realtime(Motor.DT)
		if copy!=null:
			copy.advance_realtime(Motor.DT)
			deterministic=deterministic and norm(copy.snapshot())==norm(w.snapshot())
		if Motor.point(b).distance_to(old)>Motor.COMBAT_MAX_PX*Motor.DT+0.01: legal=false
		var notices:=w.events.filter(func(e):return e.kind=="rt_evade_started" and e.uid==b.uid)
		if not saved and not notices.is_empty():
			saved=true
			check(Stamina.valid_cost(notices[0].data,"EVADE") and Stamina.units(b)<=sp-Stamina.cost("EVADE"),"real dodge debit")
			copy=clone(w)
			check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"in-flight cognition and dodge save")
			if copy!=null: copy.player_obstacle=w.player_obstacle
		if not results(w).is_empty(): break
	var evades:=w.events.filter(func(e):return e.kind=="rt_evade_started" and e.uid==b.uid)
	var result:Dictionary=results(w)[0].data if not results(w).is_empty() else {}
	var cue:Dictionary=evades[0].data if not evades.is_empty() else {}
	check(legal and deterministic,"bounded and deterministic physical response")
	check(not cue.is_empty() and evades.size()==1,"exactly one emergency debit for visible attack, despite ready Tackle")
	check(not result.is_empty() and b.get("move_memory",{}).has("TACKLE"),"settled real attack teaches specific move")
	var row:Dictionary=b.get("move_memory",{}).get("TACKLE",{})
	if not row.is_empty():
		check(not Experience.observe_move(b,"TACKLE",int(row.last_serial),false,false),"duplicate experience serial rejected")
		check(Experience.move_familiarity(b,"GUST")==0.0,"Tackle experience cannot teach Gust")
	check(clone(w)!=null,"post-result cognition save")
	print("COGNITION_TRIAL ",JSON.stringify({"smart":smart,"fast":fast,"familiar":familiar,"obstacle":obstacle,"cue":cue,"effect":result.get("effect"),"proof":result.get("rt",{}),"travel":str(Motor.point(b)-before),"hp_loss":hp-int(b.hp),"memory":row}))
	return {"cue":cue,"result":result,"row":row,"w":w,"a":a,"b":b,"s":s}
func hidden_case()->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var s:=start(w,a,b)
	if s.is_empty(): check(false,"hidden test session"); return
	# An opaque intervening tree is installed by the normal world setup;
	# find an actual obstructed line rather than setting an invisible flag.
	var found:=false
	for r in w.resources.values():
		if r.kind!="tree": continue
		var root_cell:=w.pos(r.cell)
		var left:=root_cell+Vector2i(-2,0); var right:=root_cell+Vector2i(2,0)
		if not w.walkable(left) or not w.walkable(right): continue
		a.cell=w.xy(left); b.cell=w.xy(right); a.erase("rt_position"); b.erase("rt_position"); a.direction=6; b.direction=4
		if not Cognition.visible(w,b,a): found=true; break
	check(found,"actual occluded line of sight")
	if not found: return
	var m:Dictionary=s.rt.motors[a.uid]
	m.phase="windup"; m.heading=[1.0,0.0]; m.intent_tick=int(s.rt.ticks)
	Cognition.observe(w,s,b,a)
	check(not s.rt.motors[b.uid].has("threat") and not RT.arm(w,s,b,a),"occluded cue neither identified nor targeted")
func run()->void:
	var novice:=trial(0,true,false)
	var smart:=trial(255,true,false)
	var learned:=trial(255,true,true)
	var slow:=trial(255,false,false)
	var blocked:=trial(255,true,true,true,25)
	var speedy:=trial(255,true,false,false,40)
	if [novice,smart,learned,slow,blocked,speedy].all(func(v):return not v.is_empty() and not v.cue.is_empty()):
		check(smart.cue.decide-smart.cue.first<novice.cue.decide-novice.cue.first and smart.cue.identify-smart.cue.first<novice.cue.identify-novice.cue.first,"smart shortens actual recognition and judgment")
		check(learned.cue.decide-learned.cue.first<smart.cue.decide-smart.cue.first,"specific familiarity shortens actual decision")
		check(speedy.cue.react-speedy.cue.first<slow.cue.react-slow.cue.first and Experience.move_familiarity(speedy.b,"GUST")==0.0,"canonical SPD growth shortens actual nervous response, no blanket familiarity")
		check(blocked.cue.direction[1]<0 or absf(float(blocked.cue.direction[1]))<0.01,"blocked positive side selects reachable alternative")
		check(slow.result.get("effect")=="damage" and int(slow.row.hit)>0 and int(slow.row.avoided)==0,"slow body is actually hit despite timely decision and paid dodge")
		check(learned.result.get("effect")=="miss" and learned.result.rt.has("evade") and int(learned.row.avoided)>5,"actual missed attack yields swept proof and specific learning")
		var w:Model=learned.w; var save:=w.snapshot(); var copy:=clone(w)
		if copy!=null:
			var forged:=save.duplicate(true)
			for e in forged.events:
				if e.kind=="rt_evade_started": e.data.stamina_cost=1; break
			check(not copy.restore(forged) and norm(copy.snapshot())==norm(save),"forged evade debit rejected transactionally")
			forged=save.duplicate(true)
			for e in forged.events:
				if e.kind=="battle_action" and e.data.rt.has("evade"): e.data.rt.evade.sweep.before[0]+=1000; break
			check(not copy.restore(forged),"forged dodge geometry rejected")
	else: check(false,"all controlled cue comparisons completed")
	hidden_case()
	print("COMBAT_COGNITION_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
