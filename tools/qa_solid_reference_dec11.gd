extends RefCounted
const Entities=preload("res://runtime/ecology/ecology_entities.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const S=preload("res://runtime/ecology/ecology_spatial_motion.gd")
static func solid_clear(w,a:Dictionary,from:Vector3,to:Vector3,known_shape:Array=[])->bool:
	if not Entities.Heightfield.clear_segment(w,from,to):return false
	if not w.size_variation_enabled: return true
	var shape:=S.cached_shape(w,a) if known_shape.is_empty() else known_shape; var ext:Vector3=shape[2]; var full:Vector3=shape[0]
	# World boundaries include the full physical body. Ground support is
	# determined by the feet; wings may overhang the bank without swimming.
	if to.x-full.x< -16.0 or to.y-full.y< -16.0 or to.x+full.x>(w.map_width-0.5)*32.0 or to.y+full.y>(w.map_height-0.5)*32.0: return false
	if to.z==0.0 and not w.walkable(Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))):
		# A falling dead body may settle in water; living non-swimmers may not.
		var cell:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
		var depth:int=w.Entities.water_depth(w,cell)
		var crossing:bool=w.environment_enabled and ((a.get("rt_space",{}).get("action") in ["swim","water_dive"] and depth>0 and depth<=Profiles.swim_depth(a)) or Profiles.aquatic_resident(a) or Entities.surface_swimming(w,a,cell)) and w.Entities.liquid_at(w,cell)
		if not crossing and (a.get("alive",true) or not w.water_cells.has(w.key(cell))): return false
	elif to.z==0.0 and Profiles.aquatic_resident(a): return false
	if to.z<0.0:
		var wet_cell:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
		var job:Dictionary=a.get("rt_space",{})
		if job.get("action")=="skill_medium" and job.host=="DIG":
			if not w.Entities.can_dig(w,wet_cell) or to.z< -w.Motor.medium_depth(a,"DIG") or Vector2(to.x,to.y).distance_to(Vector2(from.x,from.y))>0.001:return false
		elif not w.environment_enabled or (job.get("action")!="water_dive" and not (job.get("action")=="skill_medium" and job.host=="DIVE")) or to.z< -Profiles.dive_depth(a) or w.Entities.water_depth(w,wet_cell)<2 or to.z< -float(w.Entities.water_column(w,wet_cell)) or not w.Entities.liquid_at(w,wet_cell): return false
	var radius:=16.0 if w.environment_enabled else 8.0
	var absolute_from:=Entities.Heightfield.absolute(w,from)
	var absolute_to:=Entities.Heightfield.absolute(w,to)
	var minx:=floori((minf(from.x,to.x)-ext.x-radius)/32.0); var maxx:=ceili((maxf(from.x,to.x)+ext.x+radius)/32.0)
	var miny:=floori((minf(from.y,to.y)-ext.y-radius)/32.0); var maxy:=ceili((maxf(from.y,to.y)+ext.y+radius)/32.0)
	if minf(from.z,to.z)-ext.z<32.0 and maxf(from.z,to.z)+ext.z>30.0:
		for p:Vector2i in Entities.Buildings.platform_cells(w,Rect2i(minx,miny,maxx-minx+1,maxy-miny+1)):
			if S.swept_overlap(absolute_from,absolute_to,Vector3(p.x*32,p.y*32,31+Entities.Heightfield.height(w,p)),ext+Vector3(16,16,1)):return false
	if minf(from.z,to.z)-ext.z<(120.0 if w.environment_enabled else 60.0):
		var climbing:bool=false
		var check_climb:bool=from.z>0.0 or to.z>0.0
		if check_climb:climbing=bool(Profiles.get_profile(a).get("climb",false))
		for row in w.solid_candidates(Rect2i(minx,miny,maxx-minx+1,maxy-miny+1)):
			var id:String=row[1]; var cell:Vector2i=row[0]
			var resource:Dictionary=w.resources[id]
			if not Entities.solid(resource): continue
			var support:=Entities.trunk(resource)
			var p:=Vector3(cell.x*32.0,cell.y*32.0,support.z); var span:=ext+support
			# Intentional trunk/branch contact retains the original exceptions.
			if a.get("attached","")==id and climbing and from.z>0.0 and to.z==0.0:
				var endpoint:Vector3=(to-p).abs()
				if endpoint.x>=span.x or endpoint.y>=span.y or endpoint.z>=span.z: continue
			if climbing and from.z==0.0 and to.z>0.0 and absf(from.x-p.x)+absf(from.y-p.y)==32.0:
				var on_branch:=false
				for slot in range(Entities.tree_slots(resource)) if resource.kind=="tree" else []:
					if to.is_equal_approx(S.branch_position(w,resource,slot)): on_branch=true; break
				if on_branch: continue
			if S.swept_overlap(absolute_from,absolute_to,p+Vector3(0,0,Entities.Heightfield.height(w,cell)),span): return false
	for cell in S.player_collision_cells(w):
		if not w.inside(cell): continue
		if S.swept_overlap(absolute_from,absolute_to,Vector3(cell.x*32.0,cell.y*32.0,Entities.Heightfield.height(w,cell)),full+Vector3(10,10,24)): return false
	return true
