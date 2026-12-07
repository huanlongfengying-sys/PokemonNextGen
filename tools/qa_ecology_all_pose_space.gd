extends SceneTree
## Isolated shared-renderer pose audit, not a natural-action completion claim.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Animator=preload("res://runtime/presentation/ecology_readable_animator.gd")
const Gallery=preload("res://runtime/ecology/ecology_gallery.gd")
const Audit=preload("res://tools/qa_ecology_render_occlusion.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
var animator:=Animator.new()
var audit:=Audit.new()
func _initialize()->void: call_deferred("run")
func body(w:Model,species:String,q:float,action:String,uid:String)->Dictionary:
	var id:=w.spawn(species,Vector2i(12,35),"FEMALE")
	var a:Dictionary=w.animals[id].duplicate(true); w.animals.erase(id)
	a.uid=uid; a.size_value=q; a.activity=action; a.direction=6
	if action=="egg": a.is_egg=true
	if action in ["dead","corpse"]: a.alive=false; a.hp=0
	if action=="knockdown": a.hp=0
	return a
func best_pair(w:Model,a:Dictionary,b:Dictionary)->Array:
	var p:=Vector3(12*32,35*32,36 if a.species_id=="BUTTERFREE" and a.activity in Space.AIR_ACTIONS else 0)
	var aa:=Space.projection_body(a); var bb:=Space.projection_body(b)
	var best:=-1.0; var pair:Array=[]
	for x in range(-3,4):
		for y in range(-6,7):
			for z in ([0,36,88,140,192,244] if b.species_id=="BUTTERFREE" else [0]):
				var q:=Vector3(p.x+x*32,p.y+y*32,z)
				if Space.overlaps(a,p,b,q) or Space.projected_overlap(a,p,b,q): continue
				var score:=Space.projection_area(aa,p,bb,q)/maxf(1.0,minf(aa.z,bb.z))
				# Prefer genuinely close legal neighbours, even when zero nominal cover.
				score-=Vector2(p.x-q.x,(p.y-p.z)-(q.y-q.z)).length()*0.0001
				if score>best: best=score; pair=[p,q]
	return pair
func node_at(a:Dictionary,p:Vector3)->Node2D:
	var n:=animator.make(a); root.add_child(n); n.position=Vector2(p.x,p.y); n.set_meta("physical_motion",true); n.set_meta("physical_height",p.z)
	if a.activity=="corpse": n.set_meta("corpse_settled",true)
	animator.change(n,a,false,false); return n
func run()->void:
	animator.particles_enabled=false; animator.sounds_enabled=false
	var w:=Model.new(); w.setup(); w.animals.clear()
	for r in w.resources.values(): r.occupants.clear()
	var gallery:=Gallery.new(); var tested:Dictionary={}; var failures:Array=[]; var samples:=0; var worst:=0.0; var positive:=0
	for action in Actions.action_ids():
		var action_worst:=0.0; var count:=0; var bad:Dictionary={}
		for species in Gallery.FAMILY:
			if not gallery.allowed(species,action): continue
			for q in [0.0,0.5,1.0]:
				var a:=body(w,species,q,action,"subject")
				var b:=body(w,"BUTTERFREE" if species!="BUTTERFREE" else "CATERPIE",1.0-q,"rest","neighbour")
				var pair:=best_pair(w,a,b)
				if pair.is_empty(): continue
				var n:=node_at(a,pair[0]); var m:=node_at(b,pair[1]); var duration:float=Actions.clip_for(action)[0]
				for k in range(16):
					var t:=duration*float(k)/16.0
					n.set_meta("action_age",t); m.set_meta("action_age",t)
					animator.update(n,a,0.0,1.0,true); animator.update(m,b,0.0,1.0,true)
					var result:=audit.audit([n.get_node("Sprite"),m.get_node("Sprite")]); var ratio:float=result.worst
					if ratio>action_worst: action_worst=ratio; bad={"species":species,"size":q,"phase":k,"positions":[str(pair[0]),str(pair[1])],"details":result.details}
					if result.pairs>0: positive+=1
					count+=1; samples+=1
				n.free(); m.free()
		if count>0: tested[action]=count
		worst=maxf(worst,action_worst)
		if action_worst>0.5: failures.append({"action":action,"worst":action_worst,"case":bad})
		print("POSE_SPACE ",action," samples=",count," worst=",action_worst," ",JSON.stringify(bad) if action_worst>0.5 else "")
	gallery.free()
	print("POSE_SPACE_QA actions=",tested.size(),"/",Actions.action_ids().size()," samples=",samples," positive=",positive," worst=",worst," failures=",JSON.stringify(failures))
	quit(0 if failures.is_empty() and tested.size()==Actions.action_ids().size() else 1)
