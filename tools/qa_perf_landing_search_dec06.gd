extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	var checks:=0;var old_us:=0;var new_us:=0;var hits:=0
	for a in w.animals.values():
		if not w.visible_body(a) or a.is_egg:continue
		var p:Vector2i=w.pos(a.cell);var threat:=p+Vector2i(2,1)
		w.set_meta("exact_landing_search_context",false)
		var t:=Time.get_ticks_usec()
		var old:Array=[w.Defense.find_refuge(w,a,threat),w.Defense.canopy_choice(w,a,threat),M.choose(w,a)]
		old_us+=Time.get_ticks_usec()-t
		w.set_meta("exact_landing_search_context",true)
		t=Time.get_ticks_usec()
		var new:Array=[w.Defense.find_refuge(w,a,threat),w.Defense.canopy_choice(w,a,threat),M.choose(w,a)]
		new_us+=Time.get_ticks_usec()-t
		if old!=new:print("LANDING_SEARCH_DIFF ",a.uid," ",old," ",new);quit(1);return
		for v in new:
			if not v.is_empty():hits+=1
		checks+=3
		if checks>=240:break
	var detached_checks:=0
	for a in w.animals.values():
		if not w.visible_body(a) or a.is_egg:continue
		var probe:Dictionary=a.duplicate(true)
		probe.uid="probe:external:"+a.uid
		var ctx:Dictionary=w.SpatialMotion.landing_context(w,probe)
		if ctx.is_empty():print("DETACHED_CONTEXT_MISSING");quit(1);return
		var p:Vector2i=w.pos(a.cell)
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			if w.SpatialMotion.landing_clear(w,probe,p+d)!=w.SpatialMotion.landing_clear(w,probe,p+d,ctx):
				print("DETACHED_DIFF ",a.uid," ",d);quit(1);return
			detached_checks+=1
		if detached_checks>=320:break
	print("LANDING_SEARCH_EXACT checks=",checks," nonempty=",hits," detached=",detached_checks," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	root.remove_child(game);game.free();quit(0 if checks>=240 and hits>0 and detached_checks>=320 else 1)
