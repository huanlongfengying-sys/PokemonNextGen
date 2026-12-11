extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const T=preload("res://runtime/ecology/ecology_tribes.gd")
var failures:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("HABITAT_TRIBE ","PASS " if ok else "FAIL ",label)
func run():
	var region:="7,5";var w:=S.create_at_epoch(region,0)
	if w==null:quit(2);return
	var ids:Array=[]
	for y in range(30,mini(100,w.map_height-5)):
		if ids.size()==3:break
		for x in range(30,mini(100,w.map_width-5)):
			if x%24>15 or y%24>15:continue
			var p:=Vector2i(x,y)
			if not w.walkable(p) or not w.walkable(p+Vector2i(2,0)) or not w.walkable(p+Vector2i(0,2)):continue
			for q in [p,p+Vector2i(2,0),p+Vector2i(0,2)]:
				var uid:=w.spawn("PIKACHU",q,"MALE",false,[],true)
				if uid!="":ids.append(uid)
			if ids.size()==3:break
			if not ids.is_empty():quit(2);return
	ck(ids.size()==3,"three real legal native bodies in same habitat")
	if ids.size()!=3:quit(1);return
	w.minute=2880
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		a.age=2880;a.stage_age=2880;a.hunger=0.0;a.thirst=0.0;a.energy=98.0;a.social=60.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest"
		for other in ids:
			if other!=uid:a.relationships[other]={"affinity":95,"trust":100 if other==ids[0] else 5,"contact_minutes":180,"last_contact":w.minute}
	var tribe:=T.create(w,w.animals[ids[0]],w.animals[ids[1]])
	ck(tribe!="" and T.admit(w,tribe,w.animals[ids[2]]),"native mutual bond forms original tribe")
	if tribe=="":quit(1);return
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(w)
	ck(ids.all(func(uid):return w.habitat_records.has(uid) and not w.animals.has(uid)),"all idle tribe members archived atomically")
	var original:Dictionary=w.tribes[tribe]
	for i in range(12):
		w.tick()
		if w.minute%60==0:print("DIAG ",w.minute," ",ids.map(func(uid):return w.habitat_records.get(uid,{})))
	ck(original.members.size()==3 and original.nominee==ids[0] and original.leader=="","remote hourly nomination retains native confirmation delay")
	for i in range(24):
		w.tick()
		if w.minute%60==0:print("DIAG2 ",w.minute," ",ids.map(func(uid):return w.habitat_records.get(uid,{}).get("relationships",{})))
	ck(original.leader==ids[0] and original.members.size()==3,"actual remote election confirms original leader")
	ck(w.events.any(func(e):return e.kind=="remote_tribe_contact" and e.uid in ids),"paid remote contact updates real social bonds")
	var snap:Dictionary=w.snapshot()
	ck(S.restore_native(region,JSON.parse_string(JSON.stringify(snap)))!=null,"canonical tribe, original members and leader restore")
	w.set_meta("lod_motion_focus",w.pos(snap.animals[ids[0]].cell));w.cohort_focus_changed()
	ck(ids.all(func(uid):return w.animals.has(uid) and not w.habitat_records.has(uid)) and w.tribes[tribe].leader==ids[0],"near focus restores whole tribe without re-election")
	print("HABITAT_TRIBE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"leader":original.leader,"members":original.members.size()}))
	quit(0 if failures.is_empty() else 1)
