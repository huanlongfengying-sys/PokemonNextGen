extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const A=S.Atlas
var failures:=0
var checks:=0
func ck(ok:bool,label:String)->void:
	checks+=1;failures+=int(not ok)
	print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run():
	var count:=0;var old_count:=0;var mouths:=0;var old_peaks:=0;var new_peaks:=0;var modified:=0
	for id in ["0,4","4,3","0,6","8,3","-2,0","-2,1"]:
		var w=S.model(id);w.setup(int(A.tile(id).seed))
		ck(w.initialized and w.totals.get(H.ESCARPMENTS,false),"new native geography "+id)
		if not w.initialized:continue
		var old:Dictionary=w.totals.duplicate();old.erase(H.ESCARPMENTS)
		var before:=H.base_grid(w,old);var after:=H.base_grid(w)
		var prior:Dictionary=w.totals.duplicate();prior.erase(H.RIDGE_RELIEF)
		var prior_grid:=H.base_grid(w,prior)
		old_peaks+=prior_grid.count(H.MAX_HEIGHT);new_peaks+=after.count(H.MAX_HEIGHT)
		for i in range(after.size()):modified+=int(after[i]!=prior_grid[i])
		var border:=true;var cliffs:=0;var legacy_cliffs:=0;var portals:=0;var valid:=true
		var fresh:Array=[];var wet_candidates:=0;var wet_mouths:=0
		for k in w.water_cells:
			var p:Vector2i=w.pos(w.water_cells[k])
			if w.Entities.Basins.medium(w,p)=="fresh":fresh.append(p)
		for y in range(w.map_height):
			for x in range(w.map_width):
				var p:=Vector2i(x,y);var i:int=y*w.map_width+x
				if x==0 or y==0 or x==w.map_width-1 or y==w.map_height-1:border=border and before[i]==after[i]
				if y==0:continue
				var j:int=i-w.map_width
				cliffs+=int(after[j]-after[i]>H.MAX_WALK_RISE)
				legacy_cliffs+=int(before[j]-before[i]>H.MAX_WALK_RISE)
				if after[j]-after[i]>H.MAX_WALK_RISE and H.mountain_face(w,p) and w.walkable(p) and not w.water_cells.has(w.key(p)):
					wet_candidates+=int(fresh.any(func(q):return w.distance(p,q)<=16))
		for c in w.caves.values():
			if c.kind!="mountain":continue
			for e in c.portals:
				var p:Vector2i=w.pos(e.surface);portals+=1
				wet_mouths+=int(fresh.any(func(q):return w.distance(p,q)<=16))
				valid=valid and H.mountain_face(w,p) and not w.water_cells.has(w.key(p)) and H.edge_allowed(w,p,p+Vector2i.DOWN) and not H.edge_allowed(w,p,p+Vector2i.UP)
		ck(border,"old/new border heights identical "+id)
		ck(valid,"all actual mountain entrances backed by impassable rock "+id)
		ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water stock conserved "+id)
		print("REGION ",id," biome=",A.tile(id).biome," old_cliffs=",legacy_cliffs," cliffs=",cliffs," mountain_mouths=",portals," fresh_near_faces=",wet_candidates," wet_mouths=",wet_mouths)
		count+=cliffs;old_count+=legacy_cliffs;mouths+=portals
		if id=="0,4":
			w.next_uid=A.initial_uid(id)
			var G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
			var seeded:bool=G.founders(w,A.tile(id))
			var restored=S.restore_native(id,w.snapshot()) if seeded else null
			ck(restored!=null and H.grid(restored)==after,"new geography canonical save round trip")
		w=null
		await process_frame
	ck(count>old_count and mouths>0,"more genuine cliffs and naturally generated mountain mouths")
	ck(modified>0 and new_peaks<old_peaks,"new summit relief reduces clipped flat peak area")
	print("RIDGE_RELIEF old_capped=",old_peaks," new_capped=",new_peaks," modified=",modified)
	print("CONTOUR_RESULT ",checks-failures,"/",checks," cliffs ",old_count," -> ",count," mouths ",mouths)
	quit(int(failures>0))
