extends SceneTree
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const Region=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Gen=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var ids:Dictionary={}
	var wanted:=["rainforest","grassland","ocean","desert","wetland","taiga","snow","volcanic","savanna","tundra","forest","highland","lowland","coast"]
	# Search by actual deterministic climate classification, never force
	# a biome fixture or fake its environmental variables.
	for radius in range(1,90):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var id:=Atlas.key(Vector2i(x,y))
				var spec:=Atlas.tile(id)
				if not ids.has(spec.biome) and (spec.biome!="ocean" or spec.marine_fraction==1.0):ids[spec.biome]=id
		if wanted.all(func(k):return ids.has(k)):break
	print("BIOMES ",ids)
	check(wanted.all(func(k):return ids.has(k)),"all fourteen geography classifications occur naturally")
	var f:=Atlas.fields()
	for id in ids.values():
		var peer:=Atlas.neighbor(id,Vector2i.RIGHT)
		var s:=Atlas.dimensions(id);var t:=Atlas.dimensions(peer)
		for y in [0,36,72,143]:
			var a:=Atlas.world_point(id,Vector2i(s.x-1,y),s)
			var b:=Atlas.world_point(peer,Vector2i(0,y),t)
			if s==t:check(a.is_equal_approx(b) and is_equal_approx(Atlas.continent(a,f),Atlas.continent(b,f)),"shared geographic border "+id+" "+str(y))
	var rows:Dictionary={}
	for kind in wanted:
		if not ids.has(kind):continue
		var filter:=OS.get_cmdline_user_args()
		if not filter.is_empty() and kind not in filter:continue
		var id:String=ids[kind]
		var spec:=Atlas.tile(id)
		var start:=Time.get_ticks_msec()
		var w=Region.model(id);w.setup(int(spec.seed))
		check(w.initialized and w.totals.get(Atlas.GEOGRAPHY,false),"native map generation "+kind+" "+id)
		if not w.initialized:continue
		var stats:=Gen.report(w);var heights:=H.grid(w)
		var max_height:=0
		for v in heights:max_height=maxi(max_height,v)
		var marine:int=stats.water_media.get("marine",0)
		var fresh:int=stats.water_media.get("fresh",0)
		var trees:int=stats.counts.get("tree",0)
		var grass:int=stats.counts.get("grass",0)
		var aquatic:int=stats.counts.get("aquatic",0)
		var rain_days:=0
		for day in range(120):
			if w.Entities.Climate.day_data(spec,int(spec.seed),day).rain>0:rain_days+=1
		rows[kind]={"id":id,"trees":trees,"grass":grass,"marine":marine,"fresh":fresh,"aquatic":aquatic,"max_height":max_height,"rain_days":rain_days,"temperature":spec.temperature,"caves":w.caves.size(),"ms":Time.get_ticks_msec()-start}
		print("REGION ",kind," ",rows[kind])
		check(w.Entities.Basins.valid(w,w.resources,w.water_cells,true) and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"native water ownership "+kind)
		check(w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil) and w.Entities.Next.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"native resource ownership "+kind)
		if kind=="ocean":check(marine==stats.area and trees==0 and grass==0 and aquatic>0,"pure ocean, no fake mainland, genuine marine stock")
		if kind in ["rainforest","grassland","ocean","desert","snow","volcanic","coast"]:
			w.next_uid=Atlas.initial_uid(id)
			var seeded:bool=Gen.founders(w,spec)
			check(seeded,"native founder population "+kind+" "+str(w.animals.size()))
			if seeded:
				var snap:Dictionary=w.snapshot()
				w=null
				var restored=Region.restore_native(id,snap)
				check(restored!=null,"canonical snapshot restores "+kind)
				if restored!=null:check(H.grid(restored)==heights and restored.water_cells==snap.water_cells,"deterministic restored terrain "+kind)
		w=null
		await process_frame
	if rows.has("rainforest") and rows.has("grassland") and rows.has("desert"):
		check(rows.rainforest.trees>rows.grassland.trees*2 and rows.grassland.grass>rows.rainforest.grass*2,"rainforest canopy vs open grassland")
		check(rows.rainforest.rain_days>rows.desert.rain_days*2,"climate drives genuinely different rain")
	var coast_id:String=ids.coast
	var direction:=Vector2i.LEFT
	var wet_edge:=0
	for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var size:=Atlas.dimensions(coast_id);var wet:=0
		for i in range(size.y if d.x!=0 else size.x):
			var p:=Vector2i(0 if d.x<0 else size.x-1,i) if d.x!=0 else Vector2i(i,0 if d.y<0 else size.y-1)
			wet+=int(Atlas.continent(Atlas.world_point(coast_id,p,size),f)<Atlas.SEA_LEVEL)
		if wet>wet_edge:wet_edge=wet;direction=d
	var neighbor_id:=Atlas.neighbor(coast_id,direction)
	var left=Region.model(neighbor_id);left.setup(int(Atlas.tile(neighbor_id).seed))
	var right=Region.model(coast_id);right.setup(int(Atlas.tile(coast_id).seed))
	var same:bool=left.initialized and right.initialized;var marine_count:=0
	for i in range(right.map_height if direction.x!=0 else right.map_width):
		var a:=Vector2i(left.map_width-1 if direction.x<0 else 0,i) if direction.x!=0 else Vector2i(i,left.map_height-1 if direction.y<0 else 0)
		var b:=Vector2i(0 if direction.x<0 else right.map_width-1,i) if direction.x!=0 else Vector2i(i,0 if direction.y<0 else right.map_height-1)
		var am:bool=left.water_cells.has(left.key(a)) and left.Entities.Basins.medium(left,a)=="marine"
		var bm:bool=right.water_cells.has(right.key(b)) and right.Entities.Basins.medium(right,b)=="marine"
		marine_count+=int(am and bm)
		same=same and am==bm and H.height(left,a)==H.height(right,b)
	check(same and marine_count>0,"actual generated coastline seam, shared marine cells "+str(marine_count))
	left=null;right=null
	var legacy_id:="7,5";var legacy_spec:=Atlas.tile(legacy_id,Atlas.SEED,false)
	var old=Region.model(legacy_id,false);old.setup(int(legacy_spec.seed));old.next_uid=Atlas.initial_uid(legacy_id)
	var seeded:bool=old.initialized and Gen.founders(old,legacy_spec)
	check(seeded and not old.totals.get(Atlas.GEOGRAPHY,false),"legacy map still initializes")
	if seeded:
		var snap:Dictionary=old.snapshot();var heights:=H.grid(old);old=null
		var restored=Region.restore_native(legacy_id,snap)
		check(restored!=null and H.grid(restored)==heights and restored.water_cells==snap.water_cells,"legacy map restores without rewriting terrain")
	print("GEOGRAPHY_RESULT ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
