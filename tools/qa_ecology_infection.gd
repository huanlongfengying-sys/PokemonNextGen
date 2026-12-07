extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var w:=Model.new(); w.setup()
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear()
	var at:=Vector2i(-1,-1)
	for row in range(10,21):
		for col in range(10,21):
			var p:=Vector2i(col,row)
			if w.walkable(p) and w.walkable(p+Vector2i.RIGHT) and w.walkable(p+Vector2i(2,0)) and w.walkable(p+Vector2i.DOWN):
				at=p; break
		if at.x>=0: break
	check(at.x>=0,"fixture has reachable legal ground")
	if at.x<0: quit(1); return
	var x:=w.spawn("CATERPIE",at,"FEMALE")
	var y:=w.spawn("CATERPIE",at+Vector2i.RIGHT,"MALE")
	var a:Dictionary=w.animals[x]; var b:Dictionary=w.animals[y]
	a.activity="rest"; b.activity="rest"
	# Deliberate dirty, exhausted injury fixture, not a natural case claim.
	b.cleanliness=5.0; b.hunger=5.0; b.thirst=5.0; b.energy=10.0
	var damage:=ceili(float(b.hp)*0.55)
	check(w.hit(a,b,damage,false,{"trauma":true}) and b.alive and b.wound>20,"actual trauma creates open wound; no fabricated infection")
	check(not Injury.infected(b) and not w.Combat.can_continue(b),"open wound blocks combat before infection")
	for i in range(40):
		w.minute+=5; b.activity="rest"; Injury.tick(w,b)
		if Injury.infected(b): break
	check(Injury.infected(b) and int(w.totals.get("infections",0))==1,"dirty wound naturally crosses infection threshold")
	var hp:int=b.hp; var h:float=Vitals.percent(b)
	w.minute+=5; Injury.tick(w,b)
	check(Vitals.percent(b)<h and b.hp<=hp and int(w.totals.get("infections",0))==1,"infection damages shared HP once per tick without duplicated onset")
	var settled:=JSON.stringify(b)
	var settled_totals:=JSON.stringify(w.totals)
	Injury.tick(w,b)
	check(JSON.stringify(b)==settled and JSON.stringify(w.totals)==settled_totals,"same ecology minute cannot debit infection or bleeding twice")
	var copy:=Model.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) and copy.animals[y].infection_load==b.infection_load,"infected individual survives serialized reload")
	var restored:=JSON.stringify(copy.snapshot())
	Injury.tick(copy,copy.animals[y])
	check(JSON.stringify(copy.snapshot())==restored,"persisted injury tick rejects duplicate after restart")
	var future:=w.snapshot(); future.animals[y].last_injury_tick=w.minute+5
	check(not copy.restore(future),"future injury settlement is rejected")
	var bad:=w.snapshot(); bad.animals[y].infection_load=-1.0
	check(not copy.restore(bad),"invalid infection rejected")
	# Restore energy as controlled recovery-condition fixture, then exercise
	# the real biology and self-care scheduler (no infection-field edits).
	b.energy=80.0; b.sleep_pressure=0.0; b.activity="rest"
	var clean:float=b.cleanliness
	w.tick_animal(b)
	check(b.cleanliness>clean and b.activity=="groom","injured actor actually prioritizes cleaning")
	for i in range(360):
		w.tick()
		if i%30==0: print("TRACE ",i," ",b.cell," ",b.activity," ",b.target," hunger=",b.hunger," thirst=",b.thirst," attached=",b.attached," wound=",b.wound," energy=",b.energy," hp=",b.hp)
		if b.wound==0 and b.infection_load==0: break
	print("RECOVERY ",JSON.stringify({"minute":w.minute,"alive":b.alive,"wound":b.wound,"infection":b.infection_load,"clean":b.cleanliness,"sleep":b.sleep_pressure,"energy":b.energy,"health":Vitals.percent(b),"activity":b.activity,"hunger":b.hunger,"thirst":b.thirst}))
	check(b.alive and b.infection_load==0 and b.wound==0 and b.bleeding==0,"autonomous recovery through food, self-care, sleep and rest")
	check(int(w.totals.get("infections_resolved",0))==1 and int(w.totals.get("wounds_healed",0))>=1,"resolution is recorded only after actual recovery")
	print("INFECTION_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
