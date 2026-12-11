extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const B=preload("res://runtime/ecology/ecology_berries.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failed:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("BERRY_QA ","PASS " if ok else "FAIL ",label)
func fruit_sum(resources:Dictionary)->int:
	var n:=0
	for r in resources.values():n+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
	return n
func intent(game,r:Dictionary,kind:String)->void:
	game.player_intent={"kind":kind,"uid":r.id,"point":game.ecology.pos(r.cell),"map":game.map_id,"world":game.ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+10000}
	game.player_intent_tick(0.0)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame;game.set_process(false)
	var w=game.ecology
	var defs:=B.rows();var types:Dictionary={};var art_ok:=0;var item_ok:=0;var nutrition:Dictionary={}
	for id in defs:
		var d:Dictionary=defs[id]
		if not w.individual.catalog.get_record("items",id).is_empty():item_ok+=1
		nutrition[d.nutrition]=true
		var r:Dictionary={"kind":"shrub","environment":{"berry_id":id,"berry_progress":0,"health":100,"products":{"fruit":0}}}
		var ok:=true
		for i in range(5):
			r.environment.berry_progress=i*int(d.stage_hours);r.environment.products.fruit=1 if i==4 else 0
			var im:=B.tree_image(r)
			ok=ok and im!=null and not im.is_empty() and im.get_used_rect().has_area()
		var icon:=B.fruit_image(id)
		if ok and icon!=null and icon.get_used_rect().has_area():art_ok+=1
	ck(defs.size()==79 and item_ok==79,"79 exact edible berry item records")
	ck(art_ok==79,"all 79 varieties have five visible stages and fruit art")
	ck(nutrition.size()>10,"individual nutrition varies by berry")
	for r in w.resources.values():
		if B.is_plant(r):types[B.id_of(r)]=true
	ck(types.size()==79,"main formal map contains all 79 edible berry varieties")
	var saves:=Store.new(Store.FORMAL_PATH).candidates()
	ck(not saves.is_empty(),"existing formal save present")
	if not saves.is_empty():
		var old:Dictionary=saves[0].state.ecology
		var before:=fruit_sum(old.resources);var count:int=old.resources.size()
		var restored:=S.model(S.Atlas.ANCHOR)
		if restored.restore(old):
			ck(restored.resources.size()==count and fruit_sum(restored.resources)==before,"existing save migrates without minting fruit or replacing terrain")
		else:ck(false,"existing save native migration")
		restored=null
	var plant:Dictionary={};var at:=Vector2i(-1,-1)
	for r in w.resources.values():
		if not B.is_plant(r) or r.environment.products.fruit<1:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if w.walkable(q) and w.resource_at(q)=="":
				plant=r;at=q;break
		if not plant.is_empty():break
	ck(not plant.is_empty(),"existing naturally stocked berry plant with free adjacent ground")
	if plant.is_empty():quit(1);return
	var id:=B.id_of(plant);var initial:int=plant.environment.products.fruit
	var prior_bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	var bag_before:int=prior_bag.quantity(id) if prior_bag!=null else 0
	ck(B.harvest(w,plant,at+Vector2i(20,20),w.Trainer.PLAYER,1)=="","remote harvest denied")
	game.cell=at;w.player_obstacle=at
	intent(game,plant,"resource_harvest")
	var drop:Dictionary=w.resources.get(w.resource_at(at),{})
	ck(drop.get("kind")=="berry" and B.id_of(drop)==id and int(drop.get("stock",0))==initial and int(plant.environment.products.fruit)==0,"actual player intent harvest transfers stock to physical berry pile")
	if drop.get("kind")!="berry":quit(1);return
	var after_harvest=w.Trainer.bag(w,w.Trainer.PLAYER)
	ck((after_harvest.quantity(id) if after_harvest!=null else 0)==bag_before,"harvesting does not secretly credit bag")
	var node:=Node2D.new();var sprite:=Sprite2D.new();node.add_child(sprite);root.add_child(node)
	game.ecology_view.configure_berry(drop,sprite,node)
	ck(sprite.visible and sprite.texture!=null,"native scene renders loose berry sprite")
	var saved:Dictionary=w.snapshot()
	var copy:=S.model(S.Atlas.ANCHOR)
	ck(copy.restore(JSON.parse_string(JSON.stringify(saved))),"physical pile and plant stage persist on native reload")
	copy=null
	var bad:Dictionary=w.snapshot();bad.resources[drop.id].berry_id="FORGED_BERRY"
	var rejected:=S.model(S.Atlas.ANCHOR)
	ck(not rejected.restore(bad),"forged berry identity rejected")
	rejected=null
	intent(game,drop,"resource_pickup")
	ck(drop.stock==0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(id)==bag_before+initial,"actual player pickup transfers exact pile count to native bag")
	ck(B.pickup(w,drop,at,w.Trainer.PLAYER)==0,"no duplicate pickup")
	game.ecology_view.configure_berry(drop,sprite,node)
	ck(not sprite.visible,"picked-up ground object disappears visually")
	node.queue_free()
	var actor:Dictionary={};var wildplant:Dictionary={}
	for r in w.resources.values():
		if not B.is_plant(r) or r.environment.products.fruit<1:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if not w.walkable(q) or w.resource_at(q)!="":continue
			var uid:String=w.spawn("RATTATA",q,"MALE",false,[],false)
			if uid!="":
				actor=w.animals[uid];wildplant=r;break
		if not actor.is_empty():break
	ck(not actor.is_empty() and B.eligible(w,actor),"native seed eater present")
	if not actor.is_empty() and B.eligible(w,actor):
		actor.hunger=80.0;actor.thirst=70.0;actor.energy=95.0
		var ripe:int=wildplant.environment.products.fruit
		var f:bool=B.harvest_for(w,actor,wildplant)
		var pile:Dictionary=w.resources.get(w.resource_at(w.pos(actor.cell)),{})
		ck(f and pile.get("kind")=="berry" and actor.hunger==80.0 and ripe-wildplant.environment.products.fruit==pile.stock,"wild harvest creates same physical object, no instant feeding")
		if pile.get("kind")=="berry":
			var b:Dictionary=defs[B.id_of(pile)];var stock:int=pile.stock
			var eaten:bool=B.eat(w,actor,pile)
			var used:int=stock-pile.stock
			var expected:float=maxf(0.0,80.0-B.Size.food_satiation(actor,used,float(b.nutrition),w.Profiles.get_profile(actor)))
			ck(eaten and used>0 and absf(actor.hunger-expected)<0.001 and actor.thirst<70.0,"berry-specific nutrition and hydration debit actual pile")
			ck(not B.eat(w,actor,pile),"same-minute second feeding denied")
	var soil:Dictionary=w.Entities.soil_at(w,w.pos(plant.cell))
	soil.moisture=80;soil.fertility=80
	var h:int=defs[id].stage_hours
	for i in range(2*h):B.hourly(w,plant,soil)
	ck(plant.environment.products.fruit>0 and plant.environment.products.fruit<=defs[id].yield_max and soil.fertility<80,"staged regrowth consumes soil and respects yield")
	var planted:=false
	for r in w.resources.values():
		if r.kind!="tree":continue
		var q:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var p:Vector2i=q+d
			if not w.walkable(p) or w.resource_at(p)!="":continue
			var ground:Dictionary=w.Entities.soil_at(w,p);ground.moisture=70;ground.fertility=70;ground.compaction=0
			var quantity:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity(id)
			if B.plant_from_bag(w,id,q,w.Trainer.PLAYER):
				planted=w.Trainer.bag(w,w.Trainer.PLAYER).quantity(id)==quantity-1;break
		if planted:break
	ck(planted,"planting consumes one actual bag berry")
	if not actor.is_empty() and B.eligible(w,actor):
		w.Trainer.bind(w,actor,w.Trainer.PLAYER,"POKEBALL",false)
		actor.hunger=80.0;actor.thirst=70.0
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		if bag.quantity(id)==0:
			var grown:String=B.harvest(w,plant,at,w.Trainer.PLAYER,1)
			if grown!="":B.pickup(w,w.resources[grown],at,w.Trainer.PLAYER)
		var qty:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity(id)
		var fed:bool=B.feed_from_bag(w,id,actor.uid,w.Trainer.PLAYER)
		ck(fed and actor.hunger<80.0 and actor.thirst<70.0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(id)==qty-1,"owned pokemon feeding debits original bag and nutrition")
	var npc:="trainer:berry_qa"
	ck(w.Trainer.register(w,npc,0),"registered non-player trainer uses same inventory")
	var grown:String=B.harvest(w,plant,at,npc,1)
	if grown!="":
		var r:Dictionary=w.resources[grown]
		ck(B.pickup(w,r,at,npc)==1 and w.Trainer.bag(w,npc).quantity(id)==1,"non-player trainer pickup uses exact same physical pile and bag")
	else:ck(false,"non-player trainer harvest")
	var final_copy:=S.model(S.Atlas.ANCHOR)
	ck(final_copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native reload preserves harvested, fed, planted and regrown state")
	print("BERRY_QA_RESULT checks=",checks," failed=",failed," varieties=",types.size()," art=",art_ok)
	root.remove_child(game);game.free();quit(0 if failed.is_empty() else 1)
