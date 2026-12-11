extends SceneTree
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
func _initialize()->void:call_deferred("run")
func original(w,origin:Vector2i,radius:int,blocked:Dictionary)->Dictionary:
	var dist:Dictionary={origin:0};var frontier:Array[Vector2i]=[origin];var cursor:=0
	while cursor<frontier.size():
		var cell:Vector2i=frontier[cursor];cursor+=1
		var d:int=dist[cell]
		if d>=radius:continue
		for offset:Vector2i in w.DIRS:
			var n:=cell+offset
			if dist.has(n):continue
			if not w.walkable(n) or n==w.player_obstacle or blocked.has(w.key(n)):continue
			dist[n]=d+1;frontier.push_back(n)
	return dist
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not Dense.prepare(game):root.remove_child(game);game.free();quit(2);return
	var w=game.ecology;var checked:=0;var old_us:=0;var new_us:=0
	var actors:Array=w.animals.values()
	for a in actors:
		if checked>=80:break
		if checked%4!=0:checked+=1;continue
		var blocked:Dictionary=w.ground_blockers(a.uid)
		blocked.merge(w.SpatialMotion.ground_mask(w,a,true),true)
		for radius in [0,1,8,16,24,32]:
			var start:=Time.get_ticks_usec();var expected:Dictionary=original(w,w.pos(a.cell),radius,blocked);old_us+=Time.get_ticks_usec()-start
			start=Time.get_ticks_usec();var actual:Dictionary=Reach.distances(w,w.pos(a.cell),radius,blocked);new_us+=Time.get_ticks_usec()-start
			if expected!=actual:
				print("REACH_MISMATCH ",a.uid," radius=",radius," expected=",expected.size()," actual=",actual.size())
				root.remove_child(game);game.free();quit(1);return
		checked+=1
	print("REACH_CYCLE99 ",JSON.stringify({"population":w.animals.size(),"actors":checked,"queries":checked/4*6,"original_us":old_us,"packed_us":new_us,"equal":true}))
	root.remove_child(game);game.free();quit()
