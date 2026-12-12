extends "res://tools/qa_ecology_framework134_world.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func open_site(w:Model,box:Rect2i)->Vector2i:
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			var at:=Vector2i(x,y);var ok:=true
			for dy in range(-2,3):
				for dx in range(-2,5):
					if not w.walkable(at+Vector2i(dx,dy)):ok=false
			if ok:return at
	return Vector2i(-1,-1)
func run():
	var w:=S.model(S.Atlas.ANCHOR);w.setup()
	w.animals.clear();w.tribes.clear();w.activities.clear();w.minute=420
	for r in w.resources.values():r.occupants.clear()
	var at:=open_site(w,Rect2i(6,8,45,65))
	var far:=open_site(w,Rect2i(w.map_width-55,w.map_height-65,45,55))
	check(w.inside(at) and w.inside(far),"actual separate legal sites")
	if not w.inside(at) or not w.inside(far):quit(1);return
	var a:=add_actor(w,at,0.0);var b:=add_actor(w,at+Vector2i.RIGHT,0.0)
	var near:=add_actor(w,at+Vector2i(3,1),0.0)
	for v in [a,b]:
		var u=w.individual.unit(v);u.learn_move("SHADOWBALL");u.learn_move("GUST");v.merge(u.state,true)
	a.relationships[b.uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.configure(w,a,recipe()),"real paid stationary program")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"opposing recipe")
	var s:=start(w,a,b)
	check(not s.is_empty(),"native session")
	if s.is_empty():quit(1);return
	var id:=await_field(w,a,s)
	check(id!="","real world field promoted")
	if id=="":quit(1);return
	var remote:=add_actor(w,far,0.0)
	check(O.eligible(w,remote,O.protected_ids(w)),"idle remote body satisfies original admission")
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var scope:=O.interaction_scope(w)
	check(not scope.global and O.interaction_reserved(w,a,scope) and O.interaction_reserved(w,b,scope) and O.interaction_reserved(w,near,scope),"local physical owners and nearby body reserved")
	check(not O.interaction_reserved(w,remote,scope),"unrelated distant body outside scope")
	O.focus(w)
	check(w.habitat_records.has(remote.uid) and w.animals.has(near.uid) and w.animals.has(a.uid) and w.animals.has(b.uid),"only unrelated resident archived during real field")
	var before:int=w.total_population()
	w.rampage_ids[a.uid]=true
	O.focus(w)
	check(w.habitat_records.is_empty() and w.total_population()==before,"unbounded interaction retains full safety barrier")
	w.rampage_ids.clear()
	O.focus(w)
	check(w.habitat_records.has(remote.uid),"distant ownership resumes when bounded")
	Combat.finish(w,s.id,"interrupted")
	drain(w)
	check(w.world_fields.is_empty() and w.total_population()==before,"paid field expires and all identities retained")
	print("LOCAL_BARRIER_RESULT ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
