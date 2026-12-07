extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1
	print("INFINITE_PASS " if ok else "INFINITE_FAIL ",label)
	if not ok:failures.append(label)
	return ok
func norm(v:Variant)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func exit_step(game,d:int)->bool:
	var delta:Vector2i=game.STEPS[d]
	var edge:=A.boundary_entry(game.ecology,-delta,0.5)
	if edge.x<0:return false
	var inside:=edge-delta
	if not game.load_map(S.W.region_id(inside),inside,d):return false
	return game.request_step(d,false) and game.cell==edge and game.request_step(d,false)
func travel(game,d:int)->bool:
	if not exit_step(game,d):return false
	var start:=Time.get_ticks_usec()
	while not game.region_pending.is_empty() and Time.get_ticks_usec()-start<60000000:
		await process_frame
		OS.delay_msec(3)
	return game.region_pending.is_empty() and not game.busy
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not ck(game.ecology!=null and game.ecology.animals.size()==296,"original formal founders"):quit(1);return
	ck(A.neighbor("7,3",Vector2i.RIGHT)=="8,3" and A.neighbor("0,3",Vector2i.LEFT)=="-1,3","both original horizontal borders")
	ck(A.neighbor("3,0",Vector2i.UP)=="3,-1" and A.neighbor("3,5",Vector2i.DOWN)=="3,6","both original vertical borders")
	var origins:Dictionary={}
	for id in ["3,3","7,5","8,3","-1,3","3,-1","3,6","100000,100000","-100000,-100000"]:
		var uid:="wild:caterpie:%06d"%A.initial_uid(id)
		ck(A.uid_origin(uid)==id and not origins.has(uid),"namespace "+id);origins[uid]=true
	ck(S.next_remote(A.ANCHOR,{},0,480,{})=="","no undiscovered region allocation")
	var epoch:=S.clock(game.ecology)
	var legacy:=S.create_at_epoch("7,3",epoch)
	if not ck(legacy!=null,"old eastern region generated"):quit(1);return
	var anchor:Dictionary=game.snapshot().ecology
	var state:Dictionary=game.snapshot()
	state.ecology=legacy.snapshot()
	var start:=A.boundary_entry(legacy,Vector2i.LEFT,0.5)
	state.cell=legacy.xy(start);state.map=S.W.region_id(start);state.direction=6
	state.regional_world={"version":2,"seed":A.SEED,"active":"7,3","epoch":epoch,"visited":[A.ANCHOR,"7,3"],"dormant":{A.ANCHOR:S.encode(anchor)}}
	legacy=null
	if not ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(state))),"actual v2 legacy load"):quit(1);return
	var before:Dictionary=game.ecology.snapshot()
	if not ck(await travel(game,6) and game.region_active=="8,3","real player step beyond old atlas"):quit(1);return
	var ext:Dictionary=game.ecology.snapshot()
	var ids:Array=ext.animals.keys();ids.sort()
	ck(ids.size()>0 and ids.all(func(uid):return A.uid_origin(uid)=="8,3"),"extension founders own unique IDs")
	ck(S.clock(game.ecology)==epoch and game.region_dormant.size()==2,"generation at discovery time only")
	var recreated:=S.create_at_epoch("8,3",epoch)
	ck(recreated!=null and norm(recreated.snapshot())==norm(ext),"deterministic full generation")
	recreated=null
	var combined:Dictionary=game.snapshot()
	ck(combined.regional_world.version==3 and S.validate_envelope(combined.regional_world,combined.ecology),"v3 envelope and global owner check")
	var bad:Dictionary=combined.duplicate(true);bad.regional_world.version=2
	ck(not S.validate_envelope(bad.regional_world,bad.ecology),"old schema refuses extended coordinate")
	if not ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(combined))),"v3 formal JSON reload"):quit(1);return
	ck(norm(game.snapshot())==norm(combined),"exact combined snapshot roundtrip")
	game.toggle_region_atlas()
	ck(game.region_panel.visible,"sparse atlas visible")
	game.toggle_region_atlas()
	if not ck(await travel(game,4) and game.region_active=="7,3","real return across former boundary"):quit(1);return
	ck(norm(game.ecology.snapshot())==norm(before),"old region state retained")
	if not ck(await travel(game,6) and game.region_active=="8,3","real revisit extended map"):quit(1);return
	ck(norm(game.ecology.snapshot())==norm(ext),"new region not regenerated")
	var goal:=S.clock(game.ecology)+1920
	for i in range(32):
		if S.advance_toward(game.ecology,goal,0):break
	ck(S.clock(game.ecology)==goal and not game.ecology.biology_pending(),"actual local ecological time")
	ck(S.next_remote(game.region_active,game.region_dormant,epoch,goal,game.region_clock_cache)!="","existing remote debt scheduled")
	var t:=Time.get_ticks_usec()
	while game.region_background_commits<1 and Time.get_ticks_usec()-t<60000000:
		game.pump_region_background(0.4);await process_frame;OS.delay_msec(5)
	ck(game.region_background_commits==1 and game.region_dormant.size()==2 and game.region_background_failures==0,"real remote clock commit without new maps")
	ck(game.region_clock_cache.values().has(goal),"one multi-cycle actual remote catch-up")
	var negative:=S.create_at_epoch("-1,3",goal)
	if ck(negative!=null,"real negative coordinate generation"):
		var raw:Dictionary=JSON.parse_string(JSON.stringify(negative.snapshot()))
		var restored:=S.restore_native("-1,3",raw)
		ck(restored!=null and norm(raw)==norm(restored.snapshot()),"negative UID JSON exact")
		restored=null
	negative=null
	if DisplayServer.get_name()!="headless":
		game.set_ecology_speed(3.0)
		game.ecology_clock_enabled=true
		var start_time:=Time.get_ticks_usec();var last:=start_time;var fixed_start:=S.clock(game.ecology)
		var frames:Array=[];var freezes:=0
		while Time.get_ticks_usec()-start_time<20000000:
			await process_frame
			var now:=Time.get_ticks_usec()
			var ms:=float(now-last)/1000.0;last=now
			frames.append(ms)
			if ms>500.0:freezes+=1
		game.ecology_clock_enabled=false
		frames.sort()
		var seconds:=float(last-start_time)/1000000.0
		var actual:float=float(S.clock(game.ecology)-fixed_start)/60.0/seconds
		var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)]
		print("INFINITE_GPU actual=",actual," fps=",frames.size()/seconds," p95=",p95," max=",frames.back()," over500=",freezes," population=",game.ecology.animals.size()," debt=",game.ecology.rt_fraction," remote=",game.region_background_commits," failures=",game.region_background_failures)
		ck(actual>=2.95 and freezes==0 and p95<=50.0,"new region real 3x GPU target")
	print("INFINITE_RESULT checks=",checks," failures=",failures)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
