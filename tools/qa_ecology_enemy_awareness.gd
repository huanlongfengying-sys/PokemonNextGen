extends "res://tools/qa_ecology_defense.gd"
func open_point(w:Model)->Vector2i:
	for y in range(32,42):
		for x in range(6,26):
			var p:=Vector2i(x,y); var ok:=true
			for dx in range(-3,5):
				for dy in range(-3,4):
					if not w.walkable(p+Vector2i(dx,dy)): ok=false
			if ok: return p
	return Vector2i(-1,-1)
func bird(w:Model,species:String,p:Vector2i)->Dictionary:
	var uid:=w.spawn(species,p,"MALE",false,[],true)
	if uid=="": return {}
	var a:Dictionary=w.animals[uid]
	a.size_value=0.0; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.activity="rest"
	w.Birds.remember_tackle(w,a)
	return a
func avoidance()->void:
	var w:=fixture(); var p:=open_point(w)
	var a:=larva(w,p); var b:=bird(w,"PIDGEY",p+Vector2i.RIGHT*3)
	check(not a.is_empty() and not b.is_empty(),"actual idle bird and larva placement")
	if a.is_empty() or b.is_empty(): return
	a.nature="TIMID"
	check(not b.has("bird_hunt") and w.Defense.senses_enemy(w,a,b),"idle non-hunting Pidgey is still recognized as natural enemy")
	var before:=Motor.point(a)
	w.Defense.tick(w,a)
	check(a.get("defense",{}).get("source")==b.uid and a.defense.kind=="enemy" and not a.defense.countered,"timid larva proactively avoids idle bird without damage")
	check(a.has("rt_walk") or a.has("rt_space") or w.Defense.concealed(w,a),"real escape or refuge action begins")
	for i in range(60): w.advance_realtime(0.1)
	check(Motor.point(a).distance_to(before)>0.1 or w.Defense.concealed(w,a),"actual escape displacement or refuge")
	check(events(w,"hit",a.uid).is_empty(),"awareness does not invent a hostile hit")
	check(clone(w)!=null,"enemy-awareness state persists")
func other_target()->void:
	var w:=fixture(); var p:=open_point(w)
	var b:=bird(w,"PIDGEOTTO",p)
	var a:=larva(w,p+Vector2i(2,0)); var other:=larva(w,p+Vector2i(0,3))
	if b.is_empty() or a.is_empty() or other.is_empty():
		check(false,"bystander fixture placement"); return
	b.hunger=50.0; other.nature="TIMID"
	for i in range(3): w.spawn("CATERPIE",p+Vector2i(10+i*2,5),"FEMALE",false,[],true)
	check(w.Birds.hunt_tick(w,b) and b.get("bird_hunt",{}).get("prey")==a.uid,"predator selects a different actual larva")
	w.Defense.tick(w,other)
	check(other.get("defense",{}).get("source")==b.uid and other.defense.kind=="enemy","non-target larva recognizes the hunting bird independently")
	check(w.Defense.natural_enemy(other,b) and not w.Defense.natural_enemy(other,a),"species relation excludes same-family animals")
	check(clone(w)!=null,"other-target awareness restores")
func drive()->void:
	var w:=fixture(); var p:=open_point(w)
	var a:Dictionary={}
	for i in range(12):
		a=larva(w,p)
		if a.is_empty(): break
		a.nature="BRAVE"
		if float(w.Defense.Traits.traits(a).courage)>=0.60: break
		w.animals.erase(a.uid); a={}
	var b:=bird(w,"PIDGEY",p+Vector2i.RIGHT)
	if a.is_empty() or b.is_empty():
		check(false,"defender placement"); return
	a.nature="BRAVE"; a.size_value=0.0
	w.individual.update_level(a,30)
	w.individual.rest_recovery(w,a)
	print("DRIVE_SETUP ",a.cell," ",b.cell," hp=",a.hp,"/",b.hp," traits=",w.Defense.Traits.traits(a)," grounded=",w.Defense.grounded(a),"/",w.Defense.grounded(b)," ready=",w.Combat.can_continue(a),"/",w.Combat.can_continue(b)," senses=",w.Defense.senses_enemy(w,a,b)," spacing=",w.Combat.legal_spacing(a,b,w.pos(b.cell)-w.pos(a.cell),true)); var ready:=w.Defense.willing_to_drive(w,a,b)
	check(ready and w.Combat.legal_spacing(a,b,w.pos(b.cell)-w.pos(a.cell),true),"healthy strong brave larva can drive off a nearby bird")
	check(not w.Combat.start_defense(w,a.uid,b.uid),"cannot attack without actual threat detection")
	var before:int=b.hp; var ent:float=a.entertainment
	w.Defense.tick(w,a)
	var id:=w.duel_of(a.uid)
	check(id!="" and a.defense.kind=="enemy" and a.defense.countered,"proactive Tackle uses existing battle session before any hostile hit")
	if id!="":
		check(clone(w)!=null,"active proactive defense saves")
		for i in range(280):
			w.advance_realtime(0.1)
			if w.duel_of(a.uid)=="": break
		var paid:=events(w,"rt_move_released",a.uid)
		var acts:=events(w,"battle_action",a.uid)
		print("DRIVE_RESULT birdHP=",before,"->",b.hp," paid=",paid.size()," actions=",acts)
		check(paid.size()==1 and acts.size()==1 and w.duel_of(a.uid)=="","one stamina-paid real collision attempt resolves")
		check(w.totals.get("spar_completed",0)==0 and a.entertainment<=ent,"no friendly rewards from enemy defense")
		check(clone(w)!=null,"settled proactive defense restores")
func run()->void:
	avoidance(); other_target(); drive()
	print("ENEMY_AWARENESS_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
