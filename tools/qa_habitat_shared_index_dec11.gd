extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func _initialize():call_deferred("run")
func run():
	var bad:=0;var old_us:=0;var new_us:=0;var tested:=0
	for id in ["7,5","4,3","3,2"]:
		var w:=S.create_at_epoch(id,360*96)
		if w==null:quit(2);return
		var s:=O.ledger_state(w)
		var old:=O.Macro.Ledger.new(s,id)
		var fresh:=O.Macro.Ledger.new(s,id,w)
		var same:bool=old.cells==fresh.cells and old.resource_kind_index==fresh.resource_kind_index
		var shared:bool=is_same(fresh.cells,w.cell_index) and is_same(fresh.resource_kind_index,w.resource_kind_index)
		bad+=int(not same or not shared)
		for p in old.cells:
			if old.resource_at(p)!=fresh.resource_at(p):bad+=1
		var baseline:Dictionary=w.snapshot()
		for i in range(16):
			var t:=Time.get_ticks_usec()
			var detached:=O.Macro.Ledger.new(s,id)
			old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			var borrowed:=O.Macro.Ledger.new(s,id,w)
			new_us+=Time.get_ticks_usec()-t
			if detached.cells!=borrowed.cells:bad+=1
		if baseline!=w.snapshot():bad+=1
		var p:=Vector2i(-1,-1)
		for y in range(2,w.map_height-2):
			for x in range(2,w.map_width-2):
				var q:=Vector2i(x,y)
				if w.walkable(q) and w.resource_at(q)=="":p=q;break
			if p.x>=0:break
		if p.x<0:bad+=1;continue
		var epoch:int=w.native_ground_static_epoch
		fresh.add_resource("qa_shared_index", "rock",p,1)
		if w.resource_at(p)!="qa_shared_index" or fresh.resource_at(p)!="qa_shared_index" or not "qa_shared_index" in w.resource_kind_index.get("rock",[]) or w.native_ground_static_epoch<=epoch:bad+=1
		w.resources.erase("qa_shared_index")
		fresh._rebuild_geometry()
		if w.resource_at(p)!="" or fresh.resource_at(p)!="" or "qa_shared_index" in w.resource_kind_index.get("rock",[]):bad+=1
		tested+=1
		print("INDEX_REGION ",id," shared=",shared," exact=",same," resources=",w.resources.size())
	print("HABITAT_SHARED_INDEX ",JSON.stringify({"regions":tested,"mismatch":bad,"old_us":old_us,"new_us":new_us}))
	quit(0 if tested==3 and bad==0 else 1)
