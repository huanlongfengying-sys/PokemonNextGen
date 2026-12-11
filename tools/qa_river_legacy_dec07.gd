extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
var failures:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("LEGACY_RIVER ","PASS " if ok else "FAIL ",label)
func sum_water(w)->int:
	var total:=0
	for r in w.Entities.Basins.rows(w):total+=int(r.stock)
	return total
func norm(v:Variant)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func run()->void:
	var store:=Store.new(Store.FORMAL_PATH);var rows:=store.candidates()
	if rows.is_empty():ck(false,"official journal available");quit(1);return
	var state:Dictionary=rows[0].state
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var id:String=state.regional_world.active
	var validated:Dictionary={}
	ck(S.validate_envelope(state.regional_world,state.ecology,validated),"original official snapshot validates")
	var old=validated.get("model")
	if old==null:quit(1);return
	var before:int=C.Basins.components(old,old.water_cells).size()
	var old_stock:=sum_water(old)
	var p:Vector2i=old.pos(state.cell)
	ck(game.apply_snapshot(state),"actual formal scene loads migrated official state in memory")
	var w=game.ecology
	var after:int=C.Basins.components(w,w.water_cells).size()
	ck(after==1 and before>1,"all original main-map waters form one connected component")
	ck(w.water_cells.size()==old.water_cells.size() and sum_water(w)==old_stock,"exact water area and stock retained")
	ck(w.animals.keys().size()==old.animals.keys().size() and w.animals.keys().all(func(k):return old.animals.has(k) and norm(w.animals[k].cell)==norm(old.animals[k].cell) and w.animals[k].hp==old.animals[k].hp and w.animals[k].exp==old.animals[k].exp),"all original creatures positions and progress retained")
	ck(w.minute==old.minute and game.cell==p,"player cell and clock retained")
	ck(old.resources.values().all(func(r):return r.kind=="water" or (w.resources.has(r.id) and w.resources[r.id].stock==r.stock and norm(w.resources[r.id].cell)==norm(r.cell))),"all non-water resource IDs positions and stock retained")
	ck(w.Entities.Basins.valid(w,w.resources,w.water_cells,true) and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"canonical basin validation and conservation")
	var mouths:=0;var planned:=0
	for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		var f:=C.border_fraction(id,d)
		if f<0:continue
		planned+=1
		if w.Entities.liquid_at(w,C.boundary(w,d,f)):mouths+=1
	ck(mouths==planned and mouths>0,"all planned outlets actually wet on loaded old map")
	var snap:Dictionary=w.snapshot()
	var copy=S.restore_native(id,JSON.parse_string(JSON.stringify(snap)),w.get_meta("regional_known_ids",{}))
	ck(copy!=null and copy.water_cells.size()==w.water_cells.size(),"migrated snapshot restores natively")
	if copy!=null:ck(S.upgrade_rivers(copy,p)==copy,"migration idempotent")
	var added:Array=[]
	for k in w.water_cells:
		if not old.water_cells.has(k):added.append(w.pos(w.water_cells[k]))
	ck(not added.is_empty(),"actual new water cells rather than renamed basin IDs")
	var swim_ok:=false;var swim_at:=Vector2i(-1,-1)
	for q:Vector2i in added:
		if w.Entities.water_depth(w,q)<2:continue
		for d:Vector2i in w.DIRS:
			var from:=q+d
			if not w.Entities.liquid_at(w,from) or w.Entities.water_depth(w,from)<2:continue
			var uid:String=w.spawn("MAGIKARP",from,"MALE",false,[],false)
			if uid=="":continue
			var a:Dictionary=w.animals[uid]
			if not w.Motor.queue_ground(w,a,q,"swim"):continue
			for i in range(360):
				w.advance_realtime(w.Motor.DT)
				if w.pos(a.cell)==q and not a.has("rt_walk"):swim_ok=true;swim_at=q;break
			if swim_ok:break
		if swim_ok:break
	ck(swim_ok,"native continuous swimming enters newly carved river cell")
	if DisplayServer.get_name()!="headless" and swim_ok:
		var focus:Vector2=Vector2(swim_at*32)
		game.camera.position_smoothing_enabled=false;game.camera.global_position=focus;game.camera.reset_smoothing();game.camera.force_update_scroll()
		await process_frame
		game.ecology_view.stream_sections();game.ecology_view.sync_actors(false)
		await process_frame;await RenderingServer.frame_post_draw
		var layer:TileMapLayer=game.ecology_view.get_node("Terrain")
		ck(layer.get_cell_atlas_coords(swim_at).x>=2,"new river uses native animated water tile on actual formal renderer")
		var im:=root.get_texture().get_image()
		ck(im!=null and im.save_png(ProjectSettings.globalize_path("res://.motion-unification/river-legacy-dec07/actual-river.png"))==OK,"real GPU viewport capture")
	print("RIVER_LEGACY_GEOMETRY added=",added.size()," swim_cell=",swim_at)
	print("LEGACY_RIVER_RESULT ",checks," failed=",failures," revision=",rows[0].revision," before=",before," after=",after," mouths=",mouths,"/",planned)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
