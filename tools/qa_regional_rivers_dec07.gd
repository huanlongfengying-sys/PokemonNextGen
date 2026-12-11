extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
const R=preload("res://runtime/ecology/ecology_river_migration.gd")
func _initialize()->void:call_deferred("run")
func audit(w,s:Dictionary,id:String)->Dictionary:
	var fresh:=0;var sea:=0;var water:=0;var capacity:=0;var growth:=0;var salt_cells:Dictionary={};var fresh_cells:Dictionary={}
	for r in s.resources.values():
		if r.kind!="water":continue
		water+=int(r.stock)
		capacity+=int(r.capacity)
		growth+=w.Entities.growth_rate(w,r)
		if r.environment.water_medium=="marine":
			sea+=1
			for k in r.environment.basin_cells:salt_cells[k]=true
		else:
			fresh+=1
			for k in r.environment.basin_cells:fresh_cells[k]=true
	var mouths:=0;var planned:=0;var throats:=0
	for d in w.DIRS:
		var f:=C.border_fraction(id,d)
		if f<0:continue
		planned+=1;mouths+=int(fresh_cells.has(w.key(C.boundary(w,d,f))));throats+=int(R.throat_open(w,fresh_cells,d,f))
	return {"fresh":fresh,"sea":sea,"salt_cells":salt_cells,"fresh_cells":fresh_cells,"water":water,"capacity":capacity,"growth":growth,"area":s.water_cells.size(),"mouths":mouths,"throats":throats,"planned":planned}
func stable(old:Dictionary,new:Dictionary)->bool:
	if old.minute!=new.minute or old.rt_subtick!=new.rt_subtick or old.next_uid!=new.next_uid or old.animals.keys()!=new.animals.keys():return false
	for uid in old.animals:
		var a:Dictionary=old.animals[uid];var b:Dictionary=new.animals[uid]
		for k in ["cell","hp","hunger","thirst","energy","personal_id","species_id","level","exp","alive","parents","size_value"]:
			if a.get(k)!=b.get(k):return false
	for k in old.resources:
		if old.resources[k].kind=="water":continue
		if not new.resources.has(k):return false
		for f in ["cell","kind","stock","capacity","occupants"]:
			if old.resources[k].get(f)!=new.resources[k].get(f):return false
	return true
func run()->void:
	var store:=Store.new(Store.FORMAL_PATH);var rows:=store.candidates()
	if rows.is_empty():quit(2);return
	var row:Dictionary=rows[0];var state:Dictionary=row.state;var meta:Dictionary=state.regional_world;var args:=OS.get_cmdline_user_args();var commit:bool="--commit-rivers-dec07" in args
	var remnants:bool="--repair-remnants" in args
	var throats:bool="--repair-throats" in args
	if commit and (row.revision!=(919 if throats else 918 if remnants else 916) or meta.active!="3,3"):print("REGIONAL_RIVER stale or duplicate revision");quit(3);return
	var known:=S.known_ids(state.ecology,meta.dormant);var revised:Dictionary=meta.dormant.duplicate();var stats:Dictionary={"regions":0,"changed":0,"complete":0,"partial":0,"rejected":0,"fresh_before":0,"fresh_after":0,"mouths_before":0,"mouths_after":0,"mouths_planned":0};var remaining:Array=[]
	var ids:Array=meta.dormant.keys();ids.sort()
	if "--adjacent-only" in args:ids=["3,4","4,3"]
	if remnants:ids=["2,0","2,1","5,2","6,1"]
	if throats:ids.append(meta.active)
	if "--diagnose-throats" in args:ids=["1,0","2,1","3,2","3,4","7,3"]
	var active_state:Dictionary=state.ecology
	for id in ids:
		var old:Variant=state.ecology if id==meta.active else S.decode(meta.dormant[id]);var w:=S.model(id)
		var before:=audit(w,old,id);var after:=before;var next:Dictionary=old
		if throats and before.fresh<=1 and before.throats==before.planned:
			stats.regions+=1;stats.complete+=1;stats.fresh_before+=before.fresh;stats.fresh_after+=before.fresh;stats.mouths_before+=before.mouths;stats.mouths_after+=before.mouths;stats.mouths_planned+=before.planned
			print("RIVER_THROAT_UNCHANGED ",id," ",before.throats,"/",before.planned);continue
		w=S.restore_native(id,old,known)
		if w==null:stats.rejected+=1;remaining.append(id);print("REGIONAL_RIVER_REJECT ",id," restore");continue
		if "--diagnose-throats" in args:
			var mask:=R.protection(w,Vector2i(-100,-100))
			for d in w.DIRS:
				var f:=C.border_fraction(id,d)
				if f<0 or R.throat_open(w,before.fresh_cells,d,f):continue
				var lane:=R.throat(w,d,f);var cross:=Vector2i(d.y,-d.x)
				for shift in [0,-1,1]:
					print("THROAT_DIAG ",id," ",d," shift=",shift," cells=",lane.map(func(p):var q:Vector2i=p+cross*shift;return {"p":q,"wet":w.water_cells.has(w.key(q)),"protected":mask.has(q),"resource":w.resource_at(q)}))
			continue
		if before.fresh>1 or before.mouths<before.planned or throats and before.throats<before.planned:
			var candidate:=R.candidate(w,w.pos(state.cell) if id==meta.active else Vector2i(-100,-100))
			if not candidate.is_empty():
				var b:=audit(w,candidate,id)
				var restored:=S.restore_native(id,candidate,known)
				if restored!=null and b.area>=before.area and b.water==before.water and b.capacity==before.capacity and b.growth==before.growth and b.salt_cells==before.salt_cells and b.fresh<=before.fresh and b.mouths>=before.mouths and b.throats>=before.throats and stable(old,candidate) and restored.Entities.Basins.conserved(restored,restored.resources,restored.animals,restored.caves,restored.totals,restored.water_cells):
					next=candidate;after=b;stats.changed+=1
					if id==meta.active:active_state=next
					else:revised[id]=S.encode(next)
				else:stats.rejected+=1;print("REGIONAL_RIVER_REJECT ",id," native/conservation")
				restored=null
		stats.regions+=1;stats.fresh_before+=before.fresh;stats.fresh_after+=after.fresh;stats.mouths_before+=before.mouths;stats.mouths_after+=after.mouths;stats.mouths_planned+=after.planned
		if after.fresh<=1 and after.mouths==after.planned and (not throats or after.throats==after.planned):stats.complete+=1
		else:stats.partial+=1;remaining.append(id)
		print("REGIONAL_RIVER ",JSON.stringify({"id":id,"fresh_before":before.fresh,"fresh_after":after.fresh,"sea":after.sea,"area_before":before.area,"area":after.area,"volume_before":before.capacity,"volume_after":after.capacity,"stock_before":before.water,"stock_after":after.water,"growth_before":before.growth,"growth_after":after.growth,"mouths_before":before.mouths,"mouths_after":after.mouths,"planned":after.planned,"minute":next.minute}))
		if throats:print("RIVER_THROAT ",id," ",before.throats," -> ",after.throats,"/",after.planned)
		w=null;old=null;next={};await process_frame
	var active_w:=S.model(meta.active);var active:=audit(active_w,state.ecology,meta.active)
	if "--diagnose-throats" in args:quit(0);return
	var candidate_state:Dictionary=state.duplicate();candidate_state.ecology=active_state;candidate_state.regional_world=meta.duplicate();candidate_state.regional_world.dormant=revised
	var valid:=S.validate_envelope(candidate_state.regional_world,candidate_state.ecology)
	print("REGIONAL_RIVER_RESULT ",JSON.stringify({"stats":stats,"remaining":remaining,"envelope_valid":valid,"active_fresh":active.fresh,"active_water":active.area}))
	if not valid:quit(1);return
	if not commit:quit(0);return
	if stats.changed==0 or not remaining.is_empty() or (not remnants and ids.size()!=meta.dormant.size()+int(throats)):quit(1);return
	var current:=store.candidates()
	if current.is_empty() or current[0].revision!=row.revision:print("REGIONAL_RIVER stale journal; unchanged");quit(3);return
	var backups:=store.preserve_originals()
	if not backups.ok:quit(3);return
	store.adopt(row)
	if not store.commit(candidate_state):quit(3);return
	var reread:=store.candidates()
	if reread[0].revision!=row.revision+1 or not S.validate_envelope(reread[0].state.regional_world,reread[0].state.ecology):quit(4);return
	print("REGIONAL_RIVER_COMMIT revision=",reread[0].revision," changed=",stats.changed," remaining=",remaining)
	quit(0)
