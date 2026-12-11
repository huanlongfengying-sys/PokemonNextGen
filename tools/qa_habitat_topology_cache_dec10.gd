extends "res://tools/qa_habitat_owner_dec09.gd"
func run():
	var w:=S.create_at_epoch("7,5",360*96)
	if w==null:quit(2);return
	config(w,true);Owner.admit(w)
	var s:=Owner.ledger_state(w)
	var cold:=Owner.Macro.index(s,false)
	var idx:=Owner.event_index(w,s)
	ck(not cold.water.is_empty() and cold.water==idx.water and cold.basin_sectors==idx.basin_sectors and cold.pools==idx.pools,"cached topology equals full reconstruction")
	var banks:=Owner.Macro.shore_index(s,idx)
	ck(banks==Owner.Macro.shore_index(s,cold),"exact shoreline geometry and order")
	var next:=Owner.event_index(w,s)
	ck(is_same(idx.water_layout,next.water_layout) and is_same(banks,Owner.Macro.shore_index(s,next)),"reuse geometry across distinct habitat events")
	var stamp:=Time.get_ticks_usec()
	for i in range(24):
		var fresh:=Owner.Macro.index(s,false)
		Owner.Macro.shore_index(s,fresh)
	var uncached_ms:float=(Time.get_ticks_usec()-stamp)/1000.0
	stamp=Time.get_ticks_usec()
	for i in range(24):
		var warm:=Owner.event_index(w,s)
		Owner.Macro.shore_index(s,warm)
	var cached_ms:float=(Time.get_ticks_usec()-stamp)/1000.0
	print("TOPOLOGY_COST ",JSON.stringify({"repetitions":24,"uncached_ms":uncached_ms,"cached_ms":cached_ms,"water_cells":idx.water.size()}))
	w.Entities.Basins.rebuild(w)
	var rebuilt:=Owner.event_index(w,s)
	ck(not is_same(rebuilt.water_layout,next.water_layout) and rebuilt.water==cold.water,"actual basin rebuild invalidates cache even at same cell count")
	var owner:String=rebuilt.water.values()[0]
	var stock:int=w.resources[owner].stock
	w.resources[owner].stock=stock-1
	ck(Owner.event_index(w,s).water==rebuilt.water and s.resources[owner].stock==stock-1,"stocks remain live and are not cached")
	w.resources[owner].stock=stock
	w=null
	await super.run()
