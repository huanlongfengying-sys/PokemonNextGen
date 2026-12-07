extends "res://tools/qa_environment049.gd"
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const Growth=preload("res://runtime/ecology/ecology_plant_growth.gd")
const Wear=preload("res://runtime/ecology/ecology_resource_wear.gd")
func paths()->void:
	var w:=fixture(); var origin:=Vector2i(4,4)
	while not w.walkable(origin): origin.x+=1
	var blocked:Dictionary={w.key(origin+Vector2i.RIGHT):true}
	w.player_obstacle=origin+Vector2i.DOWN
	var dist:=Reach.distances(w,origin,6,blocked)
	var equal:=true; var compared:=0
	for y in range(-6,7):
		for x in range(-6,7):
			var p:=origin+Vector2i(x,y)
			if absi(x)+absi(y)>6 or p==origin or not w.walkable(p): continue
			var route:=w.route(origin,p,false,blocked)
			var expected:bool=not route.is_empty() and route.size()<=6
			if dist.has(p)!=expected or (expected and int(dist[p])!=route.size()): equal=false
			compared+=1
	check(equal and compared>=30,"donor BFS exact agreement with original A* incl obstacles")
	check(not dist.has(origin+Vector2i.RIGHT) and not dist.has(w.player_obstacle),"BFS refuses reserved cells and player")
	print("BFS compared=",compared," reachable=",dist.size())
func growth()->void:
	var w:=fixture(); var r:=first(w,"tree"); var s:=E.soil_at(w,w.pos(r.cell)); s.moisture=90
	check(Growth.nutrient_factor(70,20)==1.0 and Growth.nutrient_factor(40,20)==0.8 and Growth.nutrient_factor(10,20)==0.3,"three upstream nutrient tiers")
	s.fertility=70; var high:=E.growth_rate(w,r)
	s.fertility=10; var low:=E.growth_rate(w,r)
	s.fertility=0; var dry:=E.growth_rate(w,r)
	check(high>low and low>=0 and dry==0,"existing real tree stock growth respects nutrient tier and depleted substrate")
func wear()->void:
	var e:Dictionary={"health":0.5}
	check(Wear.damage(e,1.0,false)==0.0 and e.health==0.5,"nonkillable resource rejects lethal wear")
	check(Wear.damage(e,1.0)==0.5 and e.health==0.0 and Wear.damage(e,1.0)==0.0,"clamped lethal wear and no repeated damage")
	var w:=fixture(); var r:=first(w,"rock"); var a:=near_actor(w,r,"RATTATA")
	check(not a.is_empty(),"physical rock work fixture")
	if a.is_empty(): return
	r.environment.health=1.0
	var stone:int=r.environment.products.stone; var stock:int=r.stock
	check(E.work(w,a,r,"gnaw") and r.environment.health==0.0 and r.stock==0 and int(r.environment.products.stone)==stone+stock/10 and w.walkable(w.pos(r.cell)),"actual destruction releases finite stone and clears collision")
	check(not E.work(w,a,r,"gnaw"),"dead rock cannot release twice")
	check(clone(w)!=null,"destroyed resource snapshot restores")
func batch()->void:
	var w:=fixture(); var c:Dictionary=w.caves["burrow:0001"]; var r:=first(w,"ore"); var a:=near_actor(w,r,"RATICATE")
	check(not a.is_empty(),"actual carrier beside finite mineral")
	if a.is_empty(): return
	c.owner=a.uid
	var amount:int=mini(3,w.Materials.capacity(w,a,"stone")); var stock:int=r.stock
	check(amount>=2 and w.Materials.pickup_for_home(w,a,r,"stone",c) and int(a.get("material_carry",{}).get("amount",0))==amount and r.stock==stock-amount,"donor capacity-limited batch draws exact physical packet")
	check(not w.Materials.pickup_for_home(w,a,r,"stone",c) and not w.Materials.deposit(w,a),"duplicate/remote batch rejected")
	check(audit(w) and clone(w)!=null,"batch packet restores with conservation")
func shortcut()->void:
	var w:=fixture(); var a:Dictionary={}; var goal:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind not in ["rock","log","vine","ore"]: continue
		var center:=w.pos(r.cell)
		for d in w.DIRS:
			var p:=center-d; var q:=center+d
			if not w.walkable(p) or not w.walkable(q): continue
			a=animal(w,"CATERPIE",p)
			if a.is_empty(): continue
			var blocked:Dictionary={}
			for off in [Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]:
				blocked[w.key(center+off)]=true
			var normal:Array=w.route(p,q,false,blocked)
			if normal.size()>4 and normal.size()<=12 and w.Motor.terrain_shortcut(w,a,q,normal,blocked):
				goal=q; break
			w.animals.erase(a.uid); a={}
		if goal.x>=0: break
	check(goal.x>=0,"bounded reverse donor BFS selects real climb shortcut")
	if goal.x<0: return
	var copy:=clone(w)
	check(copy!=null and settle(w,a) and w.pos(a.cell)==goal,"selected shortcut arrives and can restore")
	if copy!=null: check(settle(copy,copy.animals[a.uid]) and copy.pos(copy.animals[a.uid].cell)==goal,"shortcut replay reaches same destination")
func _initialize()->void:
	paths(); growth(); wear(); batch(); shortcut()
	print("ENV052 ",checks," failed=",failed)
	quit(1 if failed else 0)
