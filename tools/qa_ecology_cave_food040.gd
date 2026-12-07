extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const View=preload("res://runtime/ecology/ecology_cave_view.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func move_to(w,a:Dictionary,p:Vector2i)->bool:
	for i in range(100):
		if C.pos(a.underground.cell)==p and not a.underground.has("motion"): return true
		C.request_move(w,a,p)
		for f in range(120): C.advance(w,a)
	return false
func run()->void:
	var w:=W.new(); w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.setup(20261204)
	var c:Dictionary=w.caves["burrow:0001"]
	var a:Dictionary={}
	for animal in w.animals.values():
		if animal.species_id=="RATTATA": a=animal; break
	check(not a.is_empty(),"native rodent found")
	if a.is_empty(): quit(1); return
	w.minute=420
	a.energy=90.0; a.hunger=50.0; a.thirst=20.0
	var source:Dictionary={}
	for r in w.resources.values():
		if r.kind=="seed" and r.stock>0 and not w.resource_cells(a,r,false).is_empty(): source=r; break
	check(not source.is_empty(),"actual seed source")
	if source.is_empty(): quit(1); return
	var goal:Vector2i=w.resource_cells(a,source,false)[0]
	a.cell=w.xy(goal) # explicit isolated starting pose
	var stock:int=source.stock
	check(C.collect_supply(w,a,{"id":source.id,"goal":goal}) and source.stock==stock-1 and a.has("cave_food"),"actual collection debits source exactly once")
	a.cell=c.portals[0].surface.duplicate()
	check(C.enter(w,a,c.id,0),"actual cave mouth entry")
	if not a.has("underground"): quit(1); return
	var storage:=Vector2i(-1,-1)
	for key in c.tiles:
		if c.tiles[key].room=="storage": storage=C.point(key); break
	check(storage.x>=0 and move_to(w,a,storage),"actual route into storage")
	var view:=View.new(); root.add_child(view)
	check(view.configure(w,c.id),"cave shares real world and animator")
	view.sync(0.05)
	var node:Node2D=view.actors[a.uid]
	check(node.get_node("CarriedLeaf").visible,"carried original seed visible before deposit")
	check(C.deposit(w,a) and not a.has("cave_food") and c.cache.size()==1,"actual deposit moves ownership into cache")
	view.sync(0.05)
	check(not node.get_node("CarriedLeaf").visible and view.cache_views.size()==1,"deposited seed displayed only as cache")
	var hunger:float=a.hunger; var before:int=w.totals.get("seed_eaten",0)
	check(C.eat_cache(w,a) and c.cache.is_empty() and a.hunger<hunger and int(w.totals.seed_eaten)==before+1,"actual cache consumption")
	view.sync(0.1)
	check(node.get_meta("activity")=="rodent_nibble" and node.get_node("FoodLeaf").visible and view.cache_views.is_empty(),"underground nibble uses authoritative seed prop")
	var initial:float=node.get_meta("food_age"); var serial:int=view.rendered_presentation_serial
	var committed:int=w.totals.seed_eaten
	var sheet:=Image.create_empty(960,480,false,Image.FORMAT_RGBA8)
	for i in range(6):
		view.sync(0.12)
		await process_frame
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			var point:=root.get_canvas_transform()*node.global_position
			var rect:=Rect2i(clampi(int(point.x)-80,0,im.get_width()-160),clampi(int(point.y)-80,0,im.get_height()-160),160,160)
			var crop:=im.get_region(rect); crop.resize(320,240,Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(crop,Rect2i(0,0,320,240),Vector2i(i%3*320,i/3*240))
	check(float(node.get_meta("food_age"))>initial and view.rendered_presentation_serial==serial and int(w.totals.seed_eaten)==committed,"same receipt does not restart or consume again")
	view.sync(0.2)
	check(not node.get_node("FoodLeaf").visible,"food prop expires after consumption")
	a.activity="rest"; view.sync(0)
	check(not node.has_meta("food_receipt") and not node.get_node("FoodLeaf").visible,"interruption clears presentation metadata")
	if DisplayServer.get_name()!="headless": check(sheet.save_png("res://.motion-unification/visual040_cave_nibble.png")==OK,"GPU cave food frames")
	print("CAVE_FOOD_VISUAL040 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)