extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Flight=preload("res://runtime/ecology/ecology_flight_space.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func run()->void:
	var w:=Model.new(); w.setup()
	var ids:Array[String]=[]; var cells:Dictionary={}
	# Valid adjacent flight positions, not duplicate actors or fake interaction receipts.
	for p in [Vector2i(24,20),Vector2i(25,20),Vector2i(26,20),Vector2i(24,21),Vector2i(25,21),Vector2i(26,21)]:
		var id:=w.spawn("BUTTERFREE",p,"FEMALE")
		w.animals[id].activity="fly"; ids.append(id); cells[id]=w.xy(p)
	Flight.settle(w)
	var distinct:=true; var levels:Dictionary={}; var unchanged:=true
	for i in range(ids.size()):
		var a:Dictionary=w.animals[ids[i]]; levels[a.flight_level]=true
		if a.cell!=cells[a.uid]: unchanged=false
		for j in range(i):
			var b:Dictionary=w.animals[ids[j]]
			if not Flight.fits(w,a,w.pos(a.cell),a.flight_level,b,w.pos(b.cell),b.flight_level): distinct=false
	check(distinct and levels.size()>1,"adjacent measured wing projections reserve separate heights")
	check(unchanged and w.totals.steps==0 and w.totals.births==0,"height decisions never manufacture tile steps or births")
	var clone:=Model.new(); check(clone.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) and norm(clone.snapshot())==norm(w.snapshot()),"air reservation survives save and reload exactly")
	var bad:=w.snapshot(); bad.animals[ids[0]].flight_level=Flight.LEVELS
	check(not Model.new().restore(bad),"invalid altitude rejected")
	var view=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); view.world=w; view.save_enabled=false; view.simulation_enabled=false
	root.add_child(view); await process_frame
	view.hud_canvas.hide(); view.player.position=view.feet(Vector2i(25,20)); view.refresh_actor_visibility(); view.sync_actors(false)
	await create_timer(0.8).timeout
	var ok:=true
	for id in ids:
		if not view.actors.has(id) or absf(float(view.actors[id].get_meta("flight_height",-1.0))-Flight.height(w.animals[id]))>0.1: ok=false
	check(ok,"shared renderer reaches actual model altitude")
	var high:String=ids[0]
	for id in ids:
		if Flight.height(w.animals[id])>Flight.height(w.animals[high]): high=id
	var flyer:Dictionary=w.animals[high]; flyer.activity="dive"; view.sync_actors(false)
	await create_timer(0.4).timeout
	var flyer_node:Node2D=view.actors[high]; var sprite:Sprite2D=flyer_node.get_node("Sprite")
	var pose:=Actions.pose(str(flyer_node.get_meta("activity")),float(flyer_node.get_meta("action_age")),flyer)
	var relative:Vector2=sprite.position-Vector2(pose.position)
	check(Flight.height(flyer)>0 and absf(relative.x)<0.01 and absf(relative.y-(float(pose.height)+20.0-float(flyer_node.get_meta("flight_height"))))<0.1,"tilted high flyer keeps vertical world-space altitude independent of body rotation")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://flight_height_actual.png"))==OK,"actual engine wing-height rendering")
	var a:Dictionary=w.animals[ids[0]]; a.activity="rest"; view.sync_actors(true); await create_timer(1.8).timeout
	check(absf(float(view.actors[a.uid].get_meta("flight_height",-1.0)))<0.1 and not Profiles.airborne(a),"real landing lowers model altitude presentation")
	print("FLIGHT_SPACE_QA ",checks," failed=",failures," levels=",levels.keys())
	quit(0 if failures.is_empty() else 1)
