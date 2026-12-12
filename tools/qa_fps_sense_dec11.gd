extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const P=preload("res://runtime/ecology/ecology_perception.gd")
func _initialize():call_deferred("run")
func old_range(w,a:Dictionary,channel:String="vision")->float:
	var base:float=P.channels(a).get(channel,0.0)
	if base<=0.0:return 0.0
	if channel=="vision" and not w.Profiles.aquatic_resident(a):
		base+=clampf(maxf(0.0,P.eye(w,a).z-10.0)/8.0,0.0,48.0)
		base*=P.Climate.vision_factor(w,a)
	return minf(96.0,base*P.acuity(a))*32.0
func old_detection(w,a:Dictionary)->float:
	return maxf(old_range(w,a),maxf(old_range(w,a,"echo"),maxf(old_range(w,a,"psychic"),old_range(w,a,"thermal"))))
func old_direct(w,a:Dictionary,b:Dictionary)->bool:
	if a.uid==b.uid or not b.alive or b.hp<=0 or a.has("containment") or b.has("containment") or a.has("underground") or b.has("underground") or w.Defense.concealed(w,b):return false
	if int(P.grant_for(w,a,b).get("mask",0))>=50:return false
	var p:Vector3=w.Motor.point3(w,a);var q:Vector3=w.Motor.point3(w,b);var d:=p.distance_to(q)
	if d>old_detection(w,a):return false
	if w.Profiles.aquatic_resident(a):
		if not w.Profiles.aquatic_resident(b) or w.Entities.Basins.id_at(w,w.pos(a.cell))!=w.Entities.Basins.id_at(w,w.pos(b.cell)):return false
		var n:=maxi(1,ceili(d/16.0))
		for i in range(n+1):
			var at:=p.lerp(q,float(i)/n)
			if not w.Entities.liquid_at(w,Vector2i(roundi(at.x/32.0),roundi(at.y/32.0))):return false
		return true
	if not w.Defense.detectable(w,w.pos(a.cell),b):return false
	var from:=P.eye(w,a);var to:=P.eye(w,b)
	if d<=old_range(w,a) and w.Habitat.sight_clear(w,from,to):return true
	if d<=old_range(w,a,"echo") and P.signal_clear(w,from,to):return true
	if d<=old_range(w,a,"thermal") and absf(float(b.get("body_temperature",w.Entities.Thermal.optimum(b)))-w.Entities.Thermal.ambient(w,b))>=2.0 and P.signal_clear(w,from,to):return true
	return d<=old_range(w,a,"psychic") and w.Habitat.sight_clear(w,from,to)
func old_candidates(w,a:Dictionary,radius:float)->Array:
	var p:Vector3=w.Motor.point3(w,a);var ids:Dictionary={};var out:Array=[]
	for k in w.SpatialMotion.grid_keys(Rect2(Vector2(p.x-radius,p.y-radius),Vector2(radius*2.0,radius*2.0))):
		ids.merge(w.motion_grid.physical.get(k,{}),true)
	for uid in ids:
		if w.animals.has(uid):out.append(w.animals[uid])
	return out
func run()->void:
	var w:=S.create_at_epoch("7,5",720*96)
	if w==null:quit(2);return
	var actors:Array=w.animals.values();w.motion_grid=w.SpatialMotion.grid_build(w)
	var mismatches:=0;var queries:=0;var visible:=0
	var before:Dictionary=w.snapshot()
	var old_us:=0;var new_us:=0;var old_range_us:=0;var new_range_us:=0;var old_grid_us:=0;var new_grid_us:=0
	for pass_index in range(2):
		w.minute=720 if pass_index==0 else 60
		for a in actors:
			var t:=Time.get_ticks_usec();var expected:=old_detection(w,a);old_range_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();var actual:=P.detection_range(w,a);new_range_us+=Time.get_ticks_usec()-t
			if expected!=actual:mismatches+=1
			for ch in ["vision","hearing","scent","echo","thermal","psychic"]:
				if old_range(w,a,ch)!=P.range_px(w,a,ch):mismatches+=1
			for radius in [0.0,128.0,expected,3072.0]:
				t=Time.get_ticks_usec();var prev:=old_candidates(w,a,radius);old_grid_us+=Time.get_ticks_usec()-t
				t=Time.get_ticks_usec();var next:=P.candidates(w,a,radius);new_grid_us+=Time.get_ticks_usec()-t
				if prev!=next:mismatches+=1
			for b in actors:
				if pass_index==0:
					t=Time.get_ticks_usec();var x:=old_direct(w,a,b);old_us+=Time.get_ticks_usec()-t
					t=Time.get_ticks_usec();var y:=P.direct(w,a,b);new_us+=Time.get_ticks_usec()-t
					if x!=y:mismatches+=1
					visible+=int(x)
				else:
					t=Time.get_ticks_usec();var y:=P.direct(w,a,b);new_us+=Time.get_ticks_usec()-t
					t=Time.get_ticks_usec();var x:=old_direct(w,a,b);old_us+=Time.get_ticks_usec()-t
					if x!=y:mismatches+=1
					visible+=int(x)
				queries+=1
	w.minute=720
	var unchanged:bool=before==w.snapshot()
	print("SENSE_PERF ",JSON.stringify({"actors":actors.size(),"pairs":queries,"visible":visible,"mismatches":mismatches,"snapshot_same":unchanged,"direct_old_us":old_us,"direct_new_us":new_us,"range_old_us":old_range_us,"range_new_us":new_range_us,"grid_old_us":old_grid_us,"grid_new_us":new_grid_us}))
	quit(0 if mismatches==0 and unchanged and queries>0 and visible>0 else 1)
