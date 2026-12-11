extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const R=preload("res://runtime/ecology/ecology_river_migration.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var rows:=Store.new(Store.FORMAL_PATH).candidates();var s:Dictionary=rows[0].state;var known:=S.known_ids(s.ecology,s.regional_world.dormant)
	for id in ["2,0","2,1","5,2","6,1"]:
		var w:=S.restore_native(id,S.decode(s.regional_world.dormant[id]),known);var water:Dictionary=w.water_cells;var mask:=R.protection(w,Vector2i(-100,-100));var grid:=R.grid_for(w,water,mask,0);var nodes:=R.centers(w,water)
		print("REMAINDER ",id," area=",water.size()," protected=",water.values().filter(func(p):return mask.has(w.pos(p))).size()," groups=",nodes.map(func(n):return [n.p,n.cells.size()]))
		for d in w.DIRS:
			var f:=C.border_fraction(id,d);if f<0:continue
			var goal:=C.boundary(w,d,f);if water.has(w.key(goal)):continue
			for n in nodes:
				var a:=R.nearest_open(w,water,n.cells,goal,grid);var path:Array=grid.get_id_path(a,goal) if a.x>=0 and not grid.is_point_solid(goal) else []
				var count:=0
				for p in path:count+=int(not water.has(w.key(Vector2i(p))))
				print("MOUTH ",goal," solid=",grid.is_point_solid(goal)," start=",a," path=",path.size()," dry=",count)
		if nodes.size()==2:
			var a:=R.nearest_open(w,water,nodes[0].cells,nodes[1].p,grid);var b:=R.nearest_open(w,water,nodes[1].cells,a,grid);var path:=grid.get_id_path(a,b);var count:=0
			for p in path:count+=int(not water.has(w.key(p)))
			print("JOIN ",a," -> ",b," path=",path.size()," dry=",count)
	quit(0)
