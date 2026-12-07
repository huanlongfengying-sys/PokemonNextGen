extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.setup(20261203)
	for i in range(2):
		var q:float=[0.0,1.0][i]; var placed:=false
		for y in range(24,40,3):
			for x in range(6,28,3):
				var p:=Vector2i(x,y); var preview:Dictionary={"uid":"preview","species_id":"CATERPIE","is_egg":false,"size_value":q}
				if not Space.landing_clear(w,preview,p): continue
				var uid:=w.spawn("CATERPIE",p,"FEMALE" if i==0 else "MALE")
				if uid=="": continue
				w.animals[uid].size_value=q; placed=true; break
			if placed: break
	var a:Dictionary=w.animals["wild:caterpie:000005"]
	for i in range(576):
		w.tick()
		if w.minute%20==0 and (a.hunger>=40 or a.thirst>=55):
			var t:=w.nearest(a,"tree"); var wt:=w.nearest(a,"water"); var r:Dictionary=w.resources.get(a.target,{})
			print("NEED_TRACE ",JSON.stringify({"minute":w.minute,"hunger":a.hunger,"thirst":a.thirst,"cell":a.cell,"activity":a.activity,"target":a.target,"attach":a.attached,"tree":t,"water":wt,"target_cell":r.get("cell",[]),"target_occupants":r.get("occupants",[]),"rejected":a.get("space_rejected_tree",""),"retry":a.get("space_tree_retry",0),"stock":r.get("stock",0)}))
	quit(0)
