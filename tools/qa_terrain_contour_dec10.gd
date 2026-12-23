extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const A=S.Atlas
var failures:=0
var checks:=0
func ck(ok:bool,label:String)->void:
	checks+=1;failures+=int(not ok)
	print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func local_height_presentation_proof()->void:
	# Read-only official city fixture, then a genuine isolated erosion receipt.
	# Build the same production physical geometry from the real building rows.
	var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
	if not saved is Dictionary:ck(false,"official city fixture available");quit(1);return
	var id:String=str(saved.snapshot.regional_world.active)
	var w=S.restore_native(id,saved.snapshot.ecology.duplicate(true))
	ck(w!=null and H.enabled(w),"native city restore with real heightfield")
	if w==null or not H.enabled(w):quit(1);return
	w.set_meta("presentation_continuous",true)
	var B=w.Entities.Buildings
	var V=preload("res://runtime/ecology/ecology_building_orbit.gd")
	var near:Dictionary={};var far:Dictionary={};var at:=Vector2i(-1,-1)
	for row in w.resources.values():
		if row.get("kind","")!="structure" or V.kind(row)=="":continue
		var center:Vector2i=w.pos(row.cell)
		for d:Vector2i in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
			var candidate:=center+d
			if candidate.x<3 or candidate.y<3 or candidate.x>=w.map_width-3 or candidate.y>=w.map_height-3 or H.height(w,candidate)<H.STEP:continue
			var occupying:Dictionary=w.resources.get(w.resource_at(candidate),{})
			if not occupying.is_empty() and occupying.kind!="water":continue
			if w.Caves.near_portal(w,candidate,2) or w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),candidate)<=1):continue
			near=row;at=candidate;break
		if not near.is_empty():break
	if not near.is_empty():
		for row in w.resources.values():
			if row.get("kind","")!="structure" or V.kind(row)=="" or w.distance(at,w.pos(row.cell))<=12:continue
			far=row;break
	ck(not near.is_empty() and not far.is_empty(),"real near/far city structures and legal erosion support")
	if near.is_empty() or far.is_empty():quit(1);return
	var records:Dictionary={}
	for row in [near,far]:
		var node:=Node2D.new();var sprite:=Sprite2D.new();sprite.texture=B.texture(B.art(row,w.minute))
		if sprite.texture==null:sprite.texture=B.texture("floor")
		node.add_child(sprite)
		var ready:bool=V.sync(w,row,sprite,node,true)
		ck(ready,"actual native building mesh before local edit "+row.id)
		records[row.id]={"node":node,"sprite":sprite,"group":node.get_node_or_null("BuildingVolume")}
	var first:Node2D=records[near.id].group;var other:Node2D=records[far.id].group
	if first==null or other==null:ck(false,"native building geometry exists");quit(1);return
	var local_profile:PackedFloat32Array=first.get_meta("support_profile").duplicate()
	var far_key:Array=other.get_meta("geometry_key",[]).duplicate(true)
	var far_generation:int=int(other.get_meta("geometry_generation",0))
	var local_generation:int=int(first.get_meta("geometry_generation",0))
	var initial_revision:int=w.presentation_height_revision
	var initial_near:int=w.presentation_height_at(w.pos(near.cell),true)
	var initial_far:int=w.presentation_height_at(w.pos(far.cell),true)
	var base:PackedByteArray=H.base_grid(w).duplicate()
	var route=w.ground_path
	var old_height:int=H.height(w,at)
	# Remove only outstanding fixture work, then pay one real erosion receipt.
	w.totals.surface_erosion_work={}
	H.erosion_work(w,at,H.EROSION_WORK)
	var paid:int=H.commit_erosion(w)
	ck(paid==1 and H.height(w,at)==old_height-H.STEP and w.ground_path==route and H.base_grid(w)==base,"real paid edit changes one support, retaining canonical source and path")
	var delta:Variant=w.presentation_height_changes_since(initial_revision)
	ck(delta is Dictionary and delta.size()==1 and delta.has(at),"one canonical height event instead of global presentation invalidation")
	ck(w.presentation_height_at(w.pos(near.cell),true)>initial_near and w.presentation_height_at(w.pos(far.cell),true)==initial_far,"only nearby building profile epoch changes")
	for row in [near,far]:
		var record:Dictionary=records[row.id]
		V.sync(w,row,record.sprite,record.node,true)
	ck(first.get_meta("support_profile")!=local_profile and int(first.get_meta("geometry_generation",0))>local_generation,"genuinely affected physical building vertices regenerated")
	ck(other.get_meta("geometry_key",[])==far_key and int(other.get_meta("geometry_generation",0))==far_generation,"distant physical building geometry identity retained")
	var affected:=0
	for p in delta:
		for dy in range(-1,2):
			for dx in range(-1,2):affected+=w.resource_topology_cells.get(p+Vector2i(dx,dy),{}).size()
	ck(affected<100 and w.resources.size()>1000,"local journal visits neighboring resources, not entire city")
	print("LOCAL_HEIGHT_PRESENTATION_PROOF ",JSON.stringify({"near":near.id,"far":far.id,"cell":str(at),"height_before":old_height,"height_after":H.height(w,at),"near_generation_before":local_generation,"near_generation_after":first.get_meta("geometry_generation",0),"far_generation_before":far_generation,"far_generation_after":other.get_meta("geometry_generation",0),"local_resource_candidates":affected,"city_resources":w.resources.size(),"checks":checks,"failed":failures}))
	for record in records.values():record.node.free()
	quit(int(failures>0))
func digest_empty_proof()->void:
	# Godot's HashingContext.update rejects an empty buffer. All four
	# independent fields can be empty, or the integer-index fields may be.
	var blank:=PackedByteArray()
	var no_indices:=PackedInt32Array()
	var zero:=H._disk_digest(blank,no_indices,no_indices,no_indices)
	var value:=H._disk_digest(PackedByteArray([0]),no_indices,no_indices,no_indices)
	var only_sea:=H._disk_digest(blank,PackedInt32Array([0]),no_indices,no_indices)
	var only_river:=H._disk_digest(blank,no_indices,PackedInt32Array([0]),no_indices)
	var only_road:=H._disk_digest(blank,no_indices,no_indices,PackedInt32Array([0]))
	ck(zero.length()==64 and value.length()==64 and only_sea.length()==64 and only_river.length()==64 and only_road.length()==64,"empty fields never send zero bytes to SHA-256")
	var distinct:Dictionary={}
	for digest in [zero,value,only_sea,only_river,only_road]:distinct[digest]=true
	ck(distinct.size()==5,"field lengths and identity are unambiguous")
	ck(H._disk_digest(PackedByteArray([0,0,0,0]),no_indices,no_indices,no_indices)!=only_sea,"byte field cannot alias same raw bytes from integer field")
	ck(H._disk_digest(blank,no_indices,no_indices,no_indices)==zero,"all-empty digest deterministic")
func terrain_disk_proof()->void:
	# Same native world/model and canonical generator, launched once to prime
	# and again in an independent Godot process to prove durable reuse.
	var mode:="read" if "--terrain-persist-read" in OS.get_cmdline_user_args() else "prime"
	digest_empty_proof()
	var report:Array=[]
	for id in ["3,3","4,3","0,9"]:
		var before_height:=H.disk_base_hits;var before_marine:=H.disk_marine_hits
		var w=S.model(id);w.setup(int(A.tile(id).seed))
		ck(w.initialized,"native region initialized "+id)
		if not w.initialized:continue
		var original:PackedByteArray=H.base_grid(w)
		var original_meta:Dictionary=w.get_meta("surface_height_cache",{})
		var point:=Vector2i(w.map_width/2,w.map_height/2)
		H.marine_column(w,point)
		var original_marine:PackedByteArray=w.get_meta("marine_column_cache",{}).get("values",PackedByteArray())
		ck(original.size()==w.map_width*w.map_height and original_marine.size()==original.size(),"complete native height and bathymetry "+id)
		var initial_hits:=[H.disk_base_hits-before_height,H.disk_marine_hits-before_marine]
		# Force a fresh, exact native generator run as a reference, without
		# reading or replacing the persisted record, for all regional cells.
		H.disk_enabled=false
		w.remove_meta("surface_height_cache")
		w.remove_meta("marine_column_cache")
		var native:PackedByteArray=H.base_grid(w)
		var native_meta:Dictionary=w.get_meta("surface_height_cache",{})
		H.marine_column(w,point)
		var native_marine:PackedByteArray=w.get_meta("marine_column_cache",{}).get("values",PackedByteArray())
		H.disk_enabled=true
		ck(original==native and original_marine==native_marine,"persistent data equals independently generated full native fields "+id)
		ck(original_meta.get("sea_cells",PackedInt32Array())==native_meta.get("sea_cells",PackedInt32Array()) and original_meta.get("river_cells",PackedInt32Array())==native_meta.get("river_cells",PackedInt32Array()) and original_meta.get("road_cells",PackedInt32Array())==native_meta.get("road_cells",PackedInt32Array()),"sea, river and road native membership exact "+id)
		var before_retry:=[H.disk_base_hits,H.disk_marine_hits]
		w.remove_meta("surface_height_cache")
		w.remove_meta("marine_column_cache")
		var loaded:PackedByteArray=H.base_grid(w)
		var loaded_meta:Dictionary=w.get_meta("surface_height_cache",{})
		H.marine_column(w,point)
		var loaded_marine:PackedByteArray=w.get_meta("marine_column_cache",{}).get("values",PackedByteArray())
		ck(loaded==native and loaded_marine==native_marine,"two persisted base fields are bit-exact "+id)
		ck(loaded_meta.get("sea_cells",PackedInt32Array())==native_meta.get("sea_cells",PackedInt32Array()) and loaded_meta.get("river_cells",PackedInt32Array())==native_meta.get("river_cells",PackedInt32Array()) and loaded_meta.get("road_cells",PackedInt32Array())==native_meta.get("road_cells",PackedInt32Array()),"disk metadata matches generator "+id)
		ck(H.disk_base_hits>before_retry[0] and H.disk_marine_hits>before_retry[1],"both fields reread from disk, without generator "+id)
		var signature:Array=w.get_meta("surface_height_cache",{}).get("signature",[]).duplicate()
		signature[1]=int(signature[1])+1
		ck(H._disk_load(w,"height",signature).is_empty(),"incompatible dimension receipt refused "+id)
		# Paid height changes must never leak into the canonical base data or
		# the derived disk file, including after evicting world-local metadata.
		var at:=Vector2i(w.map_width/2,w.map_height/2)
		var idx:int=at.y*w.map_width+at.x
		var edits:Dictionary=w.totals.get("surface_height_edits",{}).duplicate()
		var changed:int=H.STEP if native[idx]!=H.STEP else 2*H.STEP
		edits[w.key(at)]=changed
		w.totals["surface_height_edits"]=edits
		ck(H.grid(w)[idx]==changed and H.base_grid(w)[idx]==native[idx],"sparse edit separated from immutable source "+id)
		w.remove_meta("surface_height_cache")
		ck(H.base_grid(w)==native and H.grid(w)[idx]==changed,"disk reload never contains local edit "+id)
		report.append({"id":id,"cells":native.size(),"original_sha":native.hex_encode().sha256_text(),"marine_sha":native_marine.hex_encode().sha256_text(),"initial_hits":initial_hits,"final_height_hits":H.disk_base_hits,"final_marine_hits":H.disk_marine_hits})
		w=null
		await process_frame
	print("TERRAIN_DISK_PROOF ",JSON.stringify({"phase":mode,"regions":report,"base_hits":H.disk_base_hits,"marine_hits":H.disk_marine_hits,"base_writes":H.disk_base_writes,"marine_writes":H.disk_marine_writes,"checks":checks,"failures":failures}))
	quit(int(failures>0))
func reference_profile(w,p:Vector2i,base:PackedByteArray=PackedByteArray(),edits:Dictionary={},memo:Variant=null)->PackedFloat32Array:
	var out:=PackedFloat32Array();out.resize(9)
	if base.is_empty():
		if not H.enabled(w):return out
		base=H.base_grid(w);edits=w.totals.get("surface_height_edits",{})
	var h:=H.read_height(w,p,base,edits);out[0]=h
	var dirs:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
	var adjacent:=PackedInt32Array();var diagonal:=PackedInt32Array();var flat:=true
	for i in range(4):
		var a:=H.read_height(w,p+dirs[i],base,edits);var c:=H.read_height(w,p+dirs[i]+dirs[posmod(i-1,4)],base,edits)
		adjacent.append(a);diagonal.append(c);flat=flat and a==h and c==h
	if flat:out.fill(float(h));return out
	# Geometry is a pure function of these nine heights. Share the result
	# across chunks of one synchronous render transaction, not world ticks.
	var key:Vector3i
	if memo is Dictionary:
		key=Vector3i(h|(adjacent[0]<<8)|(adjacent[1]<<16),adjacent[2]|(adjacent[3]<<8)|(diagonal[0]<<16),diagonal[1]|(diagonal[2]<<8)|(diagonal[3]<<16))
		if memo.has(key):return memo[key]
	for i in range(4):
		var a:=adjacent[i];out[2+i*2]=(h+a)*0.5 if absi(h-a)<=H.MAX_WALK_RISE else h
		var j:=posmod(i-1,4);var b:=adjacent[j];var c:=diagonal[i]
		var values:=[h,a,c,b];var connected:=1
		for pass_i in range(3):
			for k in range(4):
				var n:=(k+1)%4
				if absi(values[k]-values[n])<=H.MAX_WALK_RISE and (connected&(1<<k|1<<n))!=0:connected|=1<<k|1<<n
		var sum:=0.0;var count:=0
		for k in range(4):
			if (connected&(1<<k))!=0:sum+=values[k];count+=1
		out[1+i*2]=sum/count
	if memo is Dictionary:memo[key]=out
	return out
func profile_memo_proof()->void:
	var w=S.model("4,3");w.setup(int(A.tile("4,3").seed))
	var base:=H.base_grid(w);var edits:Dictionary=w.totals.get("surface_height_edits",{}).duplicate()
	var bad:=0;var samples:=0;var times:=[0,0];var keys:=[0,0]
	for mode in range(4):
		if mode==1:edits[w.key(Vector2i(12,12))]=32
		var reference:Array=[];var candidate:Array=[]
		for variant in ([0,1] if mode%2==0 else [1,0]):
			var memo:Dictionary={};var rows:Array=[];var t:=Time.get_ticks_usec()
			for y in range(w.map_height):
				for x in range(w.map_width):
					var p:=Vector2i(x,y)
					rows.append(reference_profile(w,p,base,edits,memo) if variant==0 else H.visual_profile(w,p,base,edits,memo))
			times[variant]+=Time.get_ticks_usec()-t;keys[variant]+=memo.size()
			if variant==0:reference=rows
			else:candidate=rows
		for i in range(reference.size()):
			bad+=int(reference[i]!=candidate[i]);samples+=1
	print("PROFILE_MEMO_PAIRED ",JSON.stringify({"samples":samples,"mismatches":bad,"ref_us":times[0],"candidate_us":times[1],"memo_keys":keys}));quit(0 if bad==0 and samples>0 else 1)
func run():
	if "--local-height-presentation-proof" in OS.get_cmdline_user_args():await local_height_presentation_proof();return
	if "--terrain-digest-proof" in OS.get_cmdline_user_args():digest_empty_proof();print("TERRAIN_DIGEST_RESULT ",checks-failures,"/",checks);quit(int(failures>0));return
	if "--terrain-persist-prime" in OS.get_cmdline_user_args() or "--terrain-persist-read" in OS.get_cmdline_user_args():await terrain_disk_proof();return
	if "--profile-memo-proof" in OS.get_cmdline_user_args():profile_memo_proof();return
	var count:=0;var old_count:=0;var mouths:=0;var old_peaks:=0;var new_peaks:=0;var modified:=0
	for id in ["0,4","4,3","0,6","8,3","-2,0","-2,1"]:
		var w=S.model(id);w.setup(int(A.tile(id).seed))
		ck(w.initialized and w.totals.get(H.ESCARPMENTS,false),"new native geography "+id)
		if not w.initialized:continue
		var old:Dictionary=w.totals.duplicate();old.erase(H.ESCARPMENTS)
		var before:=H.base_grid(w,old);var after:=H.base_grid(w)
		var prior:Dictionary=w.totals.duplicate();prior.erase(H.RIDGE_RELIEF)
		var prior_grid:=H.base_grid(w,prior)
		old_peaks+=prior_grid.count(H.MAX_HEIGHT);new_peaks+=after.count(H.MAX_HEIGHT)
		for i in range(after.size()):modified+=int(after[i]!=prior_grid[i])
		var border:=true;var cliffs:=0;var legacy_cliffs:=0;var portals:=0;var valid:=true
		var fresh:Array=[];var wet_candidates:=0;var wet_mouths:=0
		for k in w.water_cells:
			var p:Vector2i=w.pos(w.water_cells[k])
			if w.Entities.Basins.medium(w,p)=="fresh":fresh.append(p)
		for y in range(w.map_height):
			for x in range(w.map_width):
				var p:=Vector2i(x,y);var i:int=y*w.map_width+x
				if x==0 or y==0 or x==w.map_width-1 or y==w.map_height-1:border=border and before[i]==after[i]
				if y==0:continue
				var j:int=i-w.map_width
				cliffs+=int(after[j]-after[i]>H.MAX_WALK_RISE)
				legacy_cliffs+=int(before[j]-before[i]>H.MAX_WALK_RISE)
				if after[j]-after[i]>H.MAX_WALK_RISE and H.mountain_face(w,p) and w.walkable(p) and not w.water_cells.has(w.key(p)):
					wet_candidates+=int(fresh.any(func(q):return w.distance(p,q)<=16))
		for c in w.caves.values():
			if c.kind!="mountain":continue
			for e in c.portals:
				var p:Vector2i=w.pos(e.surface);portals+=1
				wet_mouths+=int(fresh.any(func(q):return w.distance(p,q)<=16))
				valid=valid and H.mountain_face(w,p) and not w.water_cells.has(w.key(p)) and H.edge_allowed(w,p,p+Vector2i.DOWN) and not H.edge_allowed(w,p,p+Vector2i.UP)
		ck(border,"old/new border heights identical "+id)
		ck(valid,"all actual mountain entrances backed by impassable rock "+id)
		ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water stock conserved "+id)
		print("REGION ",id," biome=",A.tile(id).biome," old_cliffs=",legacy_cliffs," cliffs=",cliffs," mountain_mouths=",portals," fresh_near_faces=",wet_candidates," wet_mouths=",wet_mouths)
		count+=cliffs;old_count+=legacy_cliffs;mouths+=portals
		if id=="0,4":
			w.next_uid=A.initial_uid(id)
			var G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
			var seeded:bool=G.founders(w,A.tile(id))
			var restored=S.restore_native(id,w.snapshot()) if seeded else null
			ck(restored!=null and H.grid(restored)==after,"new geography canonical save round trip")
		w=null
		await process_frame
	ck(count>old_count and mouths>0,"more genuine cliffs and naturally generated mountain mouths")
	ck(modified>0 and new_peaks<old_peaks,"new summit relief reduces clipped flat peak area")
	print("RIDGE_RELIEF old_capped=",old_peaks," new_capped=",new_peaks," modified=",modified)
	print("CONTOUR_RESULT ",checks-failures,"/",checks," cliffs ",old_count," -> ",count," mouths ",mouths)
	quit(int(failures>0))
