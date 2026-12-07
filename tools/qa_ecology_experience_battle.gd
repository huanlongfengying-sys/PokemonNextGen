extends "res://tools/qa_ecology_enemy_awareness.gd"
func run()->void:
	var w:=fixture(); var p:=open_point(w); var a:Dictionary={}
	for i in range(12):
		a=larva(w,p)
		if a.is_empty(): break
		a.nature="BRAVE"
		if float(w.Defense.Traits.traits(a).courage)>=0.60: break
		w.animals.erase(a.uid); a={}
	var b:=bird(w,"PIDGEY",p+Vector2i.RIGHT)
	check(not a.is_empty() and not b.is_empty(),"real opposing individuals")
	if a.is_empty() or b.is_empty(): quit(1); return
	a.size_value=0.0; b.size_value=0.0
	# Explicit isolated initial condition: previously injured same-level bird.
	# No HP modification, injected receipt, or scripted result after launch.
	b.hp=1
	var old:int=a.exp; var before_ev:int=a.ev.ATTACK
	check(a.level==b.level and w.Defense.willing_to_drive(w,a,b),"equal-level voluntary defense with real initial injury")
	w.Defense.tick(w,a)
	var id:=w.duel_of(a.uid)
	check(id!="","actual realtime defense session started")
	for i in range(300):
		w.advance_realtime(0.1)
		if w.duel_of(a.uid)=="": break
	var earned:Array=events(w,"experience_gained",a.uid).filter(func(e):return e.data.reason=="battle_victory" and e.data.proof.get("session")==id)
	var impacts:Array=events(w,"hit",b.uid).filter(func(e):return e.data.get("session")==id and e.data.get("rt",{}).get("reason")=="contact")
	var expected:=floori(float(w.individual.species(b).base_exp)*float(b.level)/5.0)
	check(b.hp==0 and impacts.size()==1 and earned.size()==1 and a.exp-old==expected and earned[0].data.amount==expected,"one actual KO grants full same-level native base EXP")
	check(int(a.ev.ATTACK)-before_ev==int(w.individual.species(b).evs.ATTACK),"native effort yield settled once on real KO")
	var saved:=norm(w.snapshot()); w.Combat.finish(w,id,"knockout")
	check(norm(w.snapshot())==saved,"duplicate finish cannot farm EXP or EV")
	check(clone(w)!=null,"post-award EXP/EV and physical receipts restore")
	print("XP_COMBAT exp=",old,"->",a.exp," ev=",before_ev,"->",a.ev.ATTACK," checks=",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
