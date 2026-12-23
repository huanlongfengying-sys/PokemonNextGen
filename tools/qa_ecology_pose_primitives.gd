extends SceneTree
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Gallery=preload("res://runtime/ecology/ecology_gallery.gd")
const Animator=preload("res://runtime/ecology/ecology_animator.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var w:=Model.new(); w.setup(); w.animals.clear()
	var gallery:=Gallery.new(); var samples:=0
	var ids:=Actions.action_ids(); var recipes:Dictionary={}
	for key in Actions.Primitives.GROUPS:
		for id in Actions.Primitives.GROUPS[key]: recipes[id]=int(recipes.get(id,0))+1
	# FAMILY-027 added eat_seed/feed_chick. Preserve the original coverage
	# floor while requiring a bijection for every current action, including
	# future additions; no duplicate definitions or orphan recipes.
	check(ids.size()>=93 and "eat_seed" in ids and "feed_chick" in ids and "search_failed" in ids and recipes.size()==ids.size() and ids.all(func(id):return ids.count(id)==1 and recipes.get(id,0)==1),"all current actions map exactly once to shared primitives, including bird feeding and failed search")
	var catalog:Dictionary={}
	check(w.individual.load_rodents(),"native rodent catalog loads for isolated pose audit")
	for species in gallery.FAMILY:
		var uid:=w.spawn(species,Vector2i(12,35),"FEMALE")
		if uid=="": check(false,"native sample "+species); quit(1); return
		catalog[species]=w.animals[uid].duplicate(true); w.animals.erase(uid)
	for id in ids:
		var valid:=true; var count:=0
		for species in gallery.FAMILY:
			if not gallery.allowed(species,id): continue
			var a:Dictionary=catalog[species].duplicate(true); a.activity=id
			for d in [2,4,6,8]:
				a.direction=d
				var before:=JSON.stringify(a)
				for i in range(24):
					var p:=Actions.pose(id,float(i)/24.0*float(Actions.clip_for(id)[0]),a); samples+=1; count+=1
					if p.primitive=="" or int(p.row)!=d/2-1 or p.frame<0 or p.frame>3 or not is_finite(float(p.rotation)) or not Vector2(p.position).is_finite() or not Vector2(p.scale).is_finite() or absf(float(p.head_pitch))>0.16001 or float(p.flex)>0.04501: valid=false
					if Vector2(p.scale).x<0.8 or Vector2(p.scale).y<0.8 or Vector2(p.scale).x>1.15 or Vector2(p.scale).y>1.15: valid=false
					if p.primitive not in ["reaction","attack"] and Vector2(p.position).length()>0.001: valid=false
					if id not in ["roll","dead","corpse","knockdown"] and absf(float(p.rotation))>0.25: valid=false
					if species=="METAPOD" and id not in ["emerge","hatch","hurt","knockdown","dead","corpse"] and (p.frame!=0 or absf(float(p.head_pitch))>0.001 or absf(float(p.rotation))>0.07001): valid=false
				if JSON.stringify(a)!=before: valid=false
		check(count>0 and valid,"directional bounded immutable recipe "+id)
	var a:Dictionary=catalog.CATERPIE.duplicate(true); a.direction=6
	var drink:=Actions.pose("drink",0.5*float(Actions.clip_for("drink")[0]),a)
	var eat:=Actions.pose("eat_leaf",0.5*float(Actions.clip_for("eat_leaf")[0]),a)
	var sniff:=Actions.pose("sniff",0.29*float(Actions.clip_for("sniff")[0]),a)
	check(drink.head_pitch<eat.head_pitch and eat.head_pitch<0 and sniff.head_pitch>0,"drinking held down, chewing pulses, smelling raises head")
	var search_duration:=float(Actions.clip_for("search_failed")[0])
	var scan:=Actions.pose("search_failed",0.24*search_duration,a)
	var failed:=Actions.pose("search_failed",0.74*search_duration,a)
	var look:=Actions.pose("observe",0.74*float(Actions.clip_for("observe")[0]),a)
	check(scan.head_pitch>0.05 and failed.head_pitch< -0.10 and look.head_pitch>0.0 and failed.position==Vector2.ZERO and failed.sequence=="","failed search scans then lowers head; distinct from observing; no fake movement")
	var renderer:=Animator.new(); renderer.sounds_enabled=false; renderer.particles_enabled=false
	var n:=renderer.make(a); root.add_child(n); a.activity="drink"; renderer.change(n,a,false,false)
	for direction in [4,6]:
		a.direction=direction; n.set_meta("action_age",0.0); renderer.update(n,a,0.0,1.0,true)
		var s:Sprite2D=n.get_node("Sprite"); var start:=renderer.body.anchor(s,a,"mouth"); var foot:=renderer.body.anchor(s,a,"foot")
		n.set_meta("action_age",0.45); renderer.update(n,a,0.0,1.0,true)
		var end:=renderer.body.anchor(s,a,"mouth"); var foot_end:=renderer.body.anchor(s,a,"foot")
		check(end.y>start.y and absf(foot_end.y-foot.y)<0.2 and s.position.length()<0.001,"local mouth dips while support stays planted direction %d"%direction)
	n.free(); gallery.free(); print("POSE_PRIMITIVES_QA checks=",checks," samples=",samples," failures=",failures); quit(0 if failures.is_empty() else 1)
