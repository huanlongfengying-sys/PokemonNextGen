extends "res://tools/qa_environment049.gd"
const H=preload("res://runtime/ecology/ecology_habitats053.gd")
func next_audit(w:W)->bool:
	return H.valid(w,w.resources,w.water_cells,w.totals,w.environment_enabled,w.soil,w.caves)
func generation()->void:
	var w:=world()
	var counts:Dictionary={}
	for r in w.resources.values():
		if r.kind not in H.KINDS: continue
		counts[r.kind]=int(counts.get(r.kind,0))+1
	check(w.initialized and counts.size()==8 and counts.values().all(func(n):return n>0),"all 8 new actual entity classes generated")
	print("COUNTS ",counts)
	check(next_audit(w) and clone(w)!=null,"new resource owner, cave owner and stock ledger roundtrip")
	var n:=w.resources.size(); var cs:=w.caves.size()
	H.install(w)
	check(w.resources.size()==n and w.caves.size()==cs,"one-time generation idempotent")
	var copy:=clone(w)
	if copy!=null:
		var s:Dictionary=w.snapshot(); var r:=first(w,"litter")
		s.resources[r.id].stock-=1
		check(not copy.restore(s),"forged litter stock rejected")
		s=w.snapshot(); s.totals.erase("habitats053")
		check(not copy.restore(s),"missing install marker rejected")
		s=w.snapshot(); r=first(w,"roots"); s.resources[r.id].host="fake"
		check(not copy.restore(s),"unbound roots rejected")
		s=w.snapshot(); r=first(w,"hollow"); s.caves[r.cave].host="fake"
		check(not copy.restore(s),"unbound hollow cave rejected")
func cycle()->void:
	var w:=fixture(); var litter:=first(w,"litter"); var humus:Dictionary={}
	for r in w.resources.values():
		if r.kind=="humus" and r.host==litter.id: humus=r; break
	check(not humus.is_empty(),"real linked litter/humus pair")
	if humus.is_empty(): return
	var host:Dictionary=w.resources[litter.host]
	var root:=E.soil_at(w,w.pos(litter.cell)); root.moisture=90
	var hs:=E.soil_at(w,w.pos(humus.cell)); hs.moisture=0
	var old_leaf:int=host.stock; var old_litter:int=litter.stock; var old_humus:int=humus.stock
	w.minute=720; H.hourly(w)
	check(host.stock==old_leaf-1 and litter.stock==old_litter and humus.stock==old_humus+1,"tree debit -> litter -> humus one-for-one")
	hs.moisture=90; hs.fertility=50
	w.minute=1080; H.hourly(w)
	check(hs.fertility==52,"humus contributes real soil fertility")
	var rr:=first(w,"roots"); var parent:Dictionary=w.resources[rr.host]
	var source:=E.soil_at(w,w.pos(rr.cell)); var dest:=E.soil_at(w,w.pos(parent.cell))
	source.moisture=90; dest.moisture=20
	w.minute=1440; H.hourly(w)
	check(source.moisture==89 and dest.moisture==21,"root transfers one unit of existing soil moisture")
	check(next_audit(w) and clone(w)!=null,"decomposition and root transfer restore")
func ground()->void:
	for kind in ["mud","sand","litter"]:
		var w:=fixture(); var r:=first(w,kind); var p:=w.pos(r.cell)
		var a:=animal(w,"RATTATA",p)
		check(not a.is_empty() and w.pos(a.cell)==p,kind+" actual physical surface")
		if a.is_empty() or w.pos(a.cell)!=p: continue
		var soil:=E.soil_at(w,p); soil.moisture=60 if kind=="mud" else 20
		a.cleanliness=50.0; a.energy=30.0; a.stress=20.0
		if kind=="litter":
			check(H.work(w,a,r,"rest") and a.energy>30.0,"litter physical rest restores energy")
		else:
			a.energy=70
			var old:int=soil.moisture
			check(H.speed_factor(w,a)<1.0 and H.work(w,a,r,"bath") and a.stress<20.0 and (soil.moisture==old-1 if kind=="mud" else a.cleanliness>50.0),kind+" movement drag and real bath")
		check(not H.work(w,a,r,"rest" if kind=="litter" else "bath"),kind+" same tick replay refused")
		var before:int=r.environment.trampled; E.step(w,a)
		check(r.environment.trampled>before,kind+" physical step records footprint pressure")
		check(clone(w)!=null,kind+" real changes persist")
func plants()->void:
	var w:=fixture(); var r:=first(w,"roots"); var a:=near_actor(w,r,"RATTATA")
	check(not a.is_empty(),"root feeder physically adjacent")
	if not a.is_empty():
		a.hunger=50.0; var n:int=r.stock
		check(H.work(w,a,r,"eat") and r.stock==n-1 and a.hunger<50.0,"root consumption debits actual host-linked stock")
	var b:=first(w,"bamboo"); var g:=near_actor(w,b,"CATERPIE")
	check(w.Entities.solid(b) and not w.walkable(w.pos(b.cell)),"bamboo has physical collision")
	if not g.is_empty():
		g.hunger=50.0; var n:int=b.stock
		check(H.work(w,g,b,"eat") and b.stock==n-1 and g.hunger<50.0,"bamboo leaf food actual debit")
	w=fixture(); var found:=false
	for stem in w.resources.values():
		if stem.kind!="bamboo": continue
		for d in w.DIRS:
			var p:=w.pos(stem.cell)-d; var q:=w.pos(stem.cell)+d
			if not w.walkable(p) or not w.walkable(q): continue
			var actor:=animal(w,"CATERPIE",p)
			if actor.is_empty(): continue
			if w.Motor.queue_terrain(w,actor,q,"rock_climb",stem.id):
				found=true
				for i in range(240):
					if not actor.has("rt_space") or w.Motor.point3(w,actor).z>0.1: break
					w.Motor.advance_space(w,actor)
				check(actor.has("rt_space") and w.Motor.point3(w,actor).z>0 and clone(w)!=null,"bamboo actual altitude and mid-climb reload")
				check(settle(w,actor) and w.pos(actor.cell)==q and actor.energy<100.0,"bamboo actual climb exit")
				break
			w.animals.erase(actor.uid)
		if found: break
	check(found,"legal bamboo climb exists")
	w=fixture(); b=first(w,"bamboo"); var rodent:=near_actor(w,b,"RATICATE")
	if rodent.is_empty(): check(false,"carrier exists"); return
	var old:int=b.stock
	check(w.Materials.pick(w,rodent,b,"branch") and b.stock==old-1 and rodent.material_carry.source==b.id,"bamboo uses original physical material owner")
	check(next_audit(w) and clone(w)!=null,"new food/material and collision persist")
func hollow()->void:
	var w:=fixture(); var r:=first(w,"hollow"); var c:Dictionary=w.caves[r.cave]; var p:=w.pos(r.cell)
	var a:=animal(w,"RATTATA",p)
	check(not a.is_empty() and c.kind=="hollow" and c.portals.size()==2 and w.Rodents.compatible_home(w,a,c),"real hollow compatible with rodent home")
	if a.is_empty(): return
	check(H.work(w,a,r,"hollow") and a.has("underground") and not w.visible_body(a),"physical portal enters same cave owner")
	if not a.has("underground"): return
	var rest:=w.Rodents.room_goal(w,a,c,"rest")
	for i in range(20):
		if w.pos(a.underground.cell)==rest: break
		w.Caves.request_move(w,a,rest); settle(w,a)
	check(w.pos(a.underground.cell)==rest and w.Caves.tile(c,rest).room=="rest","actual movement to hollow rest room")
	a.energy=20.0; w.Caves.tick_actor(w,a)
	check(a.energy>20.0 and a.activity=="sleep","hollow rest uses native biological recovery")
	check(clone(w)!=null,"hollow occupant roundtrip")
	var mouth:=w.pos(c.portals[1].inside)
	for i in range(20):
		if w.pos(a.underground.cell)==mouth: break
		w.Caves.request_move(w,a,mouth); settle(w,a)
	check(w.Caves.leave(w,a,1) and not a.has("underground") and w.pos(a.cell)==w.pos(c.portals[1].surface),"real alternate hollow exit")
func floating()->void:
	var w:=fixture()
	var found:=false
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
					a.hunger=32.0
					if not w.Motor.queue_terrain(w,a,q,"swim"):
						w.animals.erase(a.uid); continue
					var old:int=r.stock
					if "--trace" in OS.get_cmdline_user_args():print("QUEUED ",r.id," ",p," -> ",q)
					for i in range(4800):
						if not a.has("rt_space") or r.stock<old: break
						w.Motor.advance_space(w,a)
					if r.stock==old:
						w.animals.erase(a.uid); continue
					found=true
					check(a.hunger<32.0 and r.stock==old-1 and a.has("rt_space"),"floating food actual moving body contact")
					check(clone(w)!=null and settle(w,a) and w.pos(a.cell)==q,"floating contact restores and exits")
					break
				if found: break
			if found: break
		if found: break
	check(found,"reachable floating plant in real water crossing")
func _initialize()->void:
	if "--floating-only" not in OS.get_cmdline_user_args():generation(); cycle(); ground(); plants(); hollow()
	floating()
	print("ENV053 ",checks," failed=",failed)
	quit(1 if failed else 0)
