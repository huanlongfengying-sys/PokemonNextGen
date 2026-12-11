extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Space=M.Space
func _initialize():call_deferred("run")
func reference(w:M.Ledger,a:Dictionary,p:Vector2i,portal:bool=false)->bool:
	if not portal and M.Caves.near_portal(w,p,2):return false
	if M.Profiles.aquatic_resident(a) and not M.Entity.Basins.supports(w,a,p):return false
	var point:=Vector3(p.x*32.0,p.y*32.0,0.0)
	var shape:Array=[Space.volume(a),Space.projection_body(a),Space.core_volume(a),M.Size.inertia(a,M.Profiles.get_profile(a))]
	if not Space.solid_clear(w,a,point,point,shape):return false
	for b in w.animals.values():
		if b.uid==a.uid or not w.visible_body(b):continue
		var other:=Space.location(w,b,M.cell(b.cell),int(b.get("flight_level",0)),Space.airborne(b))
		if Space.overlaps(a,point,b,other) or Space.projected_overlap(a,point,b,other):return false
	for b in w.detailed_records.values():
		if b.uid==a.uid or not w.visible_body(b):continue
		if w.distance(p,M.cell(b.cell))>8:continue
		var other:=Space.location(w,b,M.cell(b.cell),int(b.get("flight_level",0)),Space.airborne(b))
		if Space.overlaps(a,point,b,other) or Space.projected_overlap(a,point,b,other):return false
	return true

func run():
	var w:=S.model(S.Atlas.ANCHOR);w.setup();w.totals.population_density_full=true
	if not w.KantoTrialMap.install_founders(w) or w.animals.size()!=296:quit(2);return
	var snap:Dictionary=w.snapshot();var ledger:=M.Ledger.new(snap,S.Atlas.ANCHOR)
	var list:Array=ledger.animals.values();var rng:=RandomNumberGenerator.new();rng.seed=922609
	var cases:Array=[]
	for i in range(600):
		var a:Dictionary=list[rng.randi_range(0,list.size()-1)];var b:Dictionary=list[rng.randi_range(0,list.size()-1)]
		var p:=M.cell(b.cell)+Vector2i(rng.randi_range(-5,5),rng.randi_range(-5,5))
		if i%4==0:p=Vector2i(rng.randi_range(0,w.map_width-1),rng.randi_range(0,w.map_height-1))
		cases.append([a,p,bool(i%2)])
	var results:Array=[];var t:=Time.get_ticks_usec()
	for c in cases:results.append(reference(ledger,c[0],c[1],c[2]))
	var old_ms:=float(Time.get_ticks_usec()-t)/1000.0;var mismatches:=0;var passes:=0
	t=Time.get_ticks_usec()
	for i in range(cases.size()):
		var c:Array=cases[i];var ok:=M.stage_site(ledger,c[0],c[1],c[2]);mismatches+=int(ok!=results[i]);passes+=int(ok)
	var fast_ms:=float(Time.get_ticks_usec()-t)/1000.0
	# Also exercise egg versus hatch body with identical UID and a split
	# detailed/archive registry. The shape signature must invalidate.
	for i in range(50):
		var a:Dictionary=list[i].duplicate(true);a.is_egg=not a.is_egg
		var p:=M.cell(a.cell)
		if reference(ledger,a,p,true)!=M.stage_site(ledger,a,p,true):mismatches+=1
	for i in range(16):
		var b:Dictionary=list[i];ledger.detailed_records[b.uid]=b;ledger.animals.erase(b.uid)
	for i in range(100):
		var c:Array=cases[i]
		if reference(ledger,c[0],c[1],c[2])!=M.stage_site(ledger,c[0],c[1],c[2]):mismatches+=1
	print("SHAPE_EXACT ",JSON.stringify({"population":list.size(),"cases":750,"accepted":passes,"mismatches":mismatches,"old_ms":old_ms,"new_ms":fast_ms,"speedup":old_ms/maxf(0.001,fast_ms)}))
	quit(0 if mismatches==0 and fast_ms<old_ms else 1)
