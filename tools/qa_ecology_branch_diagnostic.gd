extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.setup(20261204)
	var captured:=false
	for i in range(6500):
		w.tick()
		for a in w.animals.values():
			if not a.alive or a.attached=="" or (a.hunger<90 and a.thirst<90) or int(a.get("space_wait",0))<2: continue
			var here:=w.pos(a.cell); var from:=Space.location(w,a,here,0,false)
			print("STUCK ",JSON.stringify({"minute":w.minute,"actor":a,"tree":w.resources[a.attached]}))
			for b in w.animals.values():
				if not w.visible_body(b) or b.uid==a.uid: continue
				var bp:=Space.location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),Space.airborne(b))
				if bp.distance_to(from)<240.0:
					print("NEAR ",JSON.stringify({"uid":b.uid,"species":b.species_id,"cell":b.cell,"branch":b.get("branch_slot",-1),"tree":b.attached,"pos":str(bp),"air":Space.airborne(b),"action":b.activity,"hunger":b.hunger,"thirst":b.thirst}))
			for p in [here,here+Vector2i.LEFT,here+Vector2i.RIGHT,here+Vector2i.UP,here+Vector2i.DOWN]:
				if not w.walkable(p,true): continue
				var possible:Array=[]
				for band in range(5):
					var to:=Space.location(w,a,p,band,true)
					if Space.permits(w,a,from,to): possible.append([band,from.distance_to(to)])
				print("EXIT ",p," bands=",possible," walkable_ground=",w.walkable(p))
			var f:=FileAccess.open("res://branch_stuck_007.json",FileAccess.WRITE); f.store_string(JSON.stringify(w.snapshot())); f.close()
			captured=true; break
		if captured: break
	print("DIAGNOSTIC captured=",captured," minute=",w.minute); quit()
