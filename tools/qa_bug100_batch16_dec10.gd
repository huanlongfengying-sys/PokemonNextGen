extends "res://tools/qa_bug100_batch15_dec10.gd"
const Rel=preload("res://runtime/ecology/ecology_relationships.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_STONE","ECO_PLANK","ECO_CORD"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var r:Dictionary={}
	for x in w.resources.values():
		if x.kind in ["shell","web","mound","rubble","driftwood"] and x.stock>1:r=x;break
	check(not r.is_empty(),"generated finite deposit")
	if not r.is_empty():
		var before:int=r.stock
		var key:String="habitat053_"+r.kind+"_used"
		var used:int=w.totals.get(key,0)
		var kind:String=w.Entities.Next.material_kind(r)
		mark(76,not w.Entities.Next.debit_material(w,r.duplicate(true),kind,1) and r.stock==before and w.totals.get(key,0)==used,"stale material resource cannot change ledger")
		check(w.Entities.Next.debit_material(w,r,kind,1) and r.stock==before-1,"real resource debit still works")
	var p:=site(g)
	var prey:=exact(w,"CATERPIE",p)
	var bird:=exact(w,"PIDGEY",p+Vector2i.RIGHT)
	check(not prey.is_empty() and not bird.is_empty(),"native predator memory actors")
	if not prey.is_empty() and not bird.is_empty():
		w.Defense.remember_enemy(w,prey,bird)
		var ids:Dictionary=w.animals
		check(Rel.validate(prey,ids,w.minute,w.trainers),"actual predator memory validates")
		var bad:=prey.duplicate(true)
		bad.memories[-1].data.erase("cell")
		mark(77,not Rel.validate(bad,ids,w.minute,w.trainers),"malformed predator memory must not reach risk path")
	p=site(g)
	check(craft(g,"CELLAR"),"finite cellar recipe")
	var cellar:=install(g,"CELLAR",p,p+Vector2i.DOWN)
	var link:=B.portal_link(w,p)
	check(not cellar.is_empty() and not link.is_empty(),"actual built cellar portal")
	if link.is_empty():result();return
	var c:Dictionary=link.cave
	var src:=exact(w,"GEODUDE",p+Vector2i.RIGHT)
	var hunter:=exact(w,"RATTATA",p+Vector2i(2,0))
	var food:=exact(w,"CATERPIE",p+Vector2i(3,0))
	check(not [src,hunter,food].any(func(x):return x.is_empty()),"native cave actors")
	if [src,hunter,food].any(func(x):return x.is_empty()):result();return
	var start:Vector2i=w.pos(link.entry.inside)
	var goal:=Vector2i(-1,-1)
	for k in c.tiles:
		var q:Vector2i=w.Caves.point(k)
		if w.distance(start,q)>=4 and not w.Caves.path(c,start,q,w.Caves.required_width(hunter)).is_empty():goal=q;break
	check(goal.x>=0,"reachable real interior tile")
	if goal.x<0:result();return
	# Controlled starting poses on the real built cellar's connected floor.
	for actor in [src,hunter,food]:
		actor.cell=w.xy(p);actor.erase("rt_position")
		actor.underground={"cave":c.id,"cell":w.xy(start if actor.uid==hunter.uid else goal),"entry":0,"since":w.minute,"intent":"shelter"}
	w.die(src,"age");w.die(food,"age")
	hunter.hunger=85.0;hunter.thirst=0.0;hunter.energy=100.0
	var moved:bool=w.Meat.forage_cave(w,hunter,c)
	mark(78,moved and hunter.underground.has("motion"),"queued cave food approach reports work")
	hunter.underground.cell=w.xy(goal);hunter.underground.erase("motion")
	hunter.hunger=85.0
	check(w.Meat.eat_ground(w,hunter,food),"actual cave food consumption")
	a.cell=w.xy(p);a.erase("rt_position")
	a.underground={"cave":c.id,"cell":w.xy(goal),"entry":0,"since":w.minute,"intent":"shelter"}
	var old:int=src.body_remains.stock_g
	var n:int=w.Meat.collect_material(w,src,goal,c.id,T.PLAYER)
	mark(79,n>0 and src.body_remains.stock_g==old-n*100,"canonical underground player collects real mineral remains")
	check(w.Meat.collect_material(w,src,goal+Vector2i.RIGHT*3,c.id,T.PLAYER)==0,"remote collection rejected")
	result()
