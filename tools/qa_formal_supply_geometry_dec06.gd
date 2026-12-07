extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	for a in w.animals.values():
		if a.species_id not in ["SNORLAX","ONIX","LICKITUNG","GRIMER","SEEL","GASTLY"]:continue
		var p:Dictionary=w.Profiles.get_profile(a)
		var c=w.Motor.Contact
		var mouth:Dictionary=c.mouth_offsets(a,false)
		var shape:Array=w.SpatialMotion.cached_shape(w,a)
		var kind:String=p.diet
		var center:Vector2i=w.pos(a.cell)
		var sites:=0;var clear:=0;var routes:=0;var stock:=0;var rows:=0
		if kind in ["seed","flower"]:
			for id in w.indexed_resource_ids(kind,center,40):
				var r:Dictionary=w.resources[id]
				if r.stock<=0:continue
				rows+=1;stock+=int(r.stock)
				for q in w.resource_cells(a,r,false,40):
					sites+=1
					var site:Dictionary=c.food_site(w,a,r,q)
					if not w.Motor.clear(w,a,Vector2(q)*32.0,site.stand):continue
					clear+=1
					if center==q or not w.route(center,q,false,w.ground_blockers(a.uid)).is_empty():routes+=1
		print("SUPPLY_GEOMETRY ",JSON.stringify({"species":a.species_id,"cell":a.cell,"diet":kind,"meat":p.get("meat_diet",""),"size":a.size_value,"mouth":mouth,"shape":str(shape),"resource_rows":rows,"stock":stock,"contact_sites":sites,"clear_sites":clear,"route_sites":routes,"nearest":w.nearest(a,kind,true) if kind in ["seed","flower","tree","grass"] else {}}))
	root.remove_child(game);game.free();quit()
