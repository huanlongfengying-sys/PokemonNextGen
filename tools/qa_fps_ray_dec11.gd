extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Entities=preload("res://runtime/ecology/ecology_entities.gd")
const E=preload("res://runtime/ecology/ecology_environment.gd")
func _initialize():call_deferred("run")
static func old_sight_clear(w,from:Vector3,to:Vector3)->bool:
	# Ray samples at <=8px. Foliage/solid trunk occludes only below its
	# actual cover height. Do not treat the observer's or target's own cell
	# as an intervening obstacle; endpoint concealment is checked separately.
	var count:=maxi(1,ceili(from.distance_to(to)/8.0))
	var start:=Vector2i(roundi(from.x/32.0),roundi(from.y/32.0))
	var finish:=Vector2i(roundi(to.x/32.0),roundi(to.y/32.0))
	var absolute_from:=Entities.Heightfield.absolute(w,from);var absolute_to:=Entities.Heightfield.absolute(w,to)
	for i in range(1,count):
		var p:=absolute_from.lerp(absolute_to,float(i)/count)
		var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
		p.z-=Entities.Heightfield.sample(w,Vector2(p.x,p.y))
		if Entities.Heightfield.enabled(w) and p.z< -0.05:return false
		if cell==start or cell==finish: continue
		var r:Dictionary=w.resources.get(w.resource_at(cell),{})
		match r.get("kind",""):
			"tree":
				if Entities.solid(r):
					var t:=Entities.trunk(r)
					if p.z<t.z*2 and absf(p.x-cell.x*32.0)<t.x+2 and absf(p.y-cell.y*32.0)<t.y+2: return false
			"rock","log","ore","vine":
				if Entities.solid(r) and p.z<Entities.trunk(r).z*2: return false
			"shrub","moss","reed":
				if r.has("environment"):
					if r.stock>0 and p.z<Entities.cover_geometry(r).y and absf(p.x-cell.x*32.0)<Entities.cover_geometry(r).x*0.5: return false
				elif p.z<38: return false
			"grass":
				if r.has("environment"):
					if r.stock>0 and p.z<Entities.cover_geometry(r).y and absf(p.x-cell.x*32.0)<Entities.cover_geometry(r).x*0.5: return false
				elif p.z<18: return false
		# Broad crown foliage occupies more than the single trunk cell.
		for root:Vector2i in w.crown_roots(cell):
			if root==start or root==finish: continue
			var tree:Dictionary=w.resources.get(w.resource_at(root),{})
			if tree.get("kind")!="tree" or not Entities.solid(tree): continue
			if tree.has("environment") and not tree.environment.get("legacy_geometry",false):
				var h:=Entities.height(tree); var span:=Entities.width(tree)
				var rel:=p-Vector3(root.x*32.0,root.y*32.0,h*0.72)
				if pow(rel.x/(span*0.42),2)+pow(rel.y/(span*0.21),2)+pow(rel.z/(h*0.23),2)<1.0: return false
				continue
			var scale:float=[2.0,2.5,3.0][int(str(tree.id).get_slice(":",1))%3]
			var relative:=p-Vector3(root.x*32.0,root.y*32.0,46.0*scale)
			if pow(relative.x/(25.0*scale),2)+pow(relative.y/(12.0*scale),2)+pow(relative.z/(17.0*scale),2)<1.0: return false
	return true

func run():
	var w:=S.create_at_epoch("7,5",720*96)
	if w==null:quit(2);return
	var rng:=RandomNumberGenerator.new();rng.seed=188231
	var rays:Array=[]
	for i in range(2800):
		var x:=rng.randi_range(0,w.map_width-1)*32.0+rng.randf_range(-16,16)
		var y:=rng.randi_range(0,w.map_height-1)*32.0+rng.randf_range(-16,16)
		var a:=Vector3(x,y,rng.randf_range(0,120))
		var b:=a+Vector3(rng.randf_range(-900,900),rng.randf_range(-900,900),rng.randf_range(-100,100))
		rays.append([a,b])
	var count:=0
	for r in w.resources.values():
		if r.kind not in ["tree","grass","rock","reed","shrub","ore","log","moss","vine"]:continue
		var c:Vector2i=w.pos(r.cell)
		for z in [0.0,12.0,36.0,64.0,120.0]:
			rays.append([Vector3(c.x*32.0-80,c.y*32.0+3,z),Vector3(c.x*32.0+80,c.y*32.0-3,z)])
			rays.append([Vector3(c.x*32.0+8,c.y*32.0-80,z),Vector3(c.x*32.0-8,c.y*32.0+80,z+12.0)])
		count+=1
		if count>=160:break
	var baseline:Dictionary=w.snapshot()
	var mismatch:=0;var clear:=0;var blocked:=0;var old_us:=0;var new_us:=0
	for pass_index in range(2):
		for ray in rays:
			var a:Vector3=ray[0];var b:Vector3=ray[1];var before:bool;var after:bool
			if pass_index==0:
				var t:=Time.get_ticks_usec();before=old_sight_clear(w,a,b);old_us+=Time.get_ticks_usec()-t
				t=Time.get_ticks_usec();after=E.sight_clear(w,a,b);new_us+=Time.get_ticks_usec()-t
			else:
				var t:=Time.get_ticks_usec();after=E.sight_clear(w,a,b);new_us+=Time.get_ticks_usec()-t
				t=Time.get_ticks_usec();before=old_sight_clear(w,a,b);old_us+=Time.get_ticks_usec()-t
			if before!=after:mismatch+=1
			clear+=int(before);blocked+=int(not before)
	var same:bool=baseline==w.snapshot()
	print("RAY_RESULT ",JSON.stringify({"rays":rays.size()*2,"clear":clear,"blocked":blocked,"mismatch":mismatch,"old_us":old_us,"new_us":new_us,"same_snapshot":same}))
	quit(0 if mismatch==0 and clear>0 and blocked>0 and same else 1)
