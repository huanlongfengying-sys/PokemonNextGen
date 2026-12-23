extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func _initialize()->void:call_deferred("run")
func probe(script:GDScript,id:String,state:Dictionary,known:Dictionary)->bool:
	var w=script.new()
	w.configure_kanto_test_profile(true)
	w.set_meta("region_id",id);w.set_meta("regional_migration_enabled",true);w.set_meta("regional_known_ids",known)
	w.formal_predation_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true
	w.bird_family_enabled=true;w.caves_enabled=true;w.environment_enabled=true;w.rodent_family_enabled=true
	var size:=S.Atlas.dimensions(id);w.map_width=size.x;w.map_height=size.y
	if id!=S.Atlas.ANCHOR:w.set_meta("regional_climate",S.Atlas.tile(id,S.Atlas.SEED,state.totals.get(S.Atlas.GEOGRAPHY,false)))
	print("PROBE_REGION ",id)
	return w.restore(state)
func run()->void:
	var input:String=OS.get_cmdline_user_args()[0]
	var cp:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(input))
	var f:Dictionary=cp.failure
	var s:=S.restore_native(f.from,cp.source,cp.known);var d:=S.restore_native(f.to,cp.destination,cp.known)
	if s==null or d==null:print("PREIMAGE_BAD");quit(2);return
	var a:Dictionary=s.animals[f.uid];var delta:=T.M.delta(f.from,f.to)
	var along:float=float(a.cell[1])/maxf(1.0,s.map_height-1) if delta.x!=0 else float(a.cell[0])/maxf(1.0,s.map_width-1)
	var medium:String=s.Entities.Basins.medium(s,s.pos(a.cell)) if s.Profiles.aquatic_resident(a) else "marine"
	var at:=T.M.arrival(d,a,delta,along,medium)
	print("ACTOR ",a.species_id," ",a.uid," ",a.cell," -> ",at," ",a.keys())
	if at.x<0:quit(2);return
	s.Tribes.leave(s,a.uid,"regional_migration")
	T.transfer_actor(s,d,a.uid,f.from,f.to,"wild",at)
	s.motion_grid.clear();d.motion_grid.clear()
	var source:=FileAccess.get_file_as_string("res://runtime/ecology/caterpie_world.gd").split("\n")
	var in_restore:=false
	for i in range(source.size()):
		if source[i].begins_with("func "):in_restore=source[i].begins_with("func restore(")
		if in_restore:source[i]=source[i].replace("return false","return _qa_restore_reject("+str(i+1)+")")
	var script:=GDScript.new()
	script.source_code="\n".join(source)+"\nfunc _qa_restore_reject(line:int)->bool:\n\tprint(\"RESTORE_REJECT_LINE \",line)\n\treturn false\n"
	if script.reload()!=OK:quit(2);return
	var good_s:=probe(script,f.from,s.snapshot(),cp.known)
	var good_d:=probe(script,f.to,d.snapshot(),cp.known)
	print("TRANSFER_PROBE ",good_s," ",good_d)
	quit(0 if good_s and good_d else 1)
