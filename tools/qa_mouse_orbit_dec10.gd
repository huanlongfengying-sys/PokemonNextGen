extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0;var failures:=0
func ck(ok:bool,label:String):
	checks+=1;failures+=int(not ok);print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.minute=720
	var entry:=Vector2i(-1,-1);var portal:=Vector2i(-1,-1);var best:=-1
	for c in w.caves.values():
		if c.kind!="mountain":continue
		var p:Vector2i=w.pos(c.portals[0].surface);var q:=p+Vector2i.DOWN
		var margin:=mini(mini(p.x,p.y),mini(w.map_width-1-p.x,w.map_height-1-p.y))
		if margin>best and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(p)==w.region_id(q):entry=q;portal=p;best=margin
	if entry.x<0:quit(1);return
	g.ecology=w;g.region_active="4,3"
	ck(g.load_map(w.region_id(entry),entry,8),"real regional mountain map")
	g.refresh_climate_visual();g.climate_ambient.color=Color.WHITE
	for i in range(4):await process_frame
	var before:Dictionary=w.snapshot();var initial:Vector2=g.player.position
	g.input_enabled=true;g.orbit_capture(true)
	ck(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"mouse capture active")
	var peak:=0
	for i in range(1,5):
		var e:=InputEventMouseMotion.new();e.relative=Vector2(g.ORBIT_PIXELS_PER_TURN+1,0)
		var t:=Time.get_ticks_usec();g._input(e);peak=maxi(peak,Time.get_ticks_usec()-t)
		await process_frame
		var turn:=i%4;ck(g.orbit_turn==turn and H.view_turn(w)==turn,"mouse motion quarter "+str(turn))
		var center:Vector2=g.player.get_global_transform_with_canvas().origin
		ck(center.distance_to(root.get_visible_rect().size/2.0)<1.0,"player fixed center "+str(turn))
		var v=g.ecology_view;var layer:TileMapLayer=v.get_node("Terrain")
		var q:=H.view_cell(w,entry)
		ck(layer.get_cell_source_id(q)>=0 and H.world_cell(w,q)==entry,"terrain transformed without changing world cell "+str(turn))
		var ok:=true;var picks:=0
		for yy in range(entry.y-3,entry.y+4):
			for xx in range(entry.x-3,entry.x+4):
				var p:=Vector2i(xx,yy)
				if not w.inside(p):continue
				var at:=H.project_cell(w,p,Vector2(16,16));var picked:=H.pick(w,at)
				if picked==p:picks+=1
				else:ok=ok and Rect2(H.project_cell(w,picked,Vector2.ZERO),Vector2(32,32)).has_point(at)
		ck(ok and picks>0,"screen picker resolves actual projected foreground "+str(turn))
		var world_down:Vector2i=g.STEPS[g.orbit_direction(2)]
		ck(H.view_direction(w,world_down)==Vector2i.DOWN,"WASD maps to screen direction "+str(turn))
		var faces:=0;var correct:=true
		for pos in v.height_faces.get_used_cells():
			var p:=H.world_cell(w,pos)
			correct=correct and H.display_height(w,p)>H.display_height(w,p+H.world_direction(w,Vector2i.DOWN));faces+=1
		ck(correct and faces>0,"real front cliff faces for this orientation "+str(turn))
		var resources:=0;var placed:=true
		for id in v.plants:
			var r:Dictionary=w.resources.get(id,{})
			if r.is_empty() or r.kind=="leaf":continue
			placed=placed and v.plants[id].get_parent().position.distance_to(H.project_cell(w,w.pos(r.cell)))<0.1;resources+=1
		ck(placed and resources>0,"upright resource anchors "+str(turn))
		await RenderingServer.frame_post_draw
		ck(root.get_texture().get_image().save_png("res://qa_reports/mouse_orbit_"+str(turn)+"_dec10.png")==OK,"actual GPU screenshot "+str(turn))
	ck(g.player.position==initial and g.cell==entry,"full turn returns original position")
	ck(w.snapshot()==before,"view rotation leaves canonical world unchanged")
	var release:=InputEventMouseButton.new();release.button_index=MOUSE_BUTTON_MIDDLE;release.pressed=true;g._input(release)
	ck(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and not g.orbit_mouse,"middle click restores mouse for interactions")
	ck(g.orbit_set_turn(1),"turn before cave visit")
	ck(g.load_map(w.region_id(portal),portal,8) and g.mountain_portal(),"actual cave entrance remains accessible")
	ck(H.view_turn(w)==0 and not g.orbit_mouse,"cave currently uses original unrotated projection")
	ck(g.mountain_portal() and g.cell==portal and H.view_turn(w)==1,"exit restores surface orientation")
	print("MOUSE_ORBIT_RESULT ",checks-failures,"/",checks," peak_turn_us=",peak)
	root.remove_child(g);g.free();quit(int(failures>0))
