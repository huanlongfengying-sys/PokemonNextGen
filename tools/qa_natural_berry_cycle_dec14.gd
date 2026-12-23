extends "res://tools/qa_world_market_dec13.gd"
func run():
 var id:="6,0"
 var w=Session.create_at_epoch(id,720*96)
 if not ck(w!=null,"native Mewtwo habitat"):done();return
 var B=w.Entities.Berries
 var plant:Dictionary={};var at:=Vector2i(-1,-1)
 for key in w.resource_kind_index.get("shrub",[]):
  var r:Dictionary=w.resources[key]
  if not B.is_plant(r) or not B.wild_food(B.id_of(r)) or r.environment.products.fruit<2 or r.environment.age<2880 or r.environment.health<45:continue
  var ground:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
  if ground.get("moisture",0)<20 or ground.get("fertility",0)<10:continue
  for direction in w.DIRS:
   var q:Vector2i=w.pos(r.cell)+direction
   if not w.walkable(q) or w.resource_at(q)!="" or w.Entities.Heightfield.reserved_public(w,q):continue
   var soil:Dictionary=w.Entities.soil_at(w,q)
   if soil.get("moisture",0)<35 or soil.get("fertility",0)<35 or soil.get("compaction",100)>60:continue
   if not w.DIRS.any(func(delta):return B.can_plant(w,B.id_of(r),q+delta)):continue
   plant=r;at=q;break
  if not plant.is_empty():break
 if not ck(not plant.is_empty(),"existing ripe native fruit and fertile legal dispersal site"):done();return
 var old:int=plant.environment.products.fruit
 var initial:Array=w.resources.keys()
 w.minute=1440
 B.hourly(w,plant,w.Entities.soil_at(w,w.pos(plant.cell)))
 var drops:Array=[]
 for q in w.DIRS:
  var r:Dictionary=w.resources.get(w.resource_at(w.pos(plant.cell)+q),{})
  if r.get("kind")=="berry" and r.get("source","")==plant.id and r.get("picked_minute",0)==w.minute:drops.append(r)
 if not ck(drops.size()==1 and drops[0].stock==1 and plant.environment.products.fruit==old-1,"one finite ripe fruit transferred, no additional fruit minted"):done();return
 var drop:Dictionary=drops[0]
 var planted_before:int=w.resources.size()
 # Isolated hourly plant owner, existing soil (no fabricated precipitation).
 for h in range(48):
  w.minute+=60;B.loose_hourly(w,drop)
 var seedlings:Array=[]
 for key in w.resources:
  if key not in initial and B.is_plant(w.resources[key]):seedlings.append(w.resources[key])
 if not ck(seedlings.size()==1 and drop.stock==0 and w.resources.size()==planted_before+1,"real fallen fruit germinates and debits original stock"):done();return
 var seedling:Dictionary=seedlings[0]
 ck(seedling.environment.products.fruit==0 and B.id_of(seedling)==B.id_of(plant),"same species empty seedling, no immediate harvest")
 var soil:Dictionary=w.Entities.soil_at(w,w.pos(seedling.cell))
 var prior:int=soil.fertility
 for h in range(4*int(B.rows()[B.id_of(seedling)].stage_hours)):
  w.minute+=60;w.Entities.plant_hourly_one(w,seedling)
 ck(seedling.environment.products.fruit>0 and soil.fertility<prior,"actual original seedling matures using finite soil fertility")
 print("NATURAL_CYCLE ",seedling.id," yield ",seedling.environment.products.fruit," fertility ",prior," -> ",soil.fertility)
 ck(Session.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native dispersal and growth persist")
 done()
