extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
const B=preload("res://runtime/ecology/ecology_water_basins.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
var failures:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("FINAL_RIVER ","PASS " if ok else "FAIL ",label)
func state_at(s:Dictionary,id:String)->Dictionary:
	return s.ecology if s.regional_world.active==id else S.decode(s.regional_world.dormant[id])
func run()->void:
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.size()<2 or rows[0].revision!=919 or rows[1].revision!=918:quit(2);return
	var s:Dictionary=rows[0].state;var old:Dictionary=rows[1].state;var ids:Array=s.regional_world.dormant.keys();ids.append(s.regional_world.active);ids.sort()
	var mouths:Dictionary={};var total_fresh:=0;var total_sea:=0;var changed:=0;var added_area:=0
	var fixed:Dictionary={"2,0":true,"2,1":true,"5,2":true,"6,1":true}
	for id in ids:
		var a:=state_at(s,id);var w:=S.model(id);var fresh:=0;var sea:=0;var wet:Dictionary={}
		for r in B.rows(w,a.resources):
			if r.environment.water_medium=="marine":sea+=1;continue
			fresh+=1
			for k in r.environment.basin_cells:wet[k]=a.water_cells[k]
		total_fresh+=fresh;total_sea+=sea
		ck(fresh<=1 and B.valid(w,a.resources,a.water_cells,true),"canonical connected freshwater: "+id)
		for d in w.DIRS:
			var f:=C.border_fraction(id,d)
			if f<0:continue
			var peer:=S.Atlas.neighbor(id,d);var p:=C.boundary(w,d,f)
			mouths[id+">"+peer]={"wet":wet.has(w.key(p)),"fraction":f,"cell":p}
			ck(wet.has(w.key(p)),"actual planned freshwater outlet: "+id+">"+peer)
		if fixed.has(id):
			changed+=1;var prev:=state_at(old,id);added_area+=a.water_cells.size()-prev.water_cells.size()
			var old_cap:int=B.rows(w,prev.resources).reduce(func(v,r):return v+int(r.capacity),0)
			var new_cap:int=B.rows(w,a.resources).reduce(func(v,r):return v+int(r.capacity),0)
			var old_stock:int=B.rows(w,prev.resources).reduce(func(v,r):return v+int(r.stock),0)
			var new_stock:int=B.rows(w,a.resources).reduce(func(v,r):return v+int(r.stock),0)
			ck(old_cap==new_cap and old_stock==new_stock,"unchanged physical volume and actual stock: "+id)
		else:
			ck((a==old.ecology) if id==s.regional_world.active else s.regional_world.dormant[id]==old.regional_world.dormant[id],"unchanged other region: "+id)
	var pairs:=0;var external:=0
	for k in mouths:
		var parts:Array=k.split(">")
		if not parts[1] in ids:external+=1;continue
		var reverse:String=parts[1]+">"+parts[0]
		ck(mouths.has(reverse) and mouths[k].wet and mouths[reverse].wet and is_equal_approx(mouths[k].fraction,mouths[reverse].fraction),"matched physical river boundary: "+k)
		pairs+=1
	var known:=S.known_ids(s.ecology,s.regional_world.dormant)
	for id in fixed:
		var a:=state_at(s,id);var prev:=state_at(old,id);var w:=S.restore_native(id,a,known)
		ck(w!=null,"actual native restored region: "+id)
		if w==null:continue
		var done:=false
		for k in w.water_cells:
			if prev.water_cells.has(k):continue
			var q:Vector2i=w.pos(w.water_cells[k])
			if not w.Entities.liquid_at(w,q):continue
			for d in w.DIRS:
				var start:=q+d
				if not w.Entities.liquid_at(w,start) or w.resource_at(start)!="" or w.resource_at(q)!="":continue
				var uid:String=w.spawn("MAGIKARP",start,"MALE",false,[],false)
				if uid=="":continue
				var fish:Dictionary=w.animals[uid]
				if not w.Motor.queue_ground(w,fish,q,"swim"):w.animals.erase(uid);continue
				var energy:float=fish.energy
				for i in range(360):
					w.advance_realtime(w.Motor.DT)
					if w.pos(fish.cell)==q and not fish.has("rt_walk"):
						done=fish.energy<energy;break
				if done:break
			if done:break
		ck(done,"native paid continuous swimming through a new channel cell: "+id)
	print("FINAL_RIVER_RESULT ",JSON.stringify({"checks":checks,"failed":failures,"regions":ids.size(),"fresh":total_fresh,"marine":total_sea,"mouths":mouths.size(),"paired_directions":pairs,"external_directions":external,"changed":changed,"extra_surface":added_area}))
	quit(0 if failures.is_empty() else 1)
