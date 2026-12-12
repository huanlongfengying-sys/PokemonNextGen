extends RefCounted
## Deterministic sampled surface, using the existing regional Atlas noise.
## Heightmap approach references the retained Godot Voxel heightmap generator.
## No scene nodes, per-frame terrain simulation or second save owner.
## Existing relative Z contracts remain valid: absolute Z = support + local Z.
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const VERSION="surface_height_v1"
const LANDFORMS="natural_landforms_v2"
const ESCARPMENTS="regional_escarpments_v1"
const RIDGE_RELIEF="regional_ridge_relief_v1"
const STEP:=8
const MAX_WALK_RISE:=8
const MAX_HEIGHT:=80
## Orthographic terrain relief is deliberately exaggerated for legible
## mountain silhouettes. Collision, soil, water and save heights stay in
## canonical units; local flight/body offsets retain their native scale.
const DISPLAY_BASE_RISE:=2
const DISPLAY_RISE:=6
const DISPLAY_FOOT:=32
const MAX_DISPLAY_HEIGHT:=DISPLAY_FOOT*DISPLAY_BASE_RISE+(MAX_HEIGHT-DISPLAY_FOOT)*DISPLAY_RISE
const MIN_VIEW_PITCH:=0.12 # sin(6.89 degrees above the horizontal)
const SURFACE_POINTS=[Vector2.ZERO,Vector2(-16,-16),Vector2(0,-16),Vector2(16,-16),Vector2(16,0),Vector2(16,16),Vector2(0,16),Vector2(-16,16),Vector2(-16,0)]
static func display_elevation(h:float)->float:return minf(h,DISPLAY_FOOT)*DISPLAY_BASE_RISE+maxf(0.0,h-DISPLAY_FOOT)*DISPLAY_RISE
static func display_height(w,p:Vector2i)->int:return roundi(display_elevation(height(w,p)))
## Reuse Godot's native AStarGrid2D storage and search. Only the edge
## cost is specialized; no per-agent search graph or duplicate world.
class GroundGrid extends AStarGrid2D:
	var heights:=PackedByteArray()
	var stride:int=0
	func _compute_cost(from_id:Vector2i,to_id:Vector2i)->float:
		var rise:int=int(heights[to_id.y*stride+to_id.x])-int(heights[from_id.y*stride+from_id.x])
		return 1000000000.0 if absi(rise)>MAX_WALK_RISE else 1.0+maxf(0.0,float(rise))/32.0
	func _estimate_cost(from_id:Vector2i,to_id:Vector2i)->float:
		return float(absi(from_id.x-to_id.x)+absi(from_id.y-to_id.y))
static func enabled(w,state:Dictionary={})->bool:
	var totals:Dictionary=w.totals if state.is_empty() else state
	return w.environment_enabled and w.expanded_formal_kanto and totals.get(VERSION,false)
static func activate_fresh(w)->void:
	if w.minute==0 and w.animals.is_empty() and w.environment_enabled and w.expanded_formal_kanto:
		w.totals[VERSION]=true
		w.totals[LANDFORMS]=true
		if w.totals.get(Atlas.GEOGRAPHY,false):
			w.totals[ESCARPMENTS]=true
			w.totals[RIDGE_RELIEF]=true
		w.remove_meta("surface_height_cache")
static func base_grid(w,state:Dictionary={})->PackedByteArray:
	var region:String=str(w.get_meta("region_id",Atlas.ANCHOR))
	var modern:bool=(w.totals if state.is_empty() else state).get(LANDFORMS,false)
	var geography:bool=(w.totals if state.is_empty() else state).get(Atlas.GEOGRAPHY,false)
	var escarpments:bool=(w.totals if state.is_empty() else state).get(ESCARPMENTS,false)
	var ridged:bool=(w.totals if state.is_empty() else state).get(RIDGE_RELIEF,false)
	var signature:=[region,w.map_width,w.map_height,modern,geography,escarpments,ridged]
	var old:Dictionary=w.get_meta("surface_height_cache",{})
	if old.get("signature",[])==signature:return old["values"]
	var spec:Dictionary=Atlas.tile(region,Atlas.SEED,geography)
	var noise:=Atlas.noise(int(spec.get("seed",Atlas.SEED))+771,0.022)
	var ridge:=Atlas.noise(int(spec.get("seed",Atlas.SEED))+981,0.012)
	var field:=PackedByteArray()
	field.resize(w.map_width*w.map_height)
	if geography:
		var f:=Atlas.fields();var detail:=Atlas.noise(Atlas.SEED+9923,2.6)
		var sea_cells:=PackedInt32Array()
		var ridge_field:=Atlas.noise(Atlas.SEED+1927,1.15)
		var crest:=Atlas.noise(Atlas.SEED+19731,5.2)
		var size:=Vector2i(w.map_width,w.map_height)
		var origin:=Vector2(Atlas.point(region));var dx:=maxi(1,size.x-1);var dy:=maxi(1,size.y-1)
		var low_noise:FastNoiseLite=f[0];var broad_noise:FastNoiseLite=f[1]
		for y in range(size.y):
			var latitude:=float(y)/dy-0.5;var row:=y*size.x
			for x in range(size.x):
				var q:=origin+Vector2(float(x)/dx-0.5,latitude)
				var broad:=float(broad_noise.get_noise_2dv(q))
				var land:=Atlas.continent_samples(q,float(low_noise.get_noise_2dv(q)),broad)
				if land<Atlas.SEA_LEVEL:sea_cells.append(row+x);continue
				var hills:=Atlas.relief_sample(broad)
				var ridge_value:=float(ridge_field.get_noise_2dv(q))
				var rocky_mass:=smoothstep(0.35,0.72,hills)*smoothstep(-0.12,0.42,ridge_value)
				var h:=maxf(0.0,(float(detail.get_noise_2dv(q))+0.5)*lerpf(8.0,28.0,hills)+rocky_mass*64.0)
				if escarpments and rocky_mass>=0.34:
					# A coherent exposed rock stratum, not isolated random steps.
					# Retain the old shared boundary and all saved v3 heights.
					var edge:=mini(mini(x,y),mini(size.x-1-x,size.y-1-y))
					h+=24.0*smoothstep(0.0,10.0,float(edge))
					if ridged:
						# Coherent crest and valley detail only on the elevated mass.
						# Keep the base of the cliff and the shared region seam.
						var interior:=smoothstep(0.0,12.0,float(edge))
						var upper:=smoothstep(52.0,78.0,h)
						h+=interior*upper*(-12.0+14.0*float(crest.get_noise_2dv(q)))
				h*=smoothstep(Atlas.SEA_LEVEL,Atlas.SEA_LEVEL+0.12,land)
				field[row+x]=clampi(roundi(h/STEP)*STEP,0,MAX_HEIGHT)
		w.set_meta("surface_height_cache",{"signature":signature,"values":field,"sea_cells":sea_cells})
		return field
	var strength:float=1.0 if spec.get("biome")=="highland" else 0.65
	var masses:Dictionary={}
	if modern:
		var rng:=RandomNumberGenerator.new();rng.seed=int(spec.seed)+4861
		for sy in range(ceili(float(w.map_height)/72.0)):
			for sx in range(ceili(float(w.map_width)/96.0)):
				var center:=Vector2(sx*96+rng.randi_range(30,66),sy*72+rng.randi_range(24,43))
				masses[Vector2i(sx,sy)]=[center,Vector2(rng.randf_range(18,29),rng.randf_range(13,22)),rng.randf_range(48,65)]
	for y in range(w.map_height):
		for x in range(w.map_width):
			# Level the map borders and legacy NW arrival area so existing
			# cross-region portals and the starting village stay compatible.
			var edge:int=mini(mini(x,y),mini(w.map_width-1-x,w.map_height-1-y))
			var blend:=clampf(float(edge-3)/12.0,0.0,1.0)
			if x<72 and y<56:blend*=clampf(maxf(float(x-64),float(y-48))/8.0,0.0,1.0)
			var n:=noise.get_noise_2d(x,y)
			var r:=ridge.get_noise_2d(x,y)
			var h:=maxf(0.0,(n+0.55)*30.0)
			# Broad ridge with actual abrupt exposed escarpments and gentler
			# approaches where its contour fades.
			if r>0.23 and n>0.05:h+=24.0
			if modern:
				# Broad connected ridges and rocky plateaux, rather than
				# scattered one-cell cliffs. Same seed on every restore.
				h=maxf(0.0,(n+0.48)*22.0)
				var mass:Array=masses[Vector2i(x/96,y/72)]
				var radial:float=((Vector2(x,y)-mass[0])/mass[1]).length()+n*0.12
				if radial<1.15:
					h=maxf(h,float(mass[2])*clampf((1.15-radial)/0.75,0.0,1.0)+(24.0 if radial<0.68 else 0.0))
				if spec.biome=="highland":h*=1.12
				field[y*w.map_width+x]=clampi(roundi(h*blend/STEP)*STEP,0,MAX_HEIGHT)
				continue
			field[y*w.map_width+x]=clampi(roundi(h*strength*blend/STEP)*STEP,0,MAX_HEIGHT)
	w.set_meta("surface_height_cache",{"signature":signature,"values":field})
	return field
static func grid(w)->PackedByteArray:
	var base:=base_grid(w)
	var edits:Dictionary=w.totals.get("surface_height_edits",{})
	if edits.is_empty():return base
	var out:=base.duplicate()
	for k in edits:
		var p:=Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
		if w.inside(p):out[p.y*w.map_width+p.x]=int(edits[k])
	return out
static func height(w,p:Vector2i,state:Dictionary={})->int:
	if not enabled(w,state) or not w.inside(p):return 0
	var totals:Dictionary=w.totals if state.is_empty() else state
	var edits:Dictionary=totals.get("surface_height_edits",{})
	if not edits.is_empty() and edits.has(w.key(p)):return int(edits[w.key(p)])
	return int(base_grid(w,state)[p.y*w.map_width+p.x])
## The water surface remains the existing Z=0 support. Bathymetry is a
## derived second boundary of the same column, not another terrain owner.
static func marine_column(w,p:Vector2i)->int:
	if not w.inside(p):return 0
	var region:String=w.get_meta("region_id",Atlas.ANCHOR)
	var signature:=[region,w.map_width,w.map_height]
	var cache:Dictionary=w.get_meta("marine_column_cache",{})
	if cache.get("signature",[])!=signature:
		var f:=Atlas.fields()
		var ridges:=Atlas.noise(Atlas.SEED+11929,3.0)
		var size:=Vector2i(w.map_width,w.map_height)
		var depths:=PackedByteArray();depths.resize(size.x*size.y)
		for y in range(size.y):
			for x in range(size.x):
				var q:=Atlas.world_point(region,Vector2i(x,y),size)
				var shelf:=clampf((Atlas.SEA_LEVEL-Atlas.continent(q,f))/Atlas.SEA_LEVEL,0.0,1.0)
				var relief:=float(ridges.get_noise_2dv(q))
				depths[y*size.x+x]=clampi(roundi((8.0+shelf*(112.0+relief*48.0))/4.0)*4,8,128)
		cache={"signature":signature,"values":depths};w.set_meta("marine_column_cache",cache)
	return int(cache.values[p.y*w.map_width+p.x])
## A compound spatial query shares one read-only terrain reference.
## Keep sparse edits live; no second terrain owner or stale merged cache.
static func read_height(w,p:Vector2i,base:PackedByteArray,edits:Dictionary)->int:
	if not w.inside(p):return 0
	if not edits.is_empty():
		var k:String=w.key(p)
		if edits.has(k):return int(edits[k])
	return int(base[p.y*w.map_width+p.x])
static func cell(p:Vector2)->Vector2i:
	return Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
static func sample(w,p:Vector2,state:Dictionary={})->float:
	if not enabled(w,state):return 0.0
	# Continuous support on gentle edges, but do not smooth a cliff into
	# an invisible traversable ramp.
	var base:=base_grid(w,state)
	var edits:Dictionary=(w.totals if state.is_empty() else state).get("surface_height_edits",{})
	return sample_grid(w,p,base,edits)
## Shared sampler for callers that already resolved the authoritative grid.
## The reference is query-local; sparse edits remain visible.
static func sample_grid(w,p:Vector2,base:PackedByteArray,edits:Dictionary)->float:
	var at:=cell(p);var h:=float(read_height(w,at,base,edits))
	var delta:=p/32.0-Vector2(at)
	var q:=at+Vector2i(signi(roundi(delta.x*10000)),0)
	var r:=at+Vector2i(0,signi(roundi(delta.y*10000)))
	var dx:=0.0 if q==at else float(read_height(w,q,base,edits))-h
	var dy:=0.0 if r==at else float(read_height(w,r,base,edits))-h
	return h+(dx*absf(delta.x) if absf(dx)<=MAX_WALK_RISE else 0.0)+(dy*absf(delta.y) if absf(dy)<=MAX_WALK_RISE else 0.0)
static func absolute(w,p:Vector3,state:Dictionary={})->Vector3:
	return p+Vector3(0,0,sample(w,Vector2(p.x,p.y),state))
static func relative(w,p:Vector3,state:Dictionary={})->Vector3:
	return p-Vector3(0,0,sample(w,Vector2(p.x,p.y),state))
## The same vertical and horizontal legs are used for any surface
## crossing. A higher endpoint determines the clearance of the traverse.
static func crossing(w,f:Vector3,t:Vector3,state:Dictionary={},grip:bool=true)->Array:
	if not enabled(w,state) or f.z!=0 or t.z!=0:return []
	var p:=cell(Vector2(f.x,f.y));var q:=cell(Vector2(t.x,t.y))
	if w.distance(p,q)!=1:return []
	var rise:=height(w,q,state)-height(w,p,state)
	if absi(rise)<=MAX_WALK_RISE:return []
	if not grip:
		if rise>0:return []
		return [f,relative(w,Vector3(t.x,t.y,float(height(w,p,state))),state),t]
	var top:=float(maxi(height(w,p,state),height(w,q,state)))+8.0
	return [f,relative(w,Vector3(f.x,f.y,top),state),relative(w,Vector3(t.x,t.y,top),state),t]
static func can_climb(w,a:Dictionary)->bool:
	return w.Profiles.capability(a,"climb") or w.Profiles.get_profile(a).get("parts",[]).has("hand")
## Erosion is paid by actual downhill transfer; the original height map
## is immutable and only changed cells are persisted. The bounded hourly
## commit batches geometry invalidation.
const EROSION_WORK:=256
static func erosion_work(w,p:Vector2i,n:int)->void:
	if n<=0 or height(w,p)<STEP:return
	var k:String=w.key(p)
	var work:Dictionary=w.totals.get("surface_erosion_work",{})
	work[k]=mini(EROSION_WORK,int(work.get(k,0))+n)
	w.totals.surface_erosion_work=work
static func commit_erosion(w)->int:
	var work:Dictionary=w.totals.get("surface_erosion_work",{})
	var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var changed:=0
	for k in work.keys():
		if changed>=2:break
		if int(work[k])<EROSION_WORK:continue
		var p:=Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
		var h:=height(w,p)
		if h<STEP:work.erase(k);continue
		if p.x<3 or p.y<3 or p.x>=w.map_width-3 or p.y>=w.map_height-3:continue
		var r:Dictionary=w.resources.get(w.resource_at(p),{})
		if not r.is_empty() and r.kind!="water":continue
		if w.Caves.near_portal(w,p,2) or w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=1):continue
		if h-STEP==int(base_grid(w)[p.y*w.map_width+p.x]):edits.erase(k)
		else:edits[k]=h-STEP
		work.erase(k);changed+=1
		w.totals.surface_height_edits=edits
		w.totals.surface_sediment=int(w.totals.get("surface_sediment",0))+STEP
		w.event("surface_eroded","",{"cell":w.xy(p),"before":h,"after":h-STEP,"sediment":STEP})
	if changed>0:
		w.totals.surface_height_revision=int(w.totals.get("surface_height_revision",0))+1
		w._rebuild_geometry()
	return changed
## Reuse the canonical height edits and sediment stock. A dry bank deposit
## or shallow underwater bed can be raised by one paid terrain quantum.
## Gross extraction and gross deposition remain auditable even if an
## earlier deposit is subsequently eroded again.
static func build_sandbar(w,r:Dictionary)->bool:
	if not enabled(w) or r.get("kind")!="sediment" or r.stock<STEP:return false
	var bank:Vector2i=w.pos(r.cell)
	var p:=bank
	var wet:=false
	for d:Vector2i in w.DIRS:
		var q:=bank+d
		if not w.water_cells.has(w.key(q)) or w.resource_at(q)!="" or w.Entities.Basins.medium(w,q)=="marine":continue
		if height(w,q)<height(w,p):p=q;wet=true
	if not wet and not w.DIRS.any(func(d):return w.water_cells.has(w.key(bank+d))):return false
	var before:=height(w,p)
	if before+STEP>MAX_HEIGHT or w.Caves.near_portal(w,p,2) or w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=1):return false
	var key:String=w.key(p);var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var after:=before+STEP
	var initial:int=base_grid(w)[p.y*w.map_width+p.x]
	if after==initial:edits.erase(key)
	else:edits[key]=after
	w.totals.surface_height_edits=edits
	r.stock-=STEP;w.Entities.Next.log_flow(w,"sediment","converted",STEP)
	if r.stock==0:r.environment.health=0.0
	w.totals.surface_sediment_raised=int(w.totals.get("surface_sediment_raised",0))+STEP
	w.totals.surface_height_revision=int(w.totals.get("surface_height_revision",0))+1
	w.event("surface_sandbar","",{"resource":r.id,"cell":w.xy(p),"before":before,"after":after,"sediment":STEP,"underwater":wet})
	w._rebuild_geometry()
	return true
static func valid_edits(w,state:Dictionary)->bool:
	var edits:Variant=state.get("surface_height_edits",{})
	var work:Variant=state.get("surface_erosion_work",{})
	if not edits is Dictionary or not work is Dictionary or edits.size()>w.map_width*w.map_height or work.size()>w.map_width*w.map_height:return false
	if not enabled(w,state):return edits.is_empty() and work.is_empty()
	var sediment:=0
	for k in edits:
		if not k is String:return false
		var p:=Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
		if not w.inside(p) or k!=w.key(p) or not w.Combat.integral(edits[k]):return false
		var initial:int=base_grid(w,state)[p.y*w.map_width+p.x]
		if edits[k]<0 or edits[k]>MAX_HEIGHT or edits[k]==initial or int(edits[k])%STEP!=0:return false
		sediment+=initial-int(edits[k])
	for k in work:
		if not k is String:return false
		var p:=Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
		if not w.inside(p) or k!=w.key(p) or not w.Combat.integral(work[k]) or work[k]<=0 or work[k]>EROSION_WORK:return false
	var raised:Variant=state.get("surface_sediment_raised",0)
	if not w.Combat.integral(raised) or raised<0 or raised!=state.get("habitat053_sediment_converted",0):return false
	return sediment==int(state.get("surface_sediment",0))-int(raised)
## One orthographic projection for terrain, resources, bodies and skills.
static func view_turn(w)->int:return posmod(int(w.get_meta("presentation_turn",0)),4)
static func continuous_view(w)->bool:return w.get_meta("presentation_continuous",false)
static func view_yaw(w)->float:return float(w.get_meta("presentation_yaw",float(view_turn(w))*PI/2.0)) if continuous_view(w) else float(view_turn(w))*PI/2.0
static func view_pitch(w)->float:return clampf(float(w.get_meta("presentation_pitch",1.0)),MIN_VIEW_PITCH,1.0) if continuous_view(w) else 1.0
static func foot_offset(w)->float:return 16.0*minf(1.0,view_pitch(w)/0.58)
static func view_anchor(w,anchor:Vector2)->Vector2:return Vector2(anchor.x,anchor.y-16.0+foot_offset(w)) if anchor==Vector2(16,32) else anchor
static func rotate_plane(p:Vector2,turn:int)->Vector2:
	match posmod(turn,4):
		1:return Vector2(-p.y,p.x)
		2:return -p
		3:return Vector2(p.y,-p.x)
	return p
static func view_cell(w,p:Vector2i)->Vector2i:return p if continuous_view(w) else Vector2i(rotate_plane(Vector2(p),view_turn(w)))
static func world_cell(w,p:Vector2i)->Vector2i:return p if continuous_view(w) else Vector2i(rotate_plane(Vector2(p),-view_turn(w)))
static func view_direction(w,p:Vector2i)->Vector2i:return Vector2i(rotate_plane(Vector2(p),view_turn(w)))
static func world_direction(w,p:Vector2i)->Vector2i:return Vector2i(rotate_plane(Vector2(p),-view_turn(w)))
static func tile_direction(w,p:Vector2i)->Vector2i:return p if continuous_view(w) else world_direction(w,p)
static func plane_project(w,p:Vector2)->Vector2:
	if not continuous_view(w):return rotate_plane(p,view_turn(w))
	var q:=p.rotated(view_yaw(w));q.y*=view_pitch(w);return q
static func plane_unproject(w,p:Vector2)->Vector2:
	if not continuous_view(w):return rotate_plane(p,-view_turn(w))
	return Vector2(p.x,p.y/view_pitch(w)).rotated(-view_yaw(w))
static func cave_transform(w)->Transform2D:
	var x:=plane_project(w,Vector2.RIGHT);var y:=plane_project(w,Vector2.DOWN)
	var pivot:=Vector2(16,16)
	return Transform2D(x,y,pivot-x*16.0-y*16.0)
static func cave_project(w,p:Vector2,anchor:Vector2=Vector2(16,32))->Vector2:
	return plane_project(w,p-anchor)+view_anchor(w,anchor)
static func cave_pick(w,p:Vector2)->Vector2i:
	var q:=cave_transform(w).affine_inverse()*p
	return Vector2i(floori(q.x/32.0),floori(q.y/32.0))
static func world_rect(w,r:Rect2i)->Rect2i:
	if not r.has_area():return r
	var a:=world_cell(w,r.position);var b:=world_cell(w,r.end-Vector2i.ONE)
	return Rect2i(a.min(b),a.max(b)-a.min(b)+Vector2i.ONE)
static func view_rect(w,r:Rect2i)->Rect2i:
	if not r.has_area():return r
	var a:=view_cell(w,r.position);var b:=view_cell(w,r.end-Vector2i.ONE)
	return Rect2i(a.min(b),a.max(b)-a.min(b)+Vector2i.ONE)
static func view_facing(w,d:int)->int:
	var steps:Dictionary={2:Vector2i.DOWN,4:Vector2i.LEFT,6:Vector2i.RIGHT,8:Vector2i.UP}
	var q:=view_direction(w,steps.get(d,Vector2i.DOWN))
	for key in steps:
		if steps[key]==q:return key
	return d
static func project(w,p:Vector3,anchor:Vector2=Vector2(16,32),support:float=NAN)->Vector2:
	if is_nan(support):support=display_elevation(sample(w,Vector2(p.x,p.y)))
	return plane_project(w,Vector2(p.x,p.y))+view_anchor(w,anchor)-Vector2(0,p.z+support)
## Air transit interpolates the two actual route supports, not the abrupt
## floor sample beneath its moving body. Ground collision stays unchanged.
static func body_elevation(w,a:Dictionary,p:Vector3,support:float=NAN)->float:
	if is_nan(support):support=display_elevation(sample(w,Vector2(p.x,p.y)))
	var job:Dictionary=a.get("rt_space",{})
	if p.z<=0.0 or job.is_empty() or not (job.get("air",false) or job.get("action","") in ["fly","hover"]):return support+p.z
	var route:Array=job.get("route",[]);var leg:int=int(job.get("leg",1));var prev:=leg+(1 if job.get("returning",false) else -1)
	if leg<0 or leg>=route.size() or prev<0 or prev>=route.size():return support+p.z
	var f:=Vector2(float(route[prev][0]),float(route[prev][1]));var t:=Vector2(float(route[leg][0]),float(route[leg][1]));var d:=t-f
	if d.length_squared()<0.001:return support+p.z
	var k:=clampf((Vector2(p.x,p.y)-f).dot(d)/d.length_squared(),0.0,1.0)
	return lerpf(display_elevation(sample(w,f)),display_elevation(sample(w,t)),k)+p.z
static func project_body(w,a:Dictionary,p:Vector3)->Vector2:
	return plane_project(w,Vector2(p.x,p.y))+view_anchor(w,Vector2(16,32))-Vector2(0,body_elevation(w,a,p))
static func project_delta(w,from:Vector3,to:Vector3,cave:bool=false)->Vector2:
	if cave:return plane_project(w,Vector2(to.x-from.x,to.y-from.y))-Vector2(0,to.z-from.z)
	return project(w,to,Vector2.ZERO)-project(w,from,Vector2.ZERO)
static func project_heading(w,d:Vector3)->Vector2:
	return plane_project(w,Vector2(d.x,d.y))-Vector2(0,d.z)
static func project_cell(w,p:Vector2i,anchor:Vector2=Vector2(16,32))->Vector2:
	return plane_project(w,Vector2(p)*32.0)+view_anchor(w,anchor)-Vector2(0,display_height(w,p))
## Shared corner averages join only physically walkable edges. A cliff
## remains a real discontinuity; diagonal contact never creates a ramp.
static func visual_profile(w,p:Vector2i,base:PackedByteArray=PackedByteArray(),edits:Dictionary={})->PackedFloat32Array:
	var out:=PackedFloat32Array();out.resize(9)
	if base.is_empty():
		if not enabled(w):return out
		base=base_grid(w);edits=w.totals.get("surface_height_edits",{})
	var h:=read_height(w,p,base,edits);out[0]=h
	var dirs:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
	var adjacent:=PackedInt32Array();var diagonal:=PackedInt32Array();var flat:=true
	for i in range(4):
		var a:=read_height(w,p+dirs[i],base,edits);var c:=read_height(w,p+dirs[i]+dirs[posmod(i-1,4)],base,edits)
		adjacent.append(a);diagonal.append(c);flat=flat and a==h and c==h
	if flat:out.fill(float(h));return out
	for i in range(4):
		var a:=adjacent[i];out[2+i*2]=(h+a)*0.5 if absi(h-a)<=MAX_WALK_RISE else h
		var j:=posmod(i-1,4);var b:=adjacent[j];var c:=diagonal[i]
		var values:=[h,a,c,b];var connected:=1
		for pass_i in range(3):
			for k in range(4):
				var n:=(k+1)%4
				if absi(values[k]-values[n])<=MAX_WALK_RISE and (connected&(1<<k|1<<n))!=0:connected|=1<<k|1<<n
		var sum:=0.0;var count:=0
		for k in range(4):
			if (connected&(1<<k))!=0:sum+=values[k];count+=1
		out[1+i*2]=sum/count
	return out
static func face_indices(d:Vector2i)->Array:
	if d==Vector2i.UP:return [1,2,3]
	if d==Vector2i.RIGHT:return [3,4,5]
	if d==Vector2i.DOWN:return [5,6,7]
	return [7,8,1]
static func visual_sample(w,raw:Vector2,cache:Variant=null)->float:
	var p:=cell(raw);var profile:PackedFloat32Array
	if cache is Dictionary:
		if not cache.has(p):cache[p]=visual_profile(w,p)
		profile=cache[p]
	else:profile=visual_profile(w,p)
	var at:=raw-Vector2(p)*32.0
	for i in range(1,9):
		var j:=i%8+1;var a:Vector2=SURFACE_POINTS[i];var b:Vector2=SURFACE_POINTS[j]
		var den:=a.cross(b);var u:=at.cross(b)/den;var v:=a.cross(at)/den
		if u>=-0.0001 and v>=-0.0001 and u+v<=1.0001:return profile[0]*(1.0-u-v)+profile[i]*u+profile[j]*v
	return profile[0]
static func pick(w,point:Vector2)->Vector2i:
	if continuous_view(w):return pick_orbit(w,point)
	var p:=Vector2i(floori(point.x/32.0),floori(point.y/32.0))
	if not enabled(w):return world_cell(w,p)
	# Foreground (largest unprojected Y) wins where two tops overlap.
	for y in range(p.y+ceili(float(MAX_DISPLAY_HEIGHT)/32.0),p.y-1,-1):
		var q:=world_cell(w,Vector2i(p.x,y))
		if w.inside(q) and Rect2(project_cell(w,q,Vector2.ZERO),Vector2(32,32)).has_point(point):return q
	# Exposed south face: select its upper edge, not the buried cell.
	for y in range(p.y+ceili(float(MAX_DISPLAY_HEIGHT)/32.0),p.y-2,-1):
		var q:=world_cell(w,Vector2i(p.x,y))
		if not w.inside(q):continue
		var drop:=maxi(0,display_height(w,q)-display_height(w,q+world_direction(w,Vector2i.DOWN)))
		if drop>0 and Rect2(project_cell(w,q,Vector2(0,32)),Vector2(32,drop)).has_point(point):return q
	return world_cell(w,p)
static func pick_orbit_fast(w,point:Vector2)->Vector2i:
	# Inverse orthographic projection at each real support level, nearest
	# surface first. No visual coordinates are ever used as logical cells.
	var center:=Vector2(16,16)
	for level in range(MAX_HEIGHT, -1, -STEP):
		var plane:=plane_unproject(w,point-center+Vector2(0,display_elevation(level)))
		var p:=Vector2i(roundi(plane.x/32.0),roundi(plane.y/32.0))
		if w.inside(p) and height(w,p)==level:return p
	# Visible cliff faces occupy a projected quad with the exact same four
	# edge points as the renderer. Return the real upper support.
	var seen:Dictionary={}
	for level in range(MAX_HEIGHT,-1,-STEP):
		var plane:=plane_unproject(w,point-center+Vector2(0,display_elevation(level)))
		var p:=Vector2i(roundi(plane.x/32.0),roundi(plane.y/32.0))
		for q in [p,p+Vector2i.LEFT,p+Vector2i.RIGHT,p+Vector2i.UP,p+Vector2i.DOWN]:
			if seen.has(q) or not w.inside(q):continue
			seen[q]=true
			var h:=display_height(w,q)
			for d:Vector2i in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
				if plane_project(w,Vector2(d)).y<=0.0001:continue
				var low:=display_height(w,q+d)
				if low>=h:continue
				var edge:=Vector2(q)*32.0+Vector2(d)*16.0;var t:=Vector2(-d.y,d.x)*16.0
				var a:=plane_project(w,edge-t)+center;var b:=plane_project(w,edge+t)+center
				if Geometry2D.is_point_in_polygon(point,PackedVector2Array([a-Vector2(0,h),b-Vector2(0,h),b-Vector2(0,low),a-Vector2(0,low)])):return q
	var fallback:=plane_unproject(w,point-center)
	return Vector2i(roundi(fallback.x/32.0),roundi(fallback.y/32.0))
static func triangle_height(point:Vector2,a:Vector2,b:Vector2,c:Vector2,h0:float,h1:float,h2:float)->float:
	var v:=b-a;var u:=c-a;var den:=v.cross(u)
	if absf(den)<0.00001:return -1.0
	var q:=point-a;var t:=q.cross(u)/den;var s:=v.cross(q)/den
	if t< -0.0001 or s< -0.0001 or t+s>1.0001:return -1.0
	return h0+(h1-h0)*t+(h2-h0)*s
static func pick_orbit(w,point:Vector2)->Vector2i:
	var center:=Vector2(16,16);var fallback:=plane_unproject(w,point-center)
	var selected:=Vector2i(roundi(fallback.x/32.0),roundi(fallback.y/32.0));var best:=-1.0
	var seen:Dictionary={};var profiles:Dictionary={}
	# Sweep the narrow inverse ray across the whole bounded relief, then
	# intersect the exact surface triangles and the two halves of each wall.
	var ray_step:=maxi(1,mini(8,floori(view_pitch(w)*16.0)))
	for level in range(0,MAX_DISPLAY_HEIGHT+1,ray_step):
		var raw:=plane_unproject(w,point-center+Vector2(0,level));var p:=cell(raw)
		for q in [p,p+Vector2i.LEFT,p+Vector2i.RIGHT,p+Vector2i.UP,p+Vector2i.DOWN]:
			if seen.has(q) or not w.inside(q):continue
			seen[q]=true
			if not profiles.has(q):profiles[q]=visual_profile(w,q)
			var profile:PackedFloat32Array=profiles[q];var vertices:=PackedVector2Array();var lifts:=PackedFloat32Array()
			for i in range(9):
				var z:=display_elevation(profile[i]);lifts.append(z);vertices.append(plane_project(w,Vector2(q)*32.0+SURFACE_POINTS[i])+center-Vector2(0,z))
			for i in range(1,9):
				var j:=i%8+1;var z:=triangle_height(point,vertices[0],vertices[i],vertices[j],lifts[0],lifts[i],lifts[j])
				if z>best:best=z;selected=q
			for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
				if plane_project(w,Vector2(d)).y<=0.0001 or profile[0]-height(w,q+d)<=MAX_WALK_RISE:continue
				if not profiles.has(q+d):profiles[q+d]=visual_profile(w,q+d)
				var low:PackedFloat32Array=profiles[q+d];var edge:=face_indices(d);var other:=face_indices(-d)
				for i in range(2):
					var ia:int=edge[i];var ib:int=edge[i+1];var z0:=display_elevation(low[other[2-i]]);var z1:=display_elevation(low[other[1-i]])
					var a:=vertices[ia];var b:=vertices[ib];var c:=b+Vector2(0,lifts[ib]-z1);var e:=a+Vector2(0,lifts[ia]-z0)
					var z:=maxf(triangle_height(point,a,b,c,lifts[ia],lifts[ib],z1),triangle_height(point,a,c,e,lifts[ia],z1,z0))
					if z>best:best=z;selected=q
	return selected
static func edge_allowed(w,a:Vector2i,b:Vector2i)->bool:
	if not enabled(w) or a==b:return true
	var base:=base_grid(w);var edits:Dictionary=w.totals.get("surface_height_edits",{})
	return absi(read_height(w,a,base,edits)-read_height(w,b,base,edits))<=MAX_WALK_RISE
static func rocky(w,p:Vector2i)->bool:
	return w.totals.get(LANDFORMS,false) and height(w,p)>=40
static func mountain_face(w,p:Vector2i)->bool:
	if not w.totals.get(LANDFORMS,false):return true
	var h:=height(w,p)
	if h<8 or height(w,p+Vector2i.UP)<h+16:return false
	# A portal must have a real continuous mass behind it, not a lone
	# raised cell. Its walking approach remains at the foot of the face.
	for y in range(1,5):
		if height(w,p+Vector2i(0,-y))<h+16:return false
	for x in [-1,1]:
		if height(w,p+Vector2i(x,-2))<h+16:return false
	return edge_allowed(w,p,p+Vector2i.DOWN)
static func slope_speed(w,a:Vector2i,b:Vector2i)->float:
	if not enabled(w):return 1.0
	if a==b:return 1.0
	var base:=base_grid(w);var edits:Dictionary=w.totals.get("surface_height_edits",{})
	var rise:=read_height(w,b,base,edits)-read_height(w,a,base,edits)
	return clampf(1.0-float(rise)/32.0,0.55,1.18)
static func clear_segment(w,f:Vector3,t:Vector3)->bool:
	if not enabled(w):return true
	var start:=cell(Vector2(f.x,f.y));var finish:=cell(Vector2(t.x,t.y))
	if start==finish:return true
	var base:=base_grid(w);var edits:Dictionary=w.totals.get("surface_height_edits",{})
	return clear_segment_grid(w,f,t,base,edits)
# The swept terrain and solid-body checks consume the same query-local
# support grid and (when required) already calculated absolute endpoints.
static func clear_segment_grid(w,f:Vector3,t:Vector3,base:PackedByteArray,edits:Dictionary,af:Vector3=Vector3.INF,at:Vector3=Vector3.INF)->bool:
	if base.is_empty():return true
	var start:=cell(Vector2(f.x,f.y));var finish:=cell(Vector2(t.x,t.y))
	if start==finish:return true
	var count:=maxi(1,ceili(Vector2(t.x-f.x,t.y-f.y).length()/8.0))
	var prev:=start
	var grounded:=is_zero_approx(f.z) and is_zero_approx(t.z)
	if grounded:af=f;at=t
	else:
		if af==Vector3.INF:af=f+Vector3(0,0,sample_grid(w,Vector2(f.x,f.y),base,edits))
		if at==Vector3.INF:at=t+Vector3(0,0,sample_grid(w,Vector2(t.x,t.y),base,edits))
	var last_height:=read_height(w,start,base,edits)
	for i in range(1,count+1):
		var k:=float(i)/float(count);var p:=af.lerp(at,k)
		var q:=cell(Vector2(p.x,p.y))
		if q==prev:continue
		var h:=read_height(w,q,base,edits)
		if grounded:
			if absi(last_height-h)>MAX_WALK_RISE:return false
		elif f.z>=0 and t.z>=0 and p.z+0.001<float(h):return false
		elif f.z<=0 and t.z<=0 and absi(last_height-h)>MAX_WALK_RISE:return false
		prev=q;last_height=h
	return true
static func down(w,p:Vector2i)->Vector2i:
	if not enabled(w):return Vector2i.ZERO
	# A waterfall follows the same hydraulic direction as real water.
	# Terrain-only descent can disagree with a deep pool or frozen outlet.
	if w.totals.get("regional_water_v2",false):
		var basin:Dictionary=w.Entities.Basins.at(w,p)
		if not basin.is_empty() and basin.environment.get("water_medium","")=="fresh":
			return w.Entities.Next.SurfaceFlow.downhill(w,basin,p)
	var best:=height(w,p);var out:=Vector2i.ZERO
	for d:Vector2i in w.DIRS:
		var q:=p+d
		if not w.inside(q) or not w.Entities.liquid_at(w,q):continue
		var h:=height(w,q)
		if h<best:best=h;out=d
	return out
static func waterfall_drop(w,p:Vector2i)->int:
	if not enabled(w) or not w.Entities.liquid_at(w,p):return 0
	var d:=down(w,p)
	return 0 if d==Vector2i.ZERO else maxi(0,height(w,p)-height(w,p+d))
static func relief(w,p:Vector2i)->int:
	if not enabled(w):return 0
	return maxi(0,height(w,p)-height(w,p+Vector2i.DOWN))
static func cliff_direction(w,p:Vector2i)->Vector2i:
	if not enabled(w):return Vector2i.ZERO
	var h:=height(w,p);var drop:=MAX_WALK_RISE
	var best:=Vector2i.ZERO
	for d:Vector2i in [Vector2i.DOWN,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP]:
		if not w.inside(p+d):continue
		var difference:=h-height(w,p+d)
		if difference>drop:drop=difference;best=d
	return best
static func path_allowed(w,path:Array)->bool:
	if not enabled(w):return true
	for i in range(1,path.size()):
		if not edge_allowed(w,path[i-1],path[i]):return false
	return true
