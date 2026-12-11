extends "res://tools/qa_habitat_specialists_dec09.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
func mark(id:int,ok:bool,msg:String)->void:ck(ok,"BUG%03d "%id+msg)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,720*96)
	if w==null:quit(2);return
	var c:Dictionary={};var rodent:Dictionary={}
	for cave in w.caves.values():
		if cave.kind!="burrow":continue
		rodent=nearby(w,"RATTATA",w.pos(cave.portals[0].surface),"MALE")
		if not rodent.is_empty():c=cave;break
	ck(not c.is_empty(),"generated burrow and resident")
	if not c.is_empty():
		condition(rodent)
		var src:Dictionary={};var site:=Vector2i(-1,-1)
		for r in w.resources.values():
			if r.kind!="seed" or r.stock<=0:continue
			var sites:Array=w.resource_cells(rodent,r,false)
			if sites.is_empty():continue
			src=r;site=sites[0];break
		ck(not src.is_empty(),"generated seed resource")
		if not src.is_empty():
			rodent.cell=w.xy(site);rodent.erase("rt_position")
			var stock:int=src.stock
			for i in range(100):
				if rodent.has("cave_food"):break
				w.Caves.collect_supply(w,rodent,{"id":src.id,"goal":site})
				for j in range(120):
					if rodent.has("rt_walk"):w.Motor.advance_walk(w,rodent)
					elif rodent.has("rt_space"):w.Motor.advance_space(w,rodent)
					else:break
			ck(rodent.has("cave_food") and src.stock==stock-1,"paid carried seed")
			if rodent.has("cave_food"):
				rodent.cell=c.portals[0].surface.duplicate();rodent.erase("rt_position")
				ck(w.Caves.enter(w,rodent,c.id,0),"actual entrance")
				if rodent.has("underground"):
					var start:=w.pos(rodent.underground.cell);var storage:=Vector2i(-1,-1)
					for k in c.tiles:
						if c.tiles[k].room=="storage" and not w.Caves.actor_path(w,c,rodent,start,w.Caves.point(k)).is_empty():storage=w.Caves.point(k);break
					ck(storage.x>=0,"actual connected storage floor")
					if storage.x>=0:
						rodent.underground.cell=w.xy(storage)
						var before:int=c.cache.size()
						var ghost:=rodent.duplicate(true)
						var ok:bool=w.Caves.deposit(w,ghost)
						mark(84,not ok and c.cache.size()==before and rodent.has("cave_food"),"canonical carried supply cannot be deposited by stale body")
						if ok:c.cache.pop_back()
						ck(w.Caves.deposit(w,rodent),"original packet deposited")
						var count:int=c.cache.size()
						rodent.hunger=0.0
						var consumed:bool=w.Caves.eat_cache(w,rodent)
						mark(85,not consumed and c.cache.size()==count,"sated resident does not waste cache")
						if not consumed:
							rodent.hunger=80.0
							ck(w.Caves.eat_cache(w,rodent) and rodent.hunger<80.0 and c.cache.size()==count-1,"legitimate cache food intake")
	id="0,6";w=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	c={}
	for cave in w.caves.values():
		w.Caves.seep(w,cave)
		if int(cave.get("seep_stock",0))>0 and not cave.has("river"):c=cave;break
	ck(not c.is_empty(),"naturally sourced seep without river")
	if not c.is_empty():
		var human:=nearby(w,"HUMAN",w.pos(c.portals[0].surface),"MALE")
		ck(not human.is_empty(),"native cave human")
		if not human.is_empty():
			human.cell=c.portals[0].surface.duplicate();human.erase("rt_position")
			human.underground={"cave":c.id,"cell":c.portals[0].inside.duplicate(),"entry":0,"since":w.minute,"intent":"shelter"}
			human.thirst=80.0;human.hunger=0.0;human.energy=100.0;human.human_due=w.minute
			var before:int=c.seep_stock
			H.cave_execute(w,human)
			mark(86,human.thirst<80.0 and int(c.seep_stock)<before and human.has("underground"),"thirsty underground human uses natural seep")
			if not human.has("underground"):human.underground={"cave":c.id,"cell":c.portals[0].inside.duplicate(),"entry":0,"since":w.minute,"intent":"shelter"}
			w.Caves.river_flow(w,c)
			ck(c.has("river") and c.river.stock>0,"real generated river transfers water")
			if c.has("river"):
				var bed:Vector2i=Vector2i.ZERO
				for k in c.river.cells:
					if int(c.river.cells[k])==2:bed=w.Caves.point(k);break
				var fish:Dictionary={}
				for p in w.water_cells.values():
					var q:Vector2i=w.pos(p)
					if not w.Entities.liquid_at(w,q):continue
					var uid:String=w.spawn("MAGIKARP",q,"MALE",false,[],true)
					if uid!="":fish=w.animals[uid];break
				ck(not fish.is_empty() and bed!=Vector2i.ZERO,"real aquatic species and deep river bed")
				if not fish.is_empty() and bed!=Vector2i.ZERO:
					ck(w.Caves.river_passable(c,fish,bed),"wet river is aquatic route")
					# Return the actual water to its supplying basin, no stock creation.
					w.resources[c.river.source].stock+=int(c.river.stock);c.river.stock=0
					mark(87,not w.Caves.river_passable(c,fish,bed),"dry river bed does not admit swimming")
				if not fish.is_empty():
					# Original aquatic source pose, then native cave-local context.
					var wet:Vector2i=w.pos(fish.cell)
					w.Waste.intake(w,fish,"meat",200.0)
					var old:int=fish.get("digestive_residue",0)
					ck(old>0,"real residue from intake")
					fish.underground={"cave":c.id,"cell":w.xy(bed),"entry":0,"since":w.minute,"intent":"shelter"}
					var result:bool=w.Waste.deposit(w,fish,true)
					# If no adjacent land, this fixture cannot prove the defect.
					var bank:bool=w.DIRS.any(func(d):return w.walkable(wet+d))
					if bank:mark(89,not result and int(fish.get("digestive_residue",0))==old,"cave swimmer cannot deposit residue on surface anchor")
					else:print("SKIP BUG089 no adjacent surface bank")
			human.hunger=0.0;human.thirst=0.0
			w.Vitals.harm(w,human,100.0)
			ck(human.hp==0 and w.Vitals.valid(human,w.minute),"actual knockout deadline validates")
			var copy:=human.duplicate(true);copy.ko_recover_at=w.minute+100000
			mark(88,not w.Vitals.valid(copy,w.minute),"unbounded future knockout deadline rejected")
	print("BUG100_B18 ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
