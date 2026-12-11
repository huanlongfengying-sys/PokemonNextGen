extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
var bad:Array=[]
var seen:Dictionary={}
func _initialize()->void:call_deferred("run")
func run()->void:
	var ids:Array=[]
	for y in range(S.Atlas.HEIGHT):
		for x in range(S.Atlas.WIDTH):ids.append(S.Atlas.key(Vector2i(x,y)))
	var requested:=OS.get_cmdline_user_args()
	if not requested.is_empty():ids=ids.filter(func(id):return id in requested)
	for id in ids:
		var plans:Array=[]
		for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var f:=C.border_fraction(id,d)
			if f<0:continue
			var peer:=S.Atlas.neighbor(id,d)
			if not is_equal_approx(f,C.border_fraction(peer,-d)):bad.append([id,peer,"asymmetry"])
			plans.append({"dir":d,"peer":peer,"f":f})
		if plans.is_empty():continue
		var w:=S.model(id);w.setup(int(S.Atlas.tile(id).seed))
		if not w.initialized:bad.append([id,"initialization"]);continue
		if not w.Entities.Basins.valid(w,w.resources,w.water_cells,true):bad.append([id,"topology"])
		if not w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells):bad.append([id,"conservation"])
		for p in plans:
			var q:=C.boundary(w,p.dir,p.f)
			var ok:bool=w.Entities.liquid_at(w,q) and w.Entities.Basins.medium(w,q)=="fresh"
			seen[id+">"+p.peer]=ok
			if not ok:bad.append([id,p.peer,"missing mouth",q,"components",w.Entities.Basins.components(w,w.water_cells).map(func(c):return c.size())])
		print("RIVER_ATLAS_REGION ",id," water=",w.water_cells.size()," plans=",plans.size()," actual=",w.get_meta("fresh_water_outlets",0)," failures=",bad.size())
		w=null
	print("RIVER_ATLAS_RESULT directions=",seen.size()," passed=",seen.values().count(true)," failures=",bad)
	quit(0 if bad.is_empty() else 1)
