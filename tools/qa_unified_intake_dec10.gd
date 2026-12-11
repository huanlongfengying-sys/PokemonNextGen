extends "res://tools/qa_habitat_migration_dec09.gd"
func run():
	var w:=S.create_at_epoch("7,5",720*96)
	if w==null:quit(2);return
	# This region's ordinary founders may not include a flower-feeder or
	# aquatic grazer; create actual compatible bodies on generated terrain.
	for r in w.resources.values():
		if r.kind!="flower" or r.stock<=0:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if not w.walkable(q):continue
			if w.spawn("BUTTERFREE",q,"FEMALE",false,[],true)!="":break
		break
	for r in w.resources.values():
		if r.kind!="aquatic" or r.stock<=0:continue
		if w.spawn("MAGIKARP",w.pos(r.cell),"FEMALE",false,[],true)!="":break
	var base:Dictionary=w.snapshot()
	var tested:Dictionary={}
	for kind in ["grass","tree","seed","flower","fruit","aquatic","water"]:
		var region:="7,5"
		if kind=="water":
			# The drinking positive case must be actual freshwater, not
			# the marine basin encountered first in the coastal fixture.
			region="0,6";w=S.create_at_epoch(region,720*96)
			if w==null:ck(false,"freshwater region");quit(1);return
			base=w.snapshot()
		var choice:Dictionary={}
		for a in w.animals.values():
			if not a.alive or a.is_egg or a.hp<=0:continue
			if kind=="water" and w.Profiles.aquatic_resident(a):continue
			for r in w.resources.values():
				if r.kind=="water" and kind=="water" and r.stock>0 and r.environment.get("water_medium","fresh")=="fresh":
					choice={"uid":a.uid,"rid":r.id};break
				var f:=C.food_row(base,a,r,true,kind!="fruit")
				if not f.is_empty() and f.kind==kind and f.stock>0:
					choice={"uid":a.uid,"rid":r.id};break
			if not choice.is_empty():break
		ck(not choice.is_empty(),kind+": actual generated food and compatible actor")
		if choice.is_empty():continue
		var s:Dictionary=base.duplicate(true);var l:=C.Ledger.new(s,region);l.load_identity()
		var a:Dictionary=w.animals[choice.uid];var b:Dictionary=s.animals[choice.uid]
		var r:Dictionary=w.resources[choice.rid];var t:Dictionary=s.resources[choice.rid]
		a.hunger=85.0;b.hunger=85.0;a.thirst=85.0;b.thirst=85.0
		var old:int=int(r.environment.products.fruit) if kind=="fruit" else int(r.stock)
		var n:int=w.SpecialFood.water_debit(w,a,r) if kind=="water" else w.SpecialFood.ordinary_debit(w,a,r,kind)
		var paid:bool=false
		if kind=="water":paid=w.SpecialFood.water_debit(l,b,t)>0
		else:paid=C.eat(s,b,{},C.index(s),l,t.id,kind!="fruit")
		var left:int=int(r.environment.products.fruit) if kind=="fruit" else int(r.stock)
		var other:int=int(t.environment.products.fruit) if kind=="fruit" else int(t.stock)
		ck(n>0 and paid and old-left==n and left==other,kind+": exact same finite stock debit")
		ck(is_equal_approx(a.hunger,b.hunger) and is_equal_approx(a.thirst,b.thirst) and int(a.exp)==int(b.exp) and int(a.get("digestive_residue",0))==int(b.get("digestive_residue",0)),kind+": identical hunger, thirst, EXP and residue")
		tested[kind]={"amount":n,"hunger":a.hunger,"thirst":a.thirst,"stock":left}
		# Keep the next case on identical initial data, not accumulated meals.
		w.animals[choice.uid]=base.animals[choice.uid].duplicate(true)
		w.resources[choice.rid]=base.resources[choice.rid].duplicate(true)
		w.totals=base.totals.duplicate(true)
	print("UNIFIED_INTAKE ",JSON.stringify({"checks":checks,"failures":failures,"tested":tested}))
	quit(0 if failures.is_empty() else 1)
