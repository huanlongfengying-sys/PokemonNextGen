extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var store:=Store.new(Store.FORMAL_PATH)
	var rows:=store.candidates()
	if rows.is_empty():print("RIVER_LIVE no saved journal");quit(1);return
	for row in rows:
		var s:Dictionary=row.state.ecology
		var w:=S.model(S.Atlas.ANCHOR)
		w.water_cells=s.water_cells
		var groups:=C.Basins.components(w,w.water_cells)
		var sizes:Array=groups.map(func(c):return c.size());sizes.sort();sizes.reverse()
		var mouths:Array=[]
		for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var f:=C.border_fraction(S.Atlas.ANCHOR,d)
			if f<0:continue
			var p:=C.boundary(w,d,f)
			mouths.append({"cell":str(p),"wet":w.water_cells.has(w.key(p))})
		print("RIVER_LIVE ",JSON.stringify({"revision":row.revision,"minute":s.minute,"water":w.water_cells.size(),"components":sizes.size(),"largest":sizes.slice(0,8),"mouths":mouths,"state_keys":row.state.keys()}))
	quit(0)
