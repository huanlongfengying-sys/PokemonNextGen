extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_river_flow.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("RIVER_FLOW ","PASS " if ok else "FAIL ",label)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	if w==null or not w.initialized:ck(false,"formal world initialization");quit(1);return
	var n:=0;var legal:=true;var still:=0;var site:=Vector2i(-1,-1);var sample:Dictionary={}
	for r in w.Entities.Basins.rows(w):
		var field:=F.build(w,r)
		if field.is_empty():still+=1
		for p in field:
			var d:Vector2i=field[p];n+=1
			if w.inside(p+d):
				legal=legal and w.water_cells.has(w.key(p+d)) and w.Entities.Basins.id_at(w,p+d)==r.id
				if site.x<0 and w.Entities.water_depth(w,p)>=2:site=p;sample=r
			else:
				var peer:String=S.Atlas.neighbor(S.Atlas.ANCHOR,d)
				legal=legal and peer!="" and float(S.Atlas.tile(peer).elevation)<float(S.Atlas.tile(S.Atlas.ANCHOR).elevation)
	ck(n>0 and legal,"actual connected downhill drainage never crosses dry terrain")
	ck(still>0,"closed basins have no artificial directional flow")
	ck(site.x>=0,"real river segment exists")
	if site.x>=0:
		var velocity:Vector2=w.Entities.water_current(w,site)
		ck(velocity.length()>0,"native movement reads nonzero river current")
		var old:int=sample.stock;sample.stock=0
		ck(w.Entities.water_current(w,site)==Vector2.ZERO,"empty basin cannot produce current")
		sample.stock=old
		var copy=S.restore_native(S.Atlas.ANCHOR,JSON.parse_string(JSON.stringify(w.snapshot())))
		ck(copy!=null and copy.Entities.water_current(copy,site).is_equal_approx(velocity),"native restore reconstructs same derived flow")
		ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"current does not create or consume water stock")
	print("RIVER_FLOW_RESULT ",checks," failed=",failures," flowing_cells=",n," still_basins=",still)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
