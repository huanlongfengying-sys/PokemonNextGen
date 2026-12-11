extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("RARE_SCHEDULE ","PASS " if ok else "FAIL ",label)
func run():
	var active:="3,3";var near:="4,3";var far:="8,3";var middle:="6,3"
	var dormant:Dictionary={near:"",far:"",middle:""};var cache:Dictionary={near:0,far:0,middle:0};var horizons:Dictionary={}
	ck(S.remote_due_steps(active,near)==1440 and S.remote_due_steps(active,middle)==5760 and S.remote_due_steps(active,far)==11520,"actual thresholds 15/60/120 game minutes")
	ck(S.next_remote_due(active,dormant,0,480,cache,horizons)=="" and horizons.is_empty(),"five-minute debt does not repeatedly load dormant regions")
	ck(S.next_remote_due(active,dormant,0,1440,cache,horizons)==near and horizons[near]==1440 and cache[near]==0,"near region admitted without granting time")
	cache[near]=1440
	ck(S.next_remote_due(active,dormant,0,1440,cache,horizons)=="" and horizons.is_empty(),"completed horizon retired")
	cache[near]=11520;cache[middle]=11520
	ck(S.next_remote_due(active,dormant,0,11520,cache,horizons)==far and horizons[far]==11520,"far region receives fixed catch-up horizon")
	cache[far]=S.remote_goal(0,horizons[far])
	ck(cache[far]==3840 and S.next_remote_due(active,dormant,0,11520,cache,horizons)==far,"next bounded transaction retains horizon below admission threshold")
	cache[far]=7680
	ck(S.next_remote_due(active,dormant,0,11520,cache,horizons)==far,"last bounded transaction not dropped")
	cache[far]=11520
	ck(S.next_remote_due(active,dormant,0,11520,cache,horizons)=="" and horizons.is_empty(),"no phantom debt after full catch-up")
	# Same real region, no artificial save. The production scene may choose
	# any active-region starting clock, so use its actual state and offset.
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.region_async_enabled=false
	root.add_child(game);await process_frame
	if game.ecology==null:game.free();quit(1);return
	var neighbor:=S.Atlas.neighbor(game.region_active,Vector2i.RIGHT)
	var initial:=S.clock(game.ecology)
	var w:=S.create_at_epoch(neighbor,initial)
	if w==null:game.free();quit(2);return
	game.region_dormant[neighbor]=S.encode(w.snapshot());game.region_clock_cache[neighbor]=initial
	var first:=initial+480
	while not S.advance_toward(game.ecology,first,0):pass
	game.pump_region_background(1.0)
	ck(game.region_work.is_empty() and game.region_clock_cache[neighbor]==initial,"production scene does not load a non-due map")
	var goal:=initial+1440
	while not S.advance_toward(game.ecology,goal,0):pass
	var started:=Time.get_ticks_usec()
	while game.region_clock_cache[neighbor]<goal and Time.get_ticks_usec()-started<60000000:
		game.pump_region_background(1.0);await process_frame
	ck(game.region_clock_cache[neighbor]==goal,"production scene actually settles full due horizon")
	var saved:Dictionary=S.decode(game.region_dormant[neighbor]);var restored:=S.restore_native(neighbor,saved)
	ck(restored!=null and S.snapshot_clock(saved)==goal,"native restore validates actual scheduled result")
	ck(saved.animals.values().any(func(a):return a.age>=15),"real biological age advanced in remote region")
	game.free()
	print("RARE_SCHEDULE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"clock":goal}))
	quit(0 if failures.is_empty() else 1)
