extends "res://tools/qa_environment049.gd"
func remote_case(kind:String,species:String,primary_kind:String)->void:
	var w:=fixture(); var a:Dictionary={}; var target:Dictionary={}
	# Select a real, traversable start where the alternative is cheaper.
	for r in w.resources.values():
		if r.kind!=kind: continue
		var root:=w.pos(r.cell)
		for d in [Vector2i(3,0),Vector2i(-3,0),Vector2i(0,3),Vector2i(0,-3),Vector2i(2,2),Vector2i(-2,-2)]:
			var cell:Vector2i=root+d
			if not w.walkable(cell): continue
			a=animal(w,species,cell)
			if a.is_empty(): continue
			var t:Dictionary=w.Entities.More.forage_target(w,a,kind)
			var primary:Dictionary=w.nearest(a,primary_kind)
			if not t.is_empty() and t.distance>=2 and (primary.is_empty() or int(t.distance)<int(primary.distance)):
				target=t; break
			w.animals.erase(a.uid); a={}
		if not target.is_empty(): break
	check(not target.is_empty(),kind+" has reachable remote alternative cheaper than original diet")
	if target.is_empty(): return
	var r:Dictionary=w.resources[target.id]; var old:int=r.stock
	var needs_key:="thirst" if kind=="spring" else "hunger"
	a[needs_key]=85.0
	var from:=w.pos(a.cell)
	check(not w.Entities.More.work(w,a,r,"drink" if kind=="spring" else "eat"),kind+" refuses remote consumption")
	check(w.Entities.More.opportunistic(w,a) and a.has("rt_walk"),kind+" autonomous decision queues existing motor")
	check(r.stock==old and a[needs_key]==85.0,kind+" no stock or need credit before arrival")
	var c:=clone(w)
	check(c!=null,kind+" real moving snapshot restores")
	var visited:=false
	for i in range(16):
		if not settle(w,a,4800): break
		if w.pos(a.cell)!=from: visited=true
		if r.stock<old: break
		w.minute+=5
		if not w.Entities.More.opportunistic(w,a): break
	check(visited and r.stock<old and a[needs_key]<85.0,kind+" real traversed approach then physical consumption")
	check(audit(w) and clone(w)!=null,kind+" original resource balance and full save restore")
func _initialize()->void:
	remote_case("fungus","RATTATA","seed")
	remote_case("moss","CATERPIE","tree")
	remote_case("spring","RATTATA","water")
	print("ENV050 ",checks," failed=",failed)
	quit(1 if failed else 0)
