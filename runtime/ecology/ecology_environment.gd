extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const Entities=preload("res://runtime/ecology/ecology_entities.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
static func fits_grass(a:Dictionary)->bool:
	var silhouette:=Space.projection_body(a)
	# The actual refuge is a single native 32px grass tile. Keep a small
	# margin for breathing and pose movement; don't shrink the hidden actor.
	return silhouette.x<=28.0 and silhouette.y<=28.0
static func fits_cover(a:Dictionary,r:Dictionary)->bool:
	if r.has("environment"):
		var extent:=Space.projection_body(a); var factor:=Entities.cover(r)
		if r.kind=="litter": return extent.x<=28.0*factor and extent.y<=24.0*factor and Entities.cover_fraction(r,Vector2(extent.x,extent.y))>=0.60
		return r.kind in ["grass","shrub","reed","moss"] and extent.x<=(28.0 if r.kind=="grass" else 46.0)*factor and extent.y<=(28.0 if r.kind=="grass" else 36.0)*factor and Entities.cover_fraction(r,Vector2(extent.x,extent.y))>=0.60
	if r.kind=="grass": return fits_grass(a)
	if r.kind!="shrub": return false
	var body:=Space.projection_body(a)
	return body.x<=46.0 and body.y<=36.0
static func install_bird_cover(w)->void:
	# Individual rooted shrubs plus neighbouring high-grass cells. Each
	# traversable refuge has its own physical occupancy, not a shared fake hide.
	if not w.totals.get("bird_family_installed",false) or w.totals.get("bird_cover_installed",false): return
	var ids:Array=w.resources.keys(); ids.sort()
	for id in ids:
		var tree:Dictionary=w.resources[id]
		if tree.kind!="tree": continue
		for kind in ["shrub","grass","dust"]:
			var key:String=kind+":patch:"+str(id).get_slice(":",1)
			if w.resources.has(key): continue
			var anchor:Vector2i=w.pos(tree.cell)
			if kind=="grass":
				var grass:String="grass:"+str(id).get_slice(":",1)
				if not w.resources.has(grass): continue
				anchor=w.pos(w.resources[grass].cell)
			for d in ([Vector2i(-2,2),Vector2i(2,-2),Vector2i(0,3),Vector2i(-3,0)] if kind=="shrub" else [Vector2i(3,2),Vector2i(-3,2),Vector2i(2,3)] if kind=="dust" else w.DIRS):
				var p:=anchor+Vector2i(d)
				if not w.walkable(p) or w.resource_at(p)!="": continue
				if w.environment_enabled and kind in ["grass","shrub"] and w.Caves.near_portal(w,p,2): continue
				w.add_resource(key,kind,p,1)
				var r:Dictionary=w.resources[key]; r.source=id; r.interactions=0; r.last_interaction=-1
				break
	w.totals.bird_cover_installed=true
static func wind_at(w,p:Vector3)->Vector2:
	# Candidate local airflow derived from the same world seed and ecological
	# clock; no extra timebase or RNG draws. Units are world pixels/second.
	var phase:float=float(w.minute)/360.0+float(posmod(w.rng.seed,97))*0.07+p.x/1024.0
	return Vector2(cos(phase),sin(phase))*lerpf(10.0,28.0,0.5+0.5*sin(phase*0.63+p.y/768.0))*float(Climate.daily(w).wind)
static func sight_clear(w,from:Vector3,to:Vector3)->bool:
	# Ray samples retain the original <=8px physical test. Resolve immutable
	# geometry once per visited cell, not once per sample. No cross-query cache.
	var count:=maxi(1,ceili(from.distance_to(to)/8.0))
	var start:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0))
	var finish:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	var elevated:=Entities.Heightfield.enabled(w)
	var base:=Entities.Heightfield.base_grid(w) if elevated else PackedByteArray()
	var edits:Dictionary=w.totals.get("surface_height_edits",{}) if elevated else {}
	var absolute_from:=from;var absolute_to:=to
	if elevated:
		absolute_from+=Vector3(0,0,Entities.Heightfield.sample_grid(w,Vector2(from.x,from.y),base,edits))
		absolute_to+=Vector3(0,0,Entities.Heightfield.sample_grid(w,Vector2(to.x,to.y),base,edits))
	var previous:=start
	var obstacle:=0
	var trunk:=Vector3.ZERO
	var cover:=Vector2.ZERO
	var crowns:Array=[]
	for i in range(1,count):
		var p:=absolute_from.lerp(absolute_to,float(i)/count)
		var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
		if elevated:
			p.z-=Entities.Heightfield.sample_grid(w,Vector2(p.x,p.y),base,edits)
			if p.z< -0.05:return false
		if cell==start or cell==finish:continue
		if cell!=previous:
			previous=cell
			obstacle=0
			crowns.clear()
			var r:Dictionary=w.resources.get(w.resource_at(cell),{})
			match r.get("kind",""):
				"tree","rock","log","ore","vine":
					if Entities.solid(r):
						trunk=Entities.trunk(r)
						obstacle=1 if r.kind=="tree" else 2
				"shrub","moss","reed","grass":
					if r.has("environment"):
						if r.stock>0:
							cover=Entities.cover_geometry(r)
							obstacle=3
					else:
						cover.y=18.0 if r.kind=="grass" else 38.0
						obstacle=4
			for root:Vector2i in w.crown_roots(cell):
				if root==start or root==finish:continue
				var tree:Dictionary=w.resources.get(w.resource_at(root),{})
				if tree.get("kind")!="tree" or not Entities.solid(tree):continue
				if tree.has("environment") and not tree.environment.get("legacy_geometry",false):
					var h:=Entities.height(tree);var span:=Entities.width(tree)
					crowns.append([Vector3(root.x*32.0,root.y*32.0,h*0.72),span*0.42,span*0.21,h*0.23])
				else:
					var scale:float=[2.0,2.5,3.0][int(str(tree.id).get_slice(":",1))%3]
					crowns.append([Vector3(root.x*32.0,root.y*32.0,46.0*scale),25.0*scale,12.0*scale,17.0*scale])
		match obstacle:
			1:
				if p.z<trunk.z*2 and absf(p.x-cell.x*32.0)<trunk.x+2 and absf(p.y-cell.y*32.0)<trunk.y+2:return false
			2:
				if p.z<trunk.z*2:return false
			3:
				if p.z<cover.y and absf(p.x-cell.x*32.0)<cover.x*0.5:return false
			4:
				if p.z<cover.y:return false
		for crown in crowns:
			var rel:Vector3=p-crown[0]
			if pow(rel.x/crown[1],2)+pow(rel.y/crown[2],2)+pow(rel.z/crown[3],2)<1.0:return false
	return true
## Opaque crown spans measured from the original mature_tree 64px frame.
## Each pair of rows from y=6 to y=25 has an identical opaque interval.
const CROWN_SPANS=[[28,39],[26,41],[24,43],[22,43],[22,45],[14,45],[12,45],[10,49],[8,51],[8,53]]
static func canopy_cover(a:Dictionary,r:Dictionary,slot:int)->float:
	if r.has("environment") and not r.environment.get("legacy_geometry",false):
		return Entities.canopy_cover(r,Space.projection_body(a),slot)
	if slot<0 or slot>=3: return 0.0
	var factor:float=[2.0,2.5,3.0][int(str(r.id).get_slice(":",1))%3]
	var body:=Space.projection_body(a)
	var x:float=[11.0,53.0,32.0][slot]
	var foot:float=8.0 if slot==2 else 25.0
	var rect:=Rect2(x-body.x/(2.0*factor),foot-body.y/factor,body.x/factor,body.y/factor)
	if rect.get_area()<=0.0: return 0.0
	var covered:=0.0
	for i in range(CROWN_SPANS.size()):
		var span:Array=CROWN_SPANS[i]
		var leaf:=Rect2(float(span[0]),float(6+2*i),float(span[1]-span[0]+1),2.0)
		covered+=rect.intersection(leaf).get_area()
	return covered/rect.get_area()
static func fits_canopy(a:Dictionary,r:Dictionary,slot:int)->bool:
	return r.kind=="tree" and canopy_cover(a,r,slot)>=0.60
static func leaf_mass(r:Dictionary)->float:
	return [0.05,0.10,0.15][posmod(int(str(r.id).get_slice(":",1)),3)]
static func can_handle(w,a:Dictionary,r:Dictionary,leverage:float=1.0)->bool:
	return not w.size_variation_enabled or (r.kind=="leaf" and w.Profiles.Size.carry_capacity(w,a)*leverage>=leaf_mass(r))
## Fixed environmental objects: one leaf fall site and one grass refuge per
## eligible tree. Added once, including old-save migration, without reseeding.
static func install(w)->void:
	var ids:Array=w.resources.keys(); ids.sort()
	for id in ids:
		var tree:Dictionary=w.resources[id]
		if tree.kind!="tree": continue
		for kind in ["grass","leaf"]:
			if kind=="grass" and w.totals.get("world_geography_v3",false):continue
			var object_id:String=kind+":"+str(id).get_slice(":",1)
			if w.resources.has(object_id): continue
			for d in [Vector2i(2,1),Vector2i(-2,1),Vector2i(1,-2),Vector2i(-1,-2),Vector2i(3,0)]:
				var p:Vector2i=w.pos(tree.cell)+d
				if not w.walkable(p) or w.resource_at(p)!="": continue
				if w.environment_enabled and kind=="grass" and w.Caves.near_portal(w,p,2): continue
				if kind=="grass" and Entities.Heightfield.rocky(w,p):continue
				w.add_resource(object_id,kind,p,1)
				var r:Dictionary=w.resources[object_id]; r.source=id; r.interactions=0; r.last_interaction=-1
				if kind=="leaf": r.stock=0
				break
static func hourly(w)->void:
	var ids:Array=w.resources.keys(); ids.sort()
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind!="leaf" or not w.resources.has(r.source): continue
		if str(r.get("carrier",""))!="": continue
		# A spare leaf grows from a full canopy's surplus production, not from
		# the existing edible stock. Trace the separate surplus and decay flows.
		if r.stock>0 and w.minute-int(r.get("fallen_at",0))>=1440:
			r.stock=0; w.totals.leaf_litter_decay=int(w.totals.leaf_litter_decay)+1
		if r.stock==0 and w.resources[r.source].stock==w.resources[r.source].capacity:
			# A moved leaf's replacement grows at its original fall site,
			# never at the arbitrary place an animal carried the old leaf.
			if r.has("home_cell"):
				var home:Vector2i=w.pos(r.home_cell)
				if not w.walkable(home) or w.resource_at(home) not in ["",r.id]: continue
				relocate(w,r,home)
			r.stock=1; r.fallen_at=w.minute; w.totals.leaf_litter_growth=int(w.totals.leaf_litter_growth)+1
static func interact(w,a:Dictionary,s:Dictionary)->bool:
	if not w.resources.has(s.resource): return false
	var r:Dictionary=w.resources[s.resource]
	if s.mode=="play_leaf" and (r.kind!="leaf" or r.stock<=0 or str(r.get("carrier",""))!="" or w.distance(w.pos(a.cell),w.pos(r.cell))>1): return false
	if s.mode=="hide" and (r.kind!="grass" or r.stock<=0 or w.pos(a.cell)!=w.pos(r.cell) or not fits_cover(a,r)): return false
	if s.mode=="hide" and w.Defense.claimed(w,r.id,a.uid): return false
	if s.mode in ["play_water","bathe"] and (r.kind!="water" or r.stock<=0 or w.pos(a.cell) not in w.banks): return false
	r.interactions=int(r.get("interactions",0))+1; r.last_interaction=w.minute
	if s.mode=="bathe": a.cleanliness=minf(100,float(a.cleanliness)+8.0)
	return true

static func relocate(w,r:Dictionary,p:Vector2i)->void:
	if not r.has("home_cell"): r.home_cell=r.cell.duplicate()
	var old:Vector2i=w.pos(r.cell)
	r.cell=w.xy(p)
	w.reindex_leaf_at(old)
	w.reindex_leaf_at(p)
static func pick(w,a:Dictionary,r:Dictionary)->bool:
	if r.kind!="leaf" or r.stock!=1 or str(r.get("carrier",""))!="" or w.distance(w.pos(a.cell),w.pos(r.cell))>1: return false
	if not can_handle(w,a,r): return false
	if not w.walkable(w.pos(a.cell)): return false
	r.carrier=a.uid; relocate(w,r,w.pos(a.cell))
	r.last_interaction=w.minute; r.interactions=int(r.get("interactions",0))+1
	w.event("leaf_picked",a.uid,{"resource":r.id})
	return true
static func follow(w,a:Dictionary,r:Dictionary)->void:
	if r.get("carrier","")==a.uid: relocate(w,r,w.pos(a.cell))
static func drop(w,r:Dictionary,p:Vector2i)->void:
	if str(r.get("carrier",""))=="": return
	var uid:String=r.carrier; r.carrier=""
	# Loose debris may rest atop grass or flowers, never replace the
	# authoritative solid tree index or teleport back to its source.
	var at:=p
	if not w.walkable(at): at=w.pos(r.cell)
	for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var q:Vector2i=at+Vector2i(d)
		if w.walkable(q) and w.resource_at(q) in ["",r.id]:
			at=q; break
	relocate(w,r,at); r.last_interaction=w.minute
	w.event("leaf_dropped",uid,{"resource":r.id,"cell":r.cell.duplicate()})
static func pass_leaf(w,a:Dictionary,b:Dictionary,r:Dictionary)->bool:
	if r.get("carrier","")!=a.uid or w.distance(w.pos(a.cell),w.pos(b.cell))!=1 or not b.alive or not w.walkable(w.pos(b.cell)): return false
	if not can_handle(w,b,r): return false
	r.carrier=b.uid; relocate(w,r,w.pos(b.cell)); r.last_interaction=w.minute; r.interactions=int(r.get("interactions",0))+1
	var serial:int=int(w.totals.get("leaf_transfer_serial",0))+1; w.totals.leaf_transfer_serial=serial
	w.event("leaf_passed",a.uid,{"resource":r.id,"to":b.uid,"serial":serial,"from_cell":a.cell.duplicate(),"to_cell":b.cell.duplicate()})
	return true
static func shift(w,a:Dictionary,r:Dictionary,tiles:int)->bool:
	if r.stock!=1 or str(r.get("carrier",""))!="" or w.distance(w.pos(a.cell),w.pos(r.cell))>1: return false
	if not can_handle(w,a,r,2.0 if tiles==1 else 0.85): return false
	var origin:Vector2i=w.pos(r.cell)
	var facing:Vector2i={2:Vector2i.DOWN,4:Vector2i.LEFT,6:Vector2i.RIGHT,8:Vector2i.UP}.get(int(a.direction),Vector2i.DOWN)
	var away:Vector2i=origin-w.pos(a.cell)
	if away==Vector2i.ZERO: away=facing
	var directions:Array=[away]
	for d in w.DIRS:
		if d not in directions: directions.append(d)
	for d in directions:
		var ok:=true
		for i in range(1,tiles+1):
			var p:Vector2i=origin+Vector2i(d)*i
			if not w.walkable(p) or w.resource_at(p)!="" or p==w.pos(a.cell): ok=false; break
		if not ok: continue
		var dest:=origin+Vector2i(d)*tiles
		relocate(w,r,dest); r.last_interaction=w.minute; r.interactions=int(r.get("interactions",0))+1
		r.last_move={"from":w.xy(origin),"to":w.xy(dest),"minute":w.minute,"toss":tiles>1}
		a.direction=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
		w.event("leaf_moved",a.uid,{"resource":r.id,"from":w.xy(origin),"to":w.xy(dest)})
		return true
	return false
