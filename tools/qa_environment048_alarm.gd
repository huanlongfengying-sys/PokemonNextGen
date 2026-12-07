extends "res://tools/qa_environment045_interactions.gd"
const Life=preload("res://runtime/ecology/ecology_bird_life.gd")
func _initialize()->void:
	var w:=fixture()
	var p:=Vector2i(-1,-1)
	for y in range(30,w.HEIGHT-3):
		for x in range(3,w.WIDTH-3):
			var base:=Vector2i(x,y)
			var clear:=true
			for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
				if not w.walkable(base+d) or w.resource_at(base+d)!="": clear=false; break
			if clear: p=base; break
		if p.x>=0: break
	if p.x<0: quit(1); return
	var caller:=animal(w,"PIDGEY",p)
	var attacker:=animal(w,"CATERPIE",p+Vector2i.DOWN)
	var young:=animal(w,"PIDGEY",p+Vector2i.LEFT)
	var adult:=animal(w,"PIDGEOTTO",p+Vector2i.RIGHT)
	check(not caller.is_empty() and not attacker.is_empty() and not young.is_empty() and not adult.is_empty(),"isolated physical alarm fixture")
	if caller.is_empty() or attacker.is_empty() or young.is_empty() or adult.is_empty(): quit(1); return
	for a in [caller,young,adult]:
		a.space_airborne=false; a.flight_level=0
	# Explicit kin fixture; no artificial production population.
	young.parents=[caller.uid]; adult.parents=[caller.uid]
	check(Life.seen(w,young,attacker,128.0) and Life.seen(w,adult,attacker,128.0),"both receivers actually see danger")
	var original:int=caller.hp
	check(w.hit(attacker,caller,1,false,{"hostile":true}) and caller.hp<original and caller.get("defense",{}).get("source")==attacker.uid,"real hostile damage supplies alarm evidence")
	Life.relay_alarm(w,young); Life.relay_alarm(w,adult)
	check(not young.has("bird_avoid") and not adult.has("bird_avoid"),"no immediate group-wide alarm")
	w.minute+=5
	w.Defense.alert(w,caller,attacker.uid,w.pos(attacker.cell),"hit")
	Life.relay_alarm(w,young); Life.relay_alarm(w,adult)
	check(young.get("bird_avoid",{}).get("source")==attacker.uid and not adult.has("bird_avoid"),"Pidgey reacts before Pidgeotto despite same source")
	w.minute+=5
	w.Defense.alert(w,caller,attacker.uid,w.pos(attacker.cell),"hit")
	Life.relay_alarm(w,adult)
	check(adult.get("bird_avoid",{}).get("source")==attacker.uid,"Pidgeotto reacts after its own delay")
	print("ALARM048 checks=",checks," failed=",failed)
	quit(1 if failed else 0)
