extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("ENTRY_SCENE ","PASS " if ok else "FAIL ",label)
func cross(game,d:int)->bool:
	var delta:Vector2i=game.STEPS[d]
	var edge:=S.Atlas.boundary_entry(game.ecology,-delta,0.5)
	if edge.x<0:return false
	if not game.load_map(S.W.region_id(edge-delta),edge-delta,d):return false
	if not game.request_step(d,false) or game.cell!=edge:return false
	if not game.request_step(d,false):return false
	var start:=Time.get_ticks_usec()
	while not game.region_pending.is_empty() and Time.get_ticks_usec()-start<120000000:
		game.pump_region_travel();await process_frame;OS.delay_msec(2)
	return game.region_pending.is_empty()
func run():
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	ck(game.ecology!=null and game.region_active==S.Atlas.ANCHOR,"actual formal world initialized without autosave")
	if game.ecology==null:game.free();quit(1);return
	var original:Array=game.ecology.animals.keys()
	var target:=S.Atlas.neighbor(game.region_active,Vector2i.RIGHT)
	ck(await cross(game,6) and game.region_active==target,"real player boundary step and async region entry")
	if game.region_active!=target:game.free();quit(1);return
	var prior:String=game.region_dormant[S.Atlas.ANCHOR]
	var base:=S.clock(game.ecology);var goal:=base+480*2
	while not S.advance_toward(game.ecology,goal,0):pass
	ck(S.clock(game.ecology)==goal and S.snapshot_clock(S.decode(prior))==base,"active region advances while dormant checkpoint retains explicit debt")
	ck(await cross(game,4) and game.region_active==S.Atlas.ANCHOR,"actual return repays dormant clock debt")
	ck(S.clock(game.ecology)==goal and not game.ecology.biology_pending(),"return clock exact")
	ck(original.all(func(uid):return game.ecology.animals.has(uid) or game.ecology.population_retired.has(uid)),"original individuals not regenerated")
	ck(not game.ecology.get_meta("remote_cohort_enabled",true) and game.ecology.get_meta("lod_motion_stride",0)==1,"visible world restores precise movement policy")
	var state:Dictionary=game.snapshot()
	ck(S.validate_envelope(state.regional_world,state.ecology),"native multi-region journal validates without writing")
	ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(state))),"actual formal scene restores multi-region journal in memory")
	game.free()
	print("ENTRY_SCENE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"clock":goal}))
	quit(0 if failures.is_empty() else 1)
