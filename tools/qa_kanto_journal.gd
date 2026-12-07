extends SceneTree
## Uses a new isolated journal under .codex-maker; never reads player saves.
func _initialize()->void: call_deferred("run")
func run()->void:
	var path:="res://.codex-maker/kanto_stage_a_journal_%d.json"%Time.get_ticks_msec()
	var first=load("res://runtime/ecology/kanto_test_lab.tscn").instantiate()
	first.save_path=path; first.simulation_enabled=false; first.player_cell=Vector2i(72,58)
	root.add_child(first); await process_frame
	if not first.world.initialized or not first.render_ready or first.save_queue==null:
		print("FAIL isolated entry"); quit(1); return
	first.commit()
	if not first.save_queue.drain():
		print("FAIL journal commit"); quit(1); return
	var before:Dictionary=first.world.snapshot()
	first.queue_free(); await process_frame
	var second=load("res://runtime/ecology/kanto_test_lab.tscn").instantiate()
	second.save_path=path; second.simulation_enabled=false
	root.add_child(second); await process_frame
	var added:Array=[]
	for id in second.world.resources:
		if not before.resources.has(id): added.append(id)
	var water_diff:=0
	for k in before.water_cells:
		if not second.world.water_cells.has(k) or second.world.pos(second.world.water_cells[k])!=second.world.pos(before.water_cells[k]): water_diff+=1
	var resource_diff:=0
	for id in before.resources:
		if not second.world.resources.has(id): resource_diff+=1; continue
		var original:Dictionary=before.resources[id]
		var restored:Dictionary=second.world.resources[id]
		if original.kind!=restored.kind or second.world.pos(original.cell)!=second.world.pos(restored.cell) or int(original.stock)!=int(restored.stock) or int(original.capacity)!=int(restored.capacity): resource_diff+=1
	var ok:bool=second.render_ready and second.world.initialized and second.save_path==path and added.is_empty() and resource_diff==0 and water_diff==0 and second.world.water_cells.size()==before.water_cells.size() and second.world.animals.is_empty() and second.player_cell==Vector2i(72,58) and second.save_store.revision>=1
	var sample_key:String=str(before.water_cells.keys()[0])
	print("KANTO_JOURNAL ",JSON.stringify({"pass":ok,"path":path,"added_resources":added,"resource_diff":resource_diff,"water_diff":water_diff,"water_sample_before":before.water_cells[sample_key],"water_sample_after":second.world.water_cells.get(sample_key),"first_water_count":before.water_cells.size(),"second_water_count":second.world.water_cells.size(),"first_resource_count":before.resources.size(),"player_cell":second.world.xy(second.player_cell),"resource_count":second.world.resources.size(),"actor_count":second.world.animals.size(),"revision":second.save_store.revision}))
	if second.save_queue!=null: second.save_queue.drain()
	quit(0 if ok else 1)
