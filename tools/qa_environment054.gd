extends "res://tools/qa_environment053.gd"
const T=preload("res://runtime/ecology/ecology_thermal_tracks.gd")
func room_walk(w:W,a:Dictionary,p:Vector2i)->bool:
	for i in range(40):
		if w.pos(a.underground.cell)==p: return true
		w.Caves.request_move(w,a,p)
		if not settle(w,a): return false
	return false
func roots_support()->void:
	var w:=fixture()
	var r:Dictionary={}
	for n in w.resources.values():
		if n.kind=="roots" and n.has("root_cave"): r=n; break
	check(not r.is_empty(),"linked underground root")
	if r.is_empty(): return
	var c:Dictionary=w.caves[r.root_cave]
	var tile:Dictionary=w.Caves.tile(c,w.pos(r.root_tile))
	var stock:int=r.stock
	w.minute=1440
	w.Caves.decay(w)
	check(tile.stability==99,"hollow weathering is real")
	w.minute=1800
	tile.stability=96
	var s:=E.soil_at(w,w.pos(r.cell)); s.moisture=80
	H.hourly(w)
	check(tile.stability==99 and r.stock==stock-1,"root stock pays structural support")
	var a:=animal(w,"RATTATA",w.pos(c.portals[0].surface))
	if a.is_empty(): check(false,"root feeder spawn"); return
	check(w.Caves.enter(w,a,c.id,0),"root feeder enters real hollow")
	if not a.has("underground"): return
	a.hunger=50.0
	var prior:int=r.stock
	for i in range(20):
		w.Caves.tick_actor(w,a)
		settle(w,a)
		if r.stock<prior: break
	check(r.stock==prior-1 and w.pos(a.underground.cell)==w.pos(r.root_tile) and a.hunger<50.0,"underground animal physically browses same root")
	check(next_audit(w) and clone(w)!=null,"root structural/food balances and reload")
func sand_dig_track()->void:
	var w:=fixture()
	var r:Dictionary={}
	for n in w.resources.values():
		if n.kind=="sand" and w.Caves.clear_surface(w,w.pos(n.cell)): r=n; break
	check(not r.is_empty(),"actual sand excavation site")
	if r.is_empty(): return
	var p:=w.pos(r.cell); var a:Dictionary={}
	for d in w.DIRS:
		if not w.walkable(p+d): continue
		a=animal(w,"RATTATA",p+d)
		if a.is_empty(): continue
		if w.Motor.queue_ground(w,a,p,"crawl") and settle(w,a): break
		w.animals.erase(a.uid); a={}
	check(not a.is_empty() and w.pos(a.cell)==p and r.environment.has("track"),"physical walking leaves species track")
	if a.is_empty(): return
	var t:Dictionary=r.environment.track
	check(t.species==a.species_id and int(t.minute)==w.minute,"track real identity and time")
	check(clone(w)!=null,"footprint persists on reload")
	var snap:=w.snapshot(); snap.resources[r.id].environment.track.minute=w.minute+1
	var cp:=W.new(); cp.environment_enabled=true; cp.caves_enabled=true; cp.rodent_family_enabled=true; cp.bird_family_enabled=true; cp.spatial_motion_enabled=true; cp.size_variation_enabled=true; cp.continuous_ground_enabled=true; cp.continuous_space_enabled=true
	check(not cp.restore(snap),"future forged track rejected")
	var before:int=w.caves.size(); var energy:float=a.energy
	for i in range(6):
		w.Rodents.dig_surface(w,a)
		if i<5: w.minute+=5
	check(w.caves.size()==before+1 and a.has("underground") and w.pos(w.caves[a.underground.cave].portals[0].surface)==p and a.energy<=energy-12.0,"30 minute actual sand dig and entrance")
	check(clone(w)!=null,"sand burrow saves")
	w.minute+=120; H.hourly(w)
	check(not r.environment.has("track"),"track expires with simulation time")
func hide_litter()->void:
	var w:=fixture()
	var r:=first(w,"litter"); var a:=animal(w,"CATERPIE",w.pos(r.cell))
	if a.is_empty(): check(false,"litter actor"); return
	check(w.Habitat.fits_cover(a,r),"actual opacity and small body fit")
	var p:=w.pos(r.cell); var foe:Dictionary={}
	for d in w.DIRS:
		if w.walkable(p+d*3): foe=animal(w,"RATTATA",p+d*3); break
	if foe.is_empty(): check(false,"threat fixture"); return
	w.Defense.alert(w,a,foe.uid,w.pos(foe.cell),"hit")
	for i in range(4):
		w.Defense.tick(w,a)
		settle(w,a)
		if w.Defense.concealed(w,a): break
	check(w.Defense.concealed(w,a) and a.defense.refuge==r.id,"real refuge choice hides in litter")
	check(not w.Defense.detectable(w,w.pos(foe.cell),a) and w.Defense.detectable(w,p,a),"distant hidden, adjacent discoverable")
	check(clone(w)!=null,"hidden state restores")
func float_rest()->void:
	var w:=fixture(); var found:=false
	for r in w.resources.values():
		if r.kind!="floating": continue
		var cell:=w.pos(r.cell)
		for d in w.DIRS:
			for left in range(1,8):
				var p:=cell-d*left
				if not w.walkable(p): continue
				for right in range(1,8):
					var q:=cell+d*right
					if not w.walkable(q): continue
					var a:=animal(w,"RATICATE",p)
					if a.is_empty(): continue
					a.energy=45.0
					if not w.Motor.queue_terrain(w,a,q,"swim"):
						w.animals.erase(a.uid); continue
					for i in range(4800):
						if not a.has("rt_space") or a.rt_space.has("float_site"): break
						w.Motor.advance_space(w,a)
					if not a.get("rt_space",{}).has("float_site"):
						w.animals.erase(a.uid); continue
					found=true
					var pos:Vector3=w.Motor.point3(w,a); var energy:float=a.energy
					w.Motor.advance_space(w,a)
					check(w.Motor.point3(w,a)==pos and a.activity=="rest","actual floating support holds body")
					check(clone(w)!=null,"floating rest restores")
					w.minute+=5; H.float_tick(w,a)
					check(a.energy>energy,"floating rest recovery on clock")
					w.minute+=5
					check(settle(w,a,4800) and w.pos(a.cell)==q,"rest ends and swimmer completes crossing")
					break
				if found: break
			if found: break
		if found: break
	check(found,"natural legal floating rest route exists")
func family_storage()->void:
	var w:=fixture(); var r:=first(w,"hollow"); var c:Dictionary=w.caves[r.cave]
	w.minute=1440
	var female:=animal(w,"RATTATA",w.pos(c.portals[0].surface),"FEMALE")
	var male:=animal(w,"RATTATA",w.pos(c.portals[1].surface),"MALE")
	if female.is_empty() or male.is_empty(): check(false,"two parents spawn"); return
	for a in [female,male]:
		a.age=w.Reproduction.ready_age(a); a.stage_age=a.age; a.hunger=0.0; a.thirst=0.0; a.stress=0.0; a.social=0.0
		for k in a.contest: a.contest[k]=200
	check(w.Caves.enter(w,female,c.id,0) and room_walk(w,female,Vector2i(3,4)),"female walks to nursery")
	check(w.Caves.enter(w,male,c.id,1) and room_walk(w,male,Vector2i(4,4)),"male walks to nursery")
	if not female.has("underground") or not male.has("underground"): return
	c.owner=female.uid
	for i in range(4):
		w.minute+=5; w.Rodents.mate_tick(w,female,c)
	var egg:Dictionary={}
	for a in w.animals.values():
		if a.is_egg and a.parents.has(female.uid) and a.parents.has(male.uid): egg=a; break
	check(not egg.is_empty() and egg.underground.cave==c.id,"mutual courtship creates real egg in hollow")
	if egg.is_empty(): return
	for i in range(int(w.RULES.egg_minutes)/5):
		w.minute+=5; egg.age+=5; egg.stage_age+=5; w.Caves.tick_actor(w,egg)
	check(not egg.is_egg and w.Rodents.dependent(egg),"hatch in hollow")
	check(room_walk(w,female,w.pos(c.portals[0].inside)) and w.Caves.leave(w,female,0),"mother exits hollow")
	var source:Dictionary={}
	for n in w.resources.values():
		if n.kind=="seed" and n.stock>=3: source=n; break
	if source.is_empty(): check(false,"seed source"); return
	var sites:Array=w.resource_cells(female,source,false)
	if sites.is_empty(): check(false,"seed contact site"); return
	var site:Vector2i=sites[0]; var initial:int=source.stock
	# Real journey, no relocated actor or injected packet.
	for i in range(80):
		w.Caves.collect_supply(w,female,{"id":source.id,"goal":site})
		settle(w,female)
		if female.has("cave_food"): break
	check(female.has("cave_food") and source.stock==initial-1,"real seed collected from world")
	if not female.has("cave_food"): return
	for i in range(100):
		w.Rodents.approach_home(w,female,c.id); settle(w,female)
		if female.has("underground"): break
		w.minute+=5
	print("RETURN ",female.cell," energy=",female.energy," job=",female.get("rt_walk",{})," retry=",female.get("burrow_retry",0)," pos=",female.get("rt_position",[])," minute=",w.minute)
	check(female.has("underground"),"carrier returns to same hollow")
	if not female.has("underground"): return
	var dest:=w.Rodents.room_goal(w,female,c,"storage")
	check(room_walk(w,female,dest) and w.Caves.deposit(w,female) and c.cache.size()==1,"storage room receives real seed")
	female.hunger=50.0
	check(w.Caves.eat_cache(w,female) and c.cache.is_empty() and female.hunger<50.0,"stored food consumed once")
	check(clone(w)!=null,"hollow family and storage ledger persists")
func thermal_dive()->void:
	var w:=fixture(); var a:=near_actor(w,first(w,"sand"),"CATERPIE")
	if not a.is_empty():
		w.minute=1440
		var ideal:=T.optimum(a)
		for i in range(40): T.tick(w,a)
		check(a.body_temperature<ideal-5.0 and T.speed(a)<1.0,"ambient cooling changes actual locomotion")
		check(clone(w)!=null,"body temperature persists")
		var before:float=a.body_temperature
		w.minute=2160
		for i in range(40): T.tick(w,a)
		check(a.body_temperature>before,"daytime warming")
	w=fixture(); var found:=false
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			var swimmer:=animal(w,"RATICATE",p)
			if swimmer.is_empty(): continue
			if not w.Motor.queue_dive(w,swimmer,p+d*2):
				w.animals.erase(swimmer.uid); continue
			for i in range(3600):
				if T.submerged(w,swimmer) or not swimmer.has("rt_space"): break
				w.Motor.advance_space(w,swimmer)
			if not T.submerged(w,swimmer):
				w.animals.erase(swimmer.uid); continue
			found=true
			check(not w.Defense.detectable(w,p,swimmer) and w.visible_body(swimmer),"underwater concealed but not removed from physical world")
			check(clone(w)!=null,"submerged physical position reloads")
			check(settle(w,swimmer,4800) and w.Defense.detectable(w,p,swimmer),"visibility returns at surface")
			break
		if found: break
	check(found,"actual legal dive reaches concealment depth")
func _initialize()->void:
	roots_support(); sand_dig_track(); hide_litter(); float_rest(); family_storage(); thermal_dive()
	print("ENV054 ",checks," failed=",failed)
	quit(1 if failed else 0)
