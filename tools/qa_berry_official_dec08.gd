extends SceneTree
const B=preload("res://runtime/ecology/ecology_berries.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const I=preload("res://runtime/pokemon_individual.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Items=preload("res://runtime/ecology/ecology_skill_items.gd")
var failed:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("OFFICIAL_BERRY ","PASS " if ok else "FAIL ",label)
func run()->void:
	var defs:=B.rows()
	ck(defs.size()==79 and B.natures.size()==25,"79 species and all 25 actual nature records")
	var canonical:=0;var flavor_count:=0;var za:=0;var estimated:=0
	for id in defs:
		var d:Dictionary=defs[id]
		canonical+=int(d.growth_source=="ORAS")
		flavor_count+=int(d.flavors is Dictionary)
		estimated+=int(str(d.flavor_source).begins_with("PKSA"))
		za+=int(d.has("za_donut_calories"))
		ck(d.nutrition>0 and d.hydration>0 and d.fruit_mass_g>=d.edible_mass_g and d.edible_mass_g>=d.water_g and absf(d.nutrition-d.energy_kcal/0.8)<0.06,"physical nutrition "+id)
	ck(canonical==67 and flavor_count==79 and estimated==12 and za==33,"67 documented and 12 explicitly estimated flavor vectors; 33 ZA game energy rows")
	for id in defs:
		var f:Dictionary=defs[id].flavors
		ck(f.size()==5 and ["spicy","dry","sweet","bitter","sour"].all(func(k):return f.has(k) and f[k]>=0 and f[k]<=40),"complete five-axis flavor "+id)
	var single:=["CHERIBERRY","ASPEARBERRY","PECHABERRY","CHESTOBERRY","RAWSTBERRY"]
	for i in range(25):
		var n:String=I.NATURES[i];var a:Dictionary={"nature":n,"stat_nature":"HARDY","hunger":45.0}
		var positive:int=i/5;var negative:int=i%5
		var ok:=true
		for j in range(5):
			var expected:float=0.0 if positive==negative else float(int(j==positive)-int(j==negative))
			ok=ok and is_equal_approx(B.taste(a,single[j]),expected)
		ck(ok,"nature taste uses born nature "+n)
	var a0:Dictionary={"nature":"ADAMANT","hunger":45.0}
	var preferred:=B.taste_factor(a0,"CHERIBERRY");var disliked:=B.taste_factor(a0,"CHESTOBERRY")
	a0.hunger=100.0
	ck(preferred>1.0 and disliked<1.0 and B.taste_factor(a0,"CHESTOBERRY")>disliked,"preference affects utility without starving animal")
	ck(not B.wild_food("XZ_EDENBERRY") and B.wild_food("ORANBERRY"),"unknown alien fruit excluded from autonomous forage")
	var w:=S.model(S.Atlas.ANCHOR);w.setup()
	var plant:Dictionary={};var at:=Vector2i(-1,-1)
	for r in w.resources.values():
		if B.id_of(r)!="ORANBERRY":continue
		for d in w.DIRS:
			var p:Vector2i=w.pos(r.cell)+d
			if w.walkable(p) and w.resource_at(p)=="":
				plant=r;at=p;break
		if not plant.is_empty():break
	ck(not plant.is_empty(),"actual Oran shrub")
	if plant.is_empty():quit(1);return
	var original:=plant.duplicate(true)
	var e:Dictionary=plant.environment;var soil:Dictionary=w.Entities.soil_at(w,w.pos(plant.cell))
	e.products.fruit=0;e.berry_progress=0;e.berry_wet_hours=0;soil.moisture=80;soil.fertility=90
	var h:int=defs.ORANBERRY.stage_hours
	for i in range(4*h-1):B.hourly(w,plant,soil)
	ck(e.products.fruit==0 and e.berry_progress==15,"no early Oran crop before 16 hours")
	B.hourly(w,plant,soil)
	ck(e.products.fruit==20 and soil.fertility<90,"ORAS wet maximum paid from real soil")
	e.products.fruit=0;e.berry_progress=0;e.berry_wet_hours=0;soil.moisture=30;soil.fertility=90
	for i in range(4*h):B.hourly(w,plant,soil)
	ck(e.products.fruit==4,"dry growth returns official minimum")
	e.products.fruit=0;e.berry_progress=0;e.berry_wet_hours=0;soil.moisture=0
	B.hourly(w,plant,soil)
	ck(e.berry_progress==0 and e.products.fruit==0,"severe drought cannot generate food")
	var legacy:=original.duplicate(true);legacy.environment.erase("berry_timing_v3");legacy.environment.erase("berry_wet_hours")
	legacy.environment.berry_progress=2*int(defs.ORANBERRY.legacy_stage_hours)+3
	ck(B.plant_valid(w,legacy),"old longer growth progress accepted for migration")
	var before:int=legacy.environment.products.fruit
	B.timing(legacy);var progress:int=legacy.environment.berry_progress
	B.timing(legacy)
	ck(progress==roundi((2.0+3.0/float(defs.ORANBERRY.legacy_stage_hours))*h) and legacy.environment.products.fruit==before and legacy.environment.berry_progress==progress,"progress migrated once; actual stock unchanged")
	# Restore plant's real contents so only controlled growth checks alter
	# fixture soil and no fabricated tree species enters the save.
	plant.environment=original.environment
	var uid:String=w.spawn("RATTATA",at,"MALE",false,[],true)
	ck(uid!="","real ecology actor")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid]
	w.Trainer.register(w,w.Trainer.PLAYER,0);w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false)
	a.nature="ADAMANT";a.stat_nature="HARDY";a.hunger=80.0;a.thirst=80.0;a.entertainment=50.0;a.hp=1
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("ORANBERRY",1);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	var prior:int=a.hp
	ck(B.feed_from_bag(w,"ORANBERRY",uid,w.Trainer.PLAYER) and a.hp>prior and a.hunger<80.0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ORANBERRY")==0,"actual Oran meal heals plus nutrition; one bag debit")
	for pair in [["CHERIBERRY","PARALYSIS"],["CHESTOBERRY","SLEEP"],["PECHABERRY","TOXIC"],["RAWSTBERRY","BURN"],["ASPEARBERRY","FROZEN"],["LUMBERRY","POISON"]]:
		var id:String=pair[0];a.status=pair[1];a.status_turns=5;a.hunger=0.0;a.thirst=0.0
		bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add(id,1);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
		ck(B.feed_from_bag(w,id,uid,w.Trainer.PLAYER) and a.status=="NONE" and a.status_turns==0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(id)==0,"canonical status recovery on full stomach "+id)
	a.hunger=80.0;a.thirst=80.0;a.entertainment=50.0
	B.nutrition(w,a,"CHERIBERRY",1)
	ck(a.entertainment>50.0,"liked real fruit raises existing mood")
	a.entertainment=50.0
	B.nutrition(w,a,"CHESTOBERRY",1)
	ck(a.entertainment<50.0,"disliked real fruit lowers existing mood")
	a.energy=50.0
	var paid:=Stamina.spend(a,"TACKLE")
	var clock:Dictionary=a.skill_clock.duplicate(true)
	var moves:Array=a.moves.duplicate(true)
	var energy:float=a.energy;var hunger:float=a.hunger
	ck(not paid.is_empty() and B.medical(w,a,"LEPPABERRY") and is_equal_approx(a.energy,energy+20.0) and a.skill_clock==clock and a.moves==moves and a.hunger==hunger,"Leppa restores actual spent stamina; cooldowns and legacy move fields unchanged")
	a.energy=95.0
	ck(B.medical(w,a,"HOPOBERRY") and a.energy==100.0 and a.skill_clock==clock and a.moves==moves,"Hopo capped at real 100 stamina without cooldown reset")
	a.hunger=0.0;a.thirst=0.0
	bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("HOPOBERRY",1);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	ck(not B.feed_from_bag(w,"HOPOBERRY",uid,w.Trainer.PLAYER) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("HOPOBERRY")==1,"full stamina preserves unused bag fruit")
	a.energy=10.0
	ck(B.feed_from_bag(w,"HOPOBERRY",uid,w.Trainer.PLAYER) and a.energy==25.0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("HOPOBERRY")==0 and a.moves==moves,"native bag use restores stamina exactly once")
	a.held_item="LEPPABERRY";a.energy=21.0
	Items.tick(w,a)
	ck(a.held_item=="LEPPABERRY" and a.energy==21.0,"held berry waits for low stamina")
	a.energy=20.0;Items.tick(w,a);Items.tick(w,a)
	ck(a.held_item=="" and a.energy==40.0 and a.skill_clock==clock and a.moves==moves,"held berry auto-consumes once at low stamina")
	ck(Items.valid_history(w,w.animals,w.events),"actual held stamina receipt validates")
	a.iv.ATTACK=15
	ck(B.medical(w,a,"GKELPSYBERRY") and a.iv.ATTACK==14,"original Hope IV berry uses canonical IV")
	var other:=S.model(S.Atlas.ANCHOR)
	ck(other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"new plant/medical state native save round trip")
	print("OFFICIAL_BERRY_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
