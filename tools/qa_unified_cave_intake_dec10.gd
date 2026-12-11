extends "res://tools/qa_habitat_specialists_dec09.gd"
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,720*96)
	if w==null:quit(2);return
	var a:Dictionary={};var ore:Dictionary={}
	for r in w.resources.values():
		if r.kind!="ore" or r.stock<=0:continue
		a=nearby(w,"GEODUDE",w.pos(r.cell),"MALE")
		if not a.is_empty():ore=r;break
	ck(not a.is_empty(),"actual generated ore and miner")
	if not a.is_empty():
		condition(a);var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);l.load_identity()
		var b:Dictionary=s.animals[a.uid];var old:int=ore.stock
		var n:int=w.SpecialFood.mineral_surface_debit(w,a,ore)
		var paid:=C.special_debit(s,l,b,{"kind":"mineral","id":ore.id,"source":w.pos(ore.cell)},w.pos(a.cell))
		ck(n>0 and paid.get("amount",0)==n and ore.stock==old-n and ore.stock==l.resources[ore.id].stock,"identical mineral source debit")
		ck(is_equal_approx(a.hunger,b.hunger) and is_equal_approx(a.energy,b.energy) and w.totals.mineral_eaten==l.totals.mineral_eaten,"identical mineral nutrition and mining cost")
		ck(w.SpecialFood.mineral_surface_debit(w,a,ore)==0 and C.special_debit(s,l,b,{"kind":"mineral","id":ore.id,"source":w.pos(ore.cell)},w.pos(b.cell)).is_empty(),"same source minute cannot be debited twice")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"mineral ledger restores")
	var human:Dictionary={"species_id":"HUMAN","hunger":95.0,"thirst":65.0}
	ck(Brain.need_goal(human)=="food" and not C.FoodSearch.water_first(w,human),"human starvation shares critical priority")
	human.hunger=60.0;human.thirst=95.0
	ck(Brain.need_goal(human)=="water" and C.FoodSearch.water_first(w,human),"human dehydration shares critical priority")
	# Use real cave and real connected floor, and a seed actually collected
	# from the generated surface. Controlled starting pose only.
	id="7,5";w=S.create_at_epoch(id,720*96)
	if w==null:quit(2);return
	var c:Dictionary={};var rodent:Dictionary={}
	for cave in w.caves.values():
		if cave.kind!="burrow":continue
		var mouth:=C.Caves.pos(cave.portals[0].surface)
		rodent=nearby(w,"RATTATA",mouth,"MALE")
		if not rodent.is_empty():c=cave;break
	ck(not c.is_empty(),"real cave and rodent")
	if not c.is_empty():
		condition(rodent)
		var src:Dictionary={};var site:=Vector2i(-1,-1)
		for r in w.resources.values():
			if r.kind!="seed" or r.stock<=0:continue
			var sites:Array=w.resource_cells(rodent,r,false)
			if sites.is_empty():continue
			src=r;site=sites[0];break
		ck(not src.is_empty(),"real seed resource")
		if not src.is_empty():
			rodent.cell=w.xy(site);rodent.erase("rt_position")
			var stock:int=src.stock
			# Continuous contact is driven by native motor, never a stock grant.
			for i in range(100):
				if rodent.has("cave_food"):break
				w.Caves.collect_supply(w,rodent,{"id":src.id,"goal":site})
				for j in range(120):
					if rodent.has("rt_walk"):w.Motor.advance_walk(w,rodent)
					elif rodent.has("rt_space"):w.Motor.advance_space(w,rodent)
					else:break
			ck(rodent.has("cave_food") and src.stock==stock-1,"seed packet paid from existing stock")
			if rodent.has("cave_food"):
				rodent.cell=c.portals[0].surface.duplicate();rodent.erase("rt_position")
				ck(w.Caves.enter(w,rodent,c.id,0),"canonical cave entrance")
				if rodent.has("underground"):
					var storage:=Vector2i(-1,-1);var start:=w.pos(rodent.underground.cell)
					for k in c.tiles:
						if c.tiles[k].room=="storage" and not w.Caves.actor_path(w,c,rodent,start,w.Caves.point(k)).is_empty():
							storage=w.Caves.point(k);break
					ck(storage.x>=0,"actual reachable storage")
					if storage.x>=0:
						rodent.underground.cell=w.xy(storage)
						ck(w.Caves.deposit(w,rodent),"packet deposited once")
						rodent.underground.cell=w.xy(start);rodent.hunger=85.0;rodent.thirst=0.0;rodent.energy=100.0
						var s:Dictionary=w.snapshot();ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"baseline cave fixture restores");var l:=C.Ledger.new(s,id);l.load_identity()
						var b:Dictionary=s.animals[rodent.uid];var cache:Dictionary=s.caves[c.id]
						var before:int=cache.cache.size()
						var blocked:=C.cave_supply(s,l,b,1)
						ck(blocked.meals==0 and cache.cache.size()==before,"insufficient action time cannot eat remote cache")
						var route:=w.Caves.actor_path(w,c,rodent,start,storage)
						var result:=C.cave_supply(s,l,b,ceili(float(route.size()-1)*2.0/5.0)*5+5)
						ck(result.meals==1 and cache.cache.size()==before-1 and w.Caves.tile(cache,w.pos(b.underground.cell)).room=="storage","paid arrival before eating cache")
						rodent.underground.cell=w.xy(storage)
						ck(w.Caves.eat_cache(w,rodent) and is_equal_approx(b.hunger,rodent.hunger+maxf(0.0,100.0-float(b.energy))*C.Size.EXERTION_HUNGER),"native and dormant shared seed intake plus actual travel exertion")
						ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"cave packet and paid pose restore")
	print("UNIFIED_CAVE_INTAKE ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
