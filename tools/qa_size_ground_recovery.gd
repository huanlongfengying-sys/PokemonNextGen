extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://size_018_need_27000.json"))
	if not w.restore(raw): print("FAIL original natural checkpoint restore"); quit(2); return
	var uid:="wild:caterpie:000021"; var a:Dictionary=w.animals[uid]
	var initial:=w.snapshot(); var severe:=0; var own_severe:=0; var drinks:=0; var meals:=0; var last:=w.minute; var legal:=true
	while w.minute<28700:
		w.tick()
		for b in w.animals.values():
			if b.alive and (b.hunger>=95 or b.thirst>=95): severe+=5
		if a.alive and (a.hunger>=95 or a.thirst>=95): own_severe+=5
		for e in w.events:
			if e.minute<=last or e.uid!=uid: continue
			if e.kind=="drink": drinks+=1
			if e.kind=="eat_leaf": meals+=1
		last=w.minute
		if w.minute%60==0:
			for b in w.animals.values():
				if w.visible_body(b) and Space.collision_count(w,b,Space.location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),Space.airborne(b)),true)>0: legal=false
			print("GROUND_RECOVERY ",w.minute," cell=",a.cell," need=",a.hunger,"/",a.thirst," health=",Vitals.percent(a)," detours=",w.totals.get("ground_sweep_detours",0))
	var copy:=Model.new(); copy.spatial_motion_enabled=true; var saved:=w.snapshot(); var restored:=copy.restore(JSON.parse_string(JSON.stringify(saved)))
	var deterministic:=false
	if restored:
		w.tick(); copy.tick(); deterministic=JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(copy.snapshot())),"",true)
	var water_delta:int=int(saved.totals.water_drunk)-int(initial.totals.water_drunk)
	print("GROUND_RECOVERY_RESULT ",JSON.stringify({"severe":severe,"target_severe":own_severe,"drinks":drinks,"meals":meals,"alive":a.alive,"health":Vitals.percent(a),"legal":legal,"restored":restored,"deterministic":deterministic,"detours":w.totals.get("ground_sweep_detours",0),"water_debit":water_delta}))
	quit(0 if severe==0 and own_severe==0 and drinks>0 and meals>0 and a.alive and legal and restored and deterministic and water_delta>0 else 1)
