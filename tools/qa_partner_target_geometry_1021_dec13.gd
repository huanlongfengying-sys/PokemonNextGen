extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var source:="res://qa_reports/partner_natural_training_1013_dec13.json" if "--early" in OS.get_cmdline_user_args() else "res://qa_reports/partner_natural_training_1016_dec13.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--input="):source=arg.trim_prefix("--input=")
	if not FileAccess.file_exists(source):quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source));var state:Dictionary=doc.state
	var restored:Dictionary={}
	if not S.validate_envelope(state.regional_world,state.ecology,restored):print("GEOMETRY_RESTORE_FAILED");quit(2);return
	var w=restored.model;w.player_obstacle=w.pos(state.cell)
	var a:Dictionary=w.animals[doc.uid];var r:Dictionary=w.resources["structure:41_136"]
	var P=w.Realtime.Program;var p:Dictionary=P.compile(a.skill_research.recipe)
	var at:Vector2i=w.player_obstacle;var here:Vector2i=w.pos(a.cell);var center:Vector2i=w.pos(r.cell)
	print("GEOMETRY_GATE ",JSON.stringify({"contact":w.Trainer.contact(w,w.Trainer.PLAYER,at,a,6),"detectable":w.Defense.detectable(w,at,a),"sleep":a.sleep_pressure,"motion":a.get("rt_walk",{}),"space":a.get("rt_space",{}),"hear":w.Realtime.Command.hear(w,w.Trainer.PLAYER,at,a),"ready":P.stage_ready(w,a,p),"injured":w.Injury.needs_rest(a),"defense":w.Defense.active(a),"visible":w.visible_body(a),"here":str(here),"player":str(at),"lane":P.target_lane(w,a,r,p,w.Motor.point(a))}))
	var blocked:Dictionary={}
	for b in w.animals.values():
		if b.uid!=a.uid and w.visible_body(b) and b.attached=="" and not w.SpatialMotion.airborne(b):blocked[w.key(w.pos(b.cell))]=true
	for y in range(-6,7):
		for x in range(-6,7):
			var q:=center+Vector2i(x,y)
			if q==here or q==center or q==at or w.distance(at,q)>6 or not w.inside(q) or not w.Entities.surface_passable(w,a,q) or blocked.has(w.key(q)):continue
			var sight:bool=w.Habitat.sight_clear(w,Vector3(at.x*32.0,at.y*32.0,16),Vector3(q.x*32.0,q.y*32.0,8))
			if P.target_lane(w,a,r,p,Vector2(q*32)).is_empty():continue
			var route:Array=w.route(here,q,false,blocked)
			var first:bool=not route.is_empty() and w.Motor.clear(w,a,w.Motor.point(a),Vector2(route[0]*32))
			print("GEOMETRY_CANDIDATE ",q," sight=",sight," route=",route," first_clear=",first)
	quit(0)
