extends "res://tools/qa_building_components_dec10.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func old_sample(w,p:Vector2,state:Dictionary={})->float:
	if not H.enabled(w,state):return 0.0
	var at:=H.cell(p);var h:=float(H.height(w,at,state))
	var d:=p/32.0-Vector2(at)
	var q:=at+Vector2i(signi(roundi(d.x*10000)),0)
	var r:=at+Vector2i(0,signi(roundi(d.y*10000)))
	var dx:=float(H.height(w,q,state))-h;var dy:=float(H.height(w,r,state))-h
	return h+(dx*absf(d.x) if absf(dx)<=H.MAX_WALK_RISE else 0.0)+(dy*absf(d.y) if absf(dy)<=H.MAX_WALK_RISE else 0.0)
func old_clear(w,f:Vector3,t:Vector3)->bool:
	if not H.enabled(w):return true
	var start:=H.cell(Vector2(f.x,f.y));var finish:=H.cell(Vector2(t.x,t.y))
	if start==finish:return true
	var count:=maxi(1,ceili(Vector2(t.x-f.x,t.y-f.y).length()/8.0));var prev:=start
	var af:=f+Vector3(0,0,old_sample(w,Vector2(f.x,f.y)))
	var at:=t+Vector3(0,0,old_sample(w,Vector2(t.x,t.y)))
	for i in range(1,count+1):
		var p:=af.lerp(at,float(i)/float(count));var q:=H.cell(Vector2(p.x,p.y))
		if q==prev:continue
		var edge:=absi(H.height(w,prev)-H.height(w,q))<=H.MAX_WALK_RISE
		if is_zero_approx(f.z) and is_zero_approx(t.z):
			if not edge:return false
		elif f.z>=0 and t.z>=0 and p.z+0.001<float(H.height(w,q)):return false
		elif f.z<=0 and t.z<=0 and not edge:return false
		prev=q
	return true
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	check(H.enabled(w),"real heightfield")
	var rng:=RandomNumberGenerator.new();rng.seed=120010
	var points:Array[Vector2]=[];var segments:Array=[]
	for i in range(12000):
		var p:=Vector2(rng.randf_range(-20,w.map_width*32+20),rng.randf_range(-20,w.map_height*32+20))
		points.append(p)
		if i<3000:
			var z:float=[0.0,0.0,12.0,-10.0][i%4]
			segments.append([Vector3(p.x,p.y,z),Vector3(p.x+rng.randf_range(-100,100),p.y+rng.randf_range(-100,100),z)])
	var before:=Time.get_ticks_usec();var expected:Array=[]
	for p in points:expected.append(old_sample(w,p))
	var old_us:=Time.get_ticks_usec()-before;before=Time.get_ticks_usec();var actual:Array=[]
	for p in points:actual.append(H.sample(w,p))
	var new_us:=Time.get_ticks_usec()-before
	check(expected==actual,"12000 original support samples exactly equal")
	var same:=true
	for s in segments:
		if old_clear(w,s[0],s[1])!=H.clear_segment(w,s[0],s[1]):same=false;break
	check(same,"3000 ground and vertical swept queries exactly equal")
	var edits:Dictionary=w.totals.duplicate(true);edits.surface_height_edits={}
	var edit_cell:=Vector2i(-1,-1)
	for y in range(w.map_height):
		for x in range(w.map_width):
			var p:=Vector2i(x,y)
			if H.height(w,p)>=8:edit_cell=p;break
		if edit_cell.x>=0:break
	check(edit_cell.x>=0,"nonflat cell for detached restore query")
	if edit_cell.x>=0:
		edits.surface_height_edits[w.key(edit_cell)]=H.height(w,edit_cell)-8
		var p:=Vector2(edit_cell)*32.0+Vector2(5,7)
		check(H.sample(w,p,edits)==old_sample(w,p,edits) and H.height(w,edit_cell,edits)==H.height(w,edit_cell)-8,"detached terrain edits remain authoritative")
	print("HEIGHT_QUERY_BENCH samples=",points.size()," old_us=",old_us," new_us=",new_us)
	var p:=site(g)
	check(p.x>=0,"legal platform site")
	if p.x>=0:
		var rect:=Rect2i(p-Vector2i.ONE*3,Vector2i.ONE*7)
		check(B.platform_cells(w,rect).is_empty(),"empty local platform index")
		var bag=T.bag(w,T.PLAYER)
		bag.add("ECO_PLANK",50);bag.add("ECO_STONE",50);w.trainers[T.PLAYER].bag=bag.snapshot()
		check(E.complete(w,g.player_equipment,g.player_survival,"build_platform").ok,"paid platform")
		var platform:=install(g,"PLATFORM",p,p+Vector2i.DOWN)
		check(not platform.is_empty() and B.platform_cells(w,rect)==[p],"platform appears in live spatial query")
		check(stand(g,p+Vector2i.DOWN) and B.operate(w,g.player_survival,platform,g.cell,"pack") and B.platform_cells(w,rect).is_empty(),"removal invalidates exact spatial query")
	root.remove_child(g);g.free();result()
