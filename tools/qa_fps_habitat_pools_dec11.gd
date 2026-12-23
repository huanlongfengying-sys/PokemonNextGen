extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func _initialize():call_deferred("run")
func run():
	var bad:=0;var old_us:=0;var new_us:=0;var samples:=0;var retained:=0
	for id in ["7,5","4,3","3,2"]:
		var w:=S.create_at_epoch(id,360*96)
		if w==null:quit(2);return
		w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(w)
		var s:=O.ledger_state(w);var before:Dictionary=w.snapshot()
		var old:=O.Macro.index(s,false)
		for i in range(32):
			w.set_meta("habitat_shared_pools",false)
			var t:=Time.get_ticks_usec();var a:=O.event_index(w,s);old_us+=Time.get_ticks_usec()-t
			w.set_meta("habitat_shared_pools",true)
			t=Time.get_ticks_usec();var b:=O.event_index(w,s);new_us+=Time.get_ticks_usec()-t
			if a!=b or b.pools!=old.pools:bad+=1
			samples+=1
		if w.snapshot()!=before:bad+=1
		# Exact topology-preserving geometry refresh: compare the old full
		# pool enumeration, and require the cached object itself to survive.
		var refresh_target:Dictionary={}
		for r in w.resources.values():
			var p:Vector2i=w.pos(r.cell)
			if r.kind in ["tree","grass","shrub","flower","rock"] and w.resource_at(p)==r.id and not w.water_cells.has(w.key(p)):
				refresh_target=r;break
		if refresh_target.is_empty():bad+=1
		else:
			var prior:Dictionary=w.get_meta("habitat_pool_index",{})
			var epoch:int=w.presentation_topology_revision
			var count:int=w.resource_cell_refreshes
			for i in range(8):
				w.refresh_resource_geometry(refresh_target)
				var indexed:=O.event_index(w,s)
				if indexed.pools!=O.Macro.index(s,false).pools or not is_same(prior,w.get_meta("habitat_pool_index",{})) or w.presentation_topology_revision!=epoch:bad+=1
				else:retained+=1
			if w.resource_cell_refreshes!=count+8:bad+=1
		var at:=Vector2i(-1,-1)
		for y in range(3,w.map_height-3):
			for x in range(3,w.map_width-3):
				var q:=Vector2i(x,y)
				if w.walkable(q) and w.resource_at(q)=="":at=q;break
			if at.x>=0:break
		if at.x<0:bad+=1;continue
		w.add_resource("qa_pool", "grass",at,4)
		var added:=O.event_index(w,s)
		if added.pools!=O.Macro.index(s,false).pools or not "qa_pool" in added.pools.get(O.Macro.key(O.Macro.sector(at))+":",[]):bad+=1
		w.resources.erase("qa_pool");w._rebuild_geometry()
		if O.event_index(w,s).pools!=old.pools:bad+=1
	print("HABITAT_POOLS_RESULT ",JSON.stringify({"samples":samples,"retained_refreshes":retained,"bad":bad,"old_us":old_us,"new_us":new_us}))
	quit(0 if samples==96 and retained==24 and bad==0 else 1)

