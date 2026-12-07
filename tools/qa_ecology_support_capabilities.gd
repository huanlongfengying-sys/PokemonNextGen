extends SceneTree
## Controlled ability tests. No formal save, fake food, forced teleport,
## or second movement owner. Both profile sets are derived from declarations.
const W=preload("res://runtime/ecology/caterpie_world.gd")
const P=preload("res://runtime/ecology/ecology_profiles.gd")
var failures:Array=[]
var checks:int=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures.append(label)
func world()->W:
	var w:=W.new()
	w.configure_kanto_test_profile()
	w.environment_enabled=true; w.caves_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.setup()
	return w
func clone(w)->W:
	var q:=W.new()
	q.configure_kanto_test_profile()
	q.environment_enabled=true; q.caves_enabled=true; q.spatial_motion_enabled=true; q.size_variation_enabled=true; q.realtime_combat_enabled=true; q.continuous_ground_enabled=true; q.continuous_space_enabled=true
	q.rodent_family_enabled=true; q.bird_family_enabled=true
	return q if q.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func add(w,id:String,dig:bool)->Dictionary:
	var gender:String="GENDERLESS" if P.FAMILY[id].get("native_gender_ratio","")=="Genderless" else "MALE"
	for y in range(30,w.map_height-4,3):
		for x in range(4,w.map_width-4,3):
			var p:=Vector2i(x,y)
			if not w.walkable(p) or w.resource_at(p)!="": continue
			if dig and (not w.Rodents.legal_dig_site(w,p) or w.Caves.near_portal(w,p,10)): continue
			if not dig and not w.walkable(p+Vector2i.RIGHT): continue
			var uid:String=w.spawn(id,p,gender,false,[],true)
			if uid!="": return w.animals[uid]
	return {}
func hover_case(id:String)->void:
	var w:=world(); var a:=add(w,id,false)
	check(not a.is_empty(),id+" legal spawn")
	if a.is_empty(): return
	check(P.hovers(a) and not P.flies(a),id+" hover is not flight")
	var at:Vector3=w.Motor.point3(w,a)
	var e:float=a.energy
	check(w.Motor.move_air(w,a,at+Vector3(0,0,4)) and w.Motor.point3(w,a).z==4.0 and a.energy<e,id+" real lift pays energy")
	check(not w.Motor.move_air(w,a,at+Vector3(0,0,12)),id+" cannot use flight altitude")
	var saved:=clone(w)
	check(saved!=null and saved.Motor.point3(saved,saved.animals[a.uid]).z==4.0,id+" midair restore")
	var forged:Dictionary=w.snapshot()
	forged.animals[a.uid].rt_air[2]=12
	check(saved!=null and not saved.restore(forged),id+" forged high hover rejected")
	for i in range(120):
		if not a.has("rt_air"): break
		w.Motor.recover_air(w,a)
	check(not a.has("rt_air") and w.Motor.point3(w,a).z==0.0,id+" controlled descent")
	var start:Vector2i=w.pos(a.cell)
	var target:=Vector2i(-1,-1)
	for d in w.DIRS:
		var next:Vector2i=start+d
		if not w.walkable(next): continue
		w.approach(a,{"id":"","goal":next},"crawl")
		if a.get("rt_space",{}).get("action")=="hover": target=next; break
		w.Motor.cancel_navigation(a)
	check(target.x>=0,id+" ordinary navigation uses shared 3D hover route")
	if target.x<0: return
	var seen:bool=false; var restored:bool=false
	for i in range(1800):
		if not a.has("rt_space"): break
		w.Motor.advance_space(w,a)
		if not seen and w.Motor.point3(w,a).z>0:
			seen=true
			var mid:=clone(w)
			restored=mid!=null and mid.Motor.point3(mid,mid.animals[a.uid]).distance_to(w.Motor.point3(w,a))<0.001
	check(seen and restored,id+" swept hover route preserves mid-route state")
	check(not a.has("rt_space") and w.pos(a.cell)==target and w.Motor.point3(w,a).z==0,id+" physical arrival on valid support")
func dig_case(id:String)->void:
	var w:=world(); var a:=add(w,id,true)
	check(not a.is_empty(),id+" legal excavation site")
	if a.is_empty(): return
	a.hunger=5.0; a.thirst=5.0; a.energy=100.0
	var old_count:int=w.caves.size()
	var e:float=a.energy
	check(w.Caves.can_dig(a),id+" declared physical digging capability")
	# The same five-minute world scheduler pays work; the actor remains
	# at the real surface cell until the sixth legal work slice.
	for i in range(18):
		w.tick()
		if a.has("underground"): break
		for step in range(1200):
			if not a.has("rt_walk") and not a.has("rt_space"): break
			if a.has("rt_walk"): w.Motor.advance_walk(w,a)
			if a.has("rt_space"): w.Motor.advance_space(w,a)
	check(a.has("underground") and w.caves.size()==old_count+1 and a.energy<e,id+" six paid work slices create and enter actual cave")
	if not a.has("underground"): return
	var cave:Dictionary=w.caves[a.underground.cave]
	check(cave.owner==a.uid and cave.excavated>=1 and not w.visible_body(a),id+" one persistent body and owned geometry")
	var q:=clone(w)
	# JSON decodes integral numeric values as floats. Compare canonical
	# decoded geometry and actor state, not the serializer's numeric types.
	var u:Dictionary=JSON.parse_string(JSON.stringify(a.underground))
	var geometry:Dictionary=JSON.parse_string(JSON.stringify(cave))
	check(q!=null and q.animals[a.uid].get("underground",{})==u and q.caves[cave.id]==geometry and not q.visible_body(q.animals[a.uid]),id+" cave save roundtrip")
	check(q!=null and q.Caves.leave(q,q.animals[a.uid],int(u.entry)) and q.visible_body(q.animals[a.uid]),id+" restored actor exits through actual portal")
	var here:=w.pos(a.underground.cell)
	var next:=here+Vector2i.RIGHT
	if not w.Caves.inside(cave,next): next=here+Vector2i.LEFT
	for i in range(6):
		w.minute+=5
		w.Caves.excavate(w,a,cave.id,next)
	check(w.Caves.fits(cave,next,w.Caves.required_width(a)) and cave.excavated>=2,id+" paid underground excavation")
	check(w.Caves.leave(w,a,0) and not a.has("underground") and w.visible_body(a),id+" real portal exit")
	if not P.rodent(a):
		check(not a.has("rodent_scent") and not a.has("rodent_nursery") and not a.has("rodent_visit"),id+" does not inherit rodent behavior")
func run()->void:
	var hover_ids:Array=[]; var dig_ids:Array=[]
	for id in P.FAMILY:
		var p:Dictionary=P.FAMILY[id]
		if P.hovers({"species_id":id}) and id!="MEW": hover_ids.append(id)
		if P.digs({"species_id":id}): dig_ids.append(id)
	if "--dig-only" not in OS.get_cmdline_user_args():
		for id in hover_ids: hover_case(id)
	for id in dig_ids: dig_case(id)
	var w:=world(); var a:=add(w,"DITTO",false)
	check(not a.is_empty(),"ground-shaped floating-template negative control")
	if not a.is_empty():
		var at:Vector3=w.Motor.point3(w,a)
		check(not P.hovers(a) and not w.Motor.move_air(w,a,at+Vector3(0,0,4)),"shape alone grants no hover")
		check(not w.Caves.can_dig(a) and not w.Rodents.dig_surface(w,a),"undeclared digger cannot create a hole")
	print("SUPPORT_CAPABILITIES checks=",checks," hover_species=",hover_ids," dig_species=",dig_ids," failures=",failures)
	quit(0 if failures.is_empty() else 1)
