extends "res://tools/qa_partner_natural_care_0924_dec13.gd"
const INPUT="res://qa_reports/partner_natural_research_live_0942_dec13.json"
const MATERIALS="res://qa_reports/partner_natural_materials_0944_dec13.json"
func screen_for(g,id:String)->Vector2:
	var depth=g.native_orbit_depth
	if not is_instance_valid(depth) or not depth.active:return Vector2(-1,-1)
	for row in depth.proxies.values()+depth.resident_draw_rows():
		if not row.has("vertices") or not is_instance_valid(row.source):continue
		var node:Node=row.source;var owner:Dictionary={}
		while node!=null and node!=depth.view:
			if node.has_meta("depth_target"):owner=node.get_meta("depth_target");break
			node=node.get_parent()
		if owner.get("resource","")!=id:continue
		for j in range(0,row.vertices.size(),3):
			var v:Vector3=(depth.pick_vertex(row.vertices[j],row.projected,row)+depth.pick_vertex(row.vertices[j+1],row.projected,row)+depth.pick_vertex(row.vertices[j+2],row.projected,row))/3.0
			var test:Vector2=depth.transform_to_screen*Vector2(v.x,v.y)
			if root.get_visible_rect().has_point(test) and depth.pick(test).get("resource","")==id:return test
	# Actual terrain/resource pick also handles flat grass without a proxy.
	var p:Vector2i=g.ecology.pos(g.ecology.resources[id].cell)
	for x in [8,16,24]:
		for y in [8,16,24]:
			var local:Vector2=g.OrbitProjection.project_cell(g.ecology,p,Vector2(x,y));var test:Vector2=g.actor_layer.get_global_transform_with_canvas()*local
			if root.get_visible_rect().has_point(test) and depth.pick(test).get("resource","")==id:return test
	return Vector2(-1,-1)
func approach_resource(g,r:Dictionary)->bool:
	var w=g.ecology;var p:Vector2i=w.pos(r.cell)
	for i in range(6):
		if w.distance(g.cell,p)<=1:return true
		var choices:Array=[]
		for d in w.DIRS:
			var q:Vector2i=p+d
			if not g.player_nav_candidate(q):continue
			var path:Array=g.player_nav_route(q)
			if not path.is_empty():choices.append([path.size(),q])
		choices.sort_custom(func(a,b):return a[0]<b[0])
		if choices.is_empty():return false
		if not is_instance_valid(g.trainer_menu):
			if await open_field(g):g.trainer_menu.hide();await process_frame
		var moved:bool=await walk(g,choices[0][1])
		if not moved:break
	return w.distance(g.cell,p)<=1
func resource_click(g,id:String,action:String)->bool:
	for i in range(3):await process_frame
	var at:=screen_for(g,id)
	if at.x<0:return false
	if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
	mouse(root,at,MOUSE_BUTTON_RIGHT);await process_frame
	var stop:=Time.get_ticks_msec()+3000
	while Time.get_ticks_msec()<stop and (not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible):await process_frame
	if not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible or g.trainer_menu_target!=id:return false
	var row:int=g.trainer_menu_rows.find_custom(func(r):return r.value==action)
	if row<0:g.trainer_menu.hide();return false
	await select_menu(g,row);await settle(g)
	return true
func quantity(g,id:String)->int:return T.bag(g.ecology,T.PLAYER).quantity(id)
func gather(g,item:String,kinds:Array,amount:int,action:String)->bool:
	var w=g.ecology;var tried:Dictionary={}
	for attempt in range(8):
		if quantity(g,item)>=amount:return true
		var candidates:Array=[]
		for r in w.resources.values():
			if r.kind in kinds and int(r.stock)>0 and not tried.has(r.id):
				var distance:int=w.distance(g.cell,w.pos(r.cell))
				if distance<=40:candidates.append([distance,r.id])
		candidates.sort_custom(func(a,b):return a[0]<b[0])
		if candidates.is_empty():return false
		var id:String=candidates[0][1];var r:Dictionary=w.resources[id];tried[id]=true
		if not await approach_resource(g,r):print("MATERIAL_APPROACH_FAILED ",id," ",g.cell);continue
		for rep in range(4):
			var before:=quantity(g,item)
			if not await resource_click(g,id,action):print("MATERIAL_CLICK_FAILED ",id," ",g.cell);break
			print("MATERIAL ",id," ",item," ",before," -> ",quantity(g,item)," ",g.ecology_view.interaction_notice)
			if quantity(g,item)>=amount:return true
			if quantity(g,item)<=before:break
	return quantity(g,item)>=amount
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(INPUT));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var wood:=await gather(g,"ECO_WOOD",["log","driftwood"],5,"resource_material")
	var fiber:=await gather(g,"ECO_FIBER",["grass"],12,"resource_fiber")
	print("MATERIAL_RESULT ",JSON.stringify({"wood":wood,"fiber":fiber,"bag":T.bag(g.ecology,T.PLAYER).counts,"cell":str(g.cell),"minute":g.ecology.minute}))
	write_journal(g,uid,MATERIALS)
	await shot("natural_materials_0944")
	quit(0 if wood and fiber else 1)
