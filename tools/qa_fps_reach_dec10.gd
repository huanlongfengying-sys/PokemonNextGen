extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const R=preload("res://runtime/ecology/ecology_local_reach.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func _initialize():call_deferred("run")
func reference(w,origin:Vector2i,limit:int,blocked:Dictionary,wet:bool,actor:Dictionary)->Dictionary:
	if wet and not w.Entities.liquid_at(w,origin):return {}
	var depth:Dictionary={origin:0};var prior:Dictionary={origin:origin}
	var frontier:Array[Vector2i]=[origin];var cursor:=0
	while cursor<frontier.size():
		var p:=frontier[cursor];cursor+=1
		if int(depth[p])>=limit:continue
		for d in w.DIRS:
			var q:Vector2i=p+d
			if depth.has(q):continue
			if wet:
				if blocked.has(w.key(q)) or not w.Entities.liquid_at(w,q):continue
			elif not w.walkable(q) or q==w.player_obstacle or blocked.has(w.key(q)):continue
			if not w.Entities.Heightfield.edge_allowed(w,p,q):continue
			if wet and not actor.is_empty() and (q==w.player_obstacle or not w.Entities.Basins.supports(w,actor,q)):continue
			depth[q]=int(depth[p])+1;prior[q]=p;frontier.append(q)
	return prior if wet else depth
func run():
	var w:=S.create_at_epoch("7,5",360*96)
	if w==null:quit(2);return
	var snap:Dictionary=w.snapshot()
	var ledger:=M.Ledger.new(snap,"7,5",w);ledger.individual=w.individual
	var checked:=0;var failures:=0;var old_us:=0;var new_us:=0;var dry:=0;var wet_count:=0
	for model in [w,ledger]:
		var sites:Array[Vector2i]=[]
		for y in range(8,model.map_height-8,13):
			for x in range(8,model.map_width-8,17):
				var p:=Vector2i(x,y)
				if model.walkable(p) and sites.size()<16:sites.append(p)
		var water:Array[Vector2i]=[]
		for k in model.water_cells:
			if posmod(hash(k),29)!=0:continue
			var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
			if model.Entities.liquid_at(model,p):water.append(p)
			if water.size()>=16:break
		var swimmer:Dictionary={}
		for a in model.animals.values():
			if model.Profiles.aquatic_resident(a):swimmer=a;break
		for kind in [false,true]:
			for p in (water if kind else sites):
				for limit in [0,12,24]:
					var block:Dictionary={model.key(p+Vector2i.RIGHT):true} if limit==12 else {}
					var actor:Dictionary=swimmer if kind and limit==24 else {}
					var t:=Time.get_ticks_usec()
					var a:=reference(model,p,limit,block,kind,actor);old_us+=Time.get_ticks_usec()-t
					t=Time.get_ticks_usec()
					var b:=R.water_routes(model,p,block,limit,actor) if kind else R.distances(model,p,limit,block)
					new_us+=Time.get_ticks_usec()-t
					checked+=1;dry+=int(not kind);wet_count+=int(kind)
					if a!=b or a.keys()!=b.keys():failures+=1;print("REACH_DIFF ",p," wet=",kind," radius=",limit)
	var same:bool=w.snapshot()==snap
	print("REACH_RESULT ",JSON.stringify({"checks":checked,"failures":failures,"dry":dry,"wet":wet_count,"old_us":old_us,"new_us":new_us,"snapshot_same":same}))
	quit(0 if checked>0 and dry>0 and wet_count>0 and failures==0 and same else 1)
