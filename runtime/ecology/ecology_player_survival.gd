extends RefCounted
## Single player physiology, saved in the formal scene envelope (not in each region).
## Same bounded 0..100 needs convention as the native ecology; no species/actor impostor.
const FIELDS=["hp","energy","hunger","thirst","sleep_pressure"]
const ITEMS={"wood":"ECO_WOOD","stone":"ECO_STONE"}
const MineralCatalog=preload("res://runtime/ecology/ecology_mineral_catalog.gd")
static func fresh()->Dictionary:
	return {"hp":100.0,"energy":100.0,"hunger":0.0,"thirst":0.0,"sleep_pressure":0.0,"activity":"awake"}
static func valid(s:Variant)->bool:
	if not s is Dictionary or s.size()!=6 or s.get("activity") not in ["awake","rest","sleep"]:return false
	for k in FIELDS:
		var v:Variant=s.get(k)
		if not (v is int or v is float) or not is_finite(float(v)) or v<0 or v>100:return false
	return true
static func tick(s:Dictionary,minutes:int,sleep_bonus:float=1.0,rest_bonus:float=1.0)->void:
	if minutes<=0 or s.hp<=0:return
	var hours:=float(minutes)/60.0
	var sleep:bool=s.activity=="sleep"
	var rest:bool=s.activity!="awake"
	s.hunger=minf(100.0,float(s.hunger)+hours*(2.5 if sleep else 4.0))
	s.thirst=minf(100.0,float(s.thirst)+hours*(3.5 if sleep else 6.0))
	s.sleep_pressure=clampf(float(s.sleep_pressure)+hours*(-14.0*sleep_bonus if sleep else 6.0),0.0,100.0)
	if rest and s.hunger<90 and s.thirst<90:
		s.energy=minf(100.0,float(s.energy)+hours*(24.0*sleep_bonus if sleep else 14.0*rest_bonus))
	elif not rest:s.energy=maxf(0.0,float(s.energy)-hours*(2.0+float(s.sleep_pressure)*0.025))
	var harm:=hours*(float(s.hunger>=95)*2.0+float(s.thirst>=95)*5.0+float(s.sleep_pressure>=98)*0.5)
	if harm>0:s.hp=maxf(0.0,float(s.hp)-harm)
	elif rest and s.hunger<60 and s.thirst<60:s.hp=minf(100.0,float(s.hp)+hours*(4.0*sleep_bonus if sleep else 2.0*rest_bonus))
static func move(s:Dictionary,cost:float=1.0)->void:
	if s.hp<=0:return
	s.activity="awake";s.energy=maxf(0.0,float(s.energy)-0.12*cost);s.hunger=minf(100.0,float(s.hunger)+0.035);s.thirst=minf(100.0,float(s.thirst)+0.05)
static func spend(s:Dictionary,cost:float)->bool:
	if s.hp<=0 or not is_finite(cost) or cost<0.0 or s.energy<cost:return false
	s.activity="observe" if s.has("species_id") else "awake";s.energy-=cost;s.hunger=minf(100.0,float(s.hunger)+cost*0.15);s.thirst=minf(100.0,float(s.thirst)+cost*0.25)
	return true
static func item_rows()->Dictionary:
	var out:Dictionary=MineralCatalog.item_rows()
	for kind in ITEMS:
		var id:String=ITEMS[kind]
		out[id]={"id":id,"real_name":"木材" if kind=="wood" else "石料","real_description":"生态采集材料 · 每单位 %d g"%(250 if kind=="wood" else 150),"pocket":6,"flags":[],"consumable":false,"price":0,"field_use":0,"battle_use":0}
	out["ECO_SHELL"]={"id":"ECO_SHELL","real_name":"贝壳","real_description":"水岸可采集的有限天然贝壳材料。","pocket":6,"flags":[],"consumable":false,"price":0,"field_use":0,"battle_use":0}
	# The Watts exchange value lives in the existing canonical trainer bag;
	# never create a second currency ledger or an extra player save.
	out["ECO_WATT"]={"id":"ECO_WATT","real_name":"瓦特","real_description":"极巨巢穴结算获得的能源单位，可在巢穴遗迹兑换许愿块。","pocket":6,"flags":[],"consumable":false,"price":0,"field_use":0,"battle_use":0}
	return out
static func bag(w,owner:String="trainer:player"):
	if not w.trainers.has(owner) and (owner!=w.Trainer.PLAYER or not w.Trainer.register(w,owner,w.Trainer.STARTER_BALLS)):return null
	return w.Trainer.bag(w,owner)
static func needs_owner(w,s:Dictionary,owner:String)->bool:
	if not s.has("species_id"):return true
	return s.get("species_id")=="HUMAN" and is_same(w.Entities.Buildings.owner_body(w,owner),s)
static func surface_owner_at(w,s:Dictionary,owner:String,at:Vector2i)->bool:
	if not needs_owner(w,s,owner):return false
	var body:Dictionary=s if s.has("species_id") else w.Entities.Buildings.owner_body(w,owner)
	if body.is_empty():return true
	return body.alive and body.hp>0 and not body.has("underground") and body.attached=="" and w.pos(body.cell)==at
static func eat(w,s:Dictionary,id:String,owner:String="trainer:player",amount:int=1)->bool:
	if w.biology_pending() or not needs_owner(w,s,owner) or s.hp<=0 or not w.Entities.Berries.wild_food(id):return false
	var b=bag(w,owner)
	if b==null or amount<1 or b.quantity(id)<amount or amount>1 and not s.has("species_id"):return false
	var row:Dictionary=w.Entities.Berries.rows().get(id,{})
	if row.is_empty() or float(row.get("nutrition",0))<=0:return false
	if not b.remove(id,amount):return false
	if s.has("species_id"):
		if not is_same(w.animals.get(s.get("uid",""),{}),s):return false
		if s.hunger<=0 and s.thirst<=0:
			if amount!=1 or not w.Entities.Berries.medical(w,s,id):return false
		elif not w.Entities.Berries.nutrition(w,s,id,amount):return false
	else:
		if s.hunger<=0 and s.thirst<=0:return false
		s.hunger=maxf(0.0,float(s.hunger)-clampf(float(row.nutrition)*0.8,2.0,24.0))
		s.thirst=maxf(0.0,float(s.thirst)-clampf(float(row.hydration)*0.6,0.0,18.0))
	w.trainers[owner].bag=b.snapshot()
	w.event("player_ate" if owner==w.Trainer.PLAYER else "human_ate","",{"owner":owner,"item":id,"amount":amount})
	return true
# Transfer existing ordinary edible seed units to a real bag. Intake
# later uses the same Birds.eat_seed and mass-scaled nutrition as grazing.
static func gather_seed(w,s:Dictionary,r:Dictionary,at:Vector2i,owner:String,limit:int)->int:
	if w.biology_pending() or not surface_owner_at(w,s,owner,at) or not w.resources.has(r.id) or not is_same(w.resources[r.id],r) or r.kind!="seed" or r.stock<=0 or limit<=0 or not w.Profiles.capability(s,"edible_seed") or w.distance(at,w.pos(r.cell))>1 or not w.Entities.reachable(w,s,r):return 0
	var b=bag(w,owner)
	if b==null:return 0
	var item:="ECO_WILD_SEED"
	var n:int=mini(limit,mini(int(r.stock),b.capacity(item)-b.quantity(item)))
	if n<=0 or not b.add(item,n) or not spend(s,1.0):return 0
	r.stock-=n;w.trainers[owner].bag=b.snapshot()
	w.event("human_material_collected" if owner!=w.Trainer.PLAYER else "player_material_collected","",{"owner":owner,"resource":r.id,"item":item,"amount":n})
	return n
static func drink(w,s:Dictionary,at:Vector2i,source:Vector2i,owner:String="trainer:player")->bool:
	if w.biology_pending() or not surface_owner_at(w,s,owner,at) or s.hp<=0 or not w.inside(at) or w.distance(at,source)>1 or s.thirst<=0:return false
	var r:Dictionary=w.resources.get(w.resource_at(source),{})
	if r.get("kind")!="spring":
		if not w.Entities.potable_at(w,source):return false
		r=w.Entities.Basins.at(w,source)
	if r.get("stock",0)<1:return false
	var n:=mini(int(r.stock),maxi(1,ceili(float(s.thirst)/8.0)))
	r.stock-=n
	if r.kind=="spring":w.Entities.More.log_flow(w,"spring","used",n)
	else:w.totals.water_drunk=int(w.totals.get("water_drunk",0))+n
	s.thirst=maxf(0.0,float(s.thirst)-n*8.0)
	w.event("player_drank" if owner==w.Trainer.PLAYER else "human_drank","",{"owner":owner,"resource":r.id,"amount":n,"cell":w.xy(source)})
	return true
# Same finite river stock and collection ledger as native cave residents.
static func cave_drink(w,s:Dictionary,c:Dictionary,at:Vector2i)->bool:
	if w.biology_pending() or s.hp<=0 or s.thirst<=0 or w.cave_player.get("cave","")!=c.get("id","") or w.pos(w.cave_player.cell)!=at:return false
	var river:Dictionary=c.get("river",{})
	if not river.get("banks",[]).has(w.key(at)) and w.Caves.river_depth(c,at)<=0:return false
	var n:=mini(int(river.get("stock",0)),maxi(1,ceili(float(s.thirst)/8.0)))
	if n<=0:return false
	river.stock-=n
	w.totals.cave_water_collected=int(w.totals.get("cave_water_collected",0))+n
	s.thirst=maxf(0.0,float(s.thirst)-n*8.0)
	w.event("player_drank","",{"owner":w.Trainer.PLAYER,"resource":c.id,"cave":c.id,"amount":n,"cell":w.xy(at)})
	return true
## Source types are shared with the material executor; the actual item still
## comes from material_item, including variable mineral deposits.
static func material_sources(item:String)->Array:
	if item=="ECO_WOOD":return ["tree","log","driftwood"]
	if item in ["ECO_STONE","ECO_RAW_STONE"]:return ["rock","rubble","lava","ore"]
	if item=="ECO_FIBER":return ["grass","web"]
	if item=="ECO_SHELL":return ["shell"]
	if item=="ECO_HONEY":return ["hive"]
	if item=="ECO_SOIL":return ["mound","sediment"]
	if MineralCatalog.ROWS.values().any(func(row):return row.item==item):return ["ore"]
	return []
static func material_kind(r:Dictionary)->String:
	if r.get("kind")=="lava" and r.stock==0:return "stone"
	return {"tree":"wood","rock":"stone","log":"wood","ore":"stone","shell":"shell","web":"fiber","hive":"honey","mound":"soil","rubble":"stone","driftwood":"wood","sediment":"soil"}.get(r.get("kind"),"")
static func material_item(w,r:Dictionary)->String:
	if r.get("kind")=="ore":return MineralCatalog.deposit(r).item
	if r.get("kind")=="shell":return "ECO_SHELL"
	if r.get("kind")=="web":return "ECO_FIBER"
	if r.get("kind")=="hive":return "ECO_HONEY"
	if material_kind(r)=="soil":return "ECO_SOIL"
	return ITEMS.get(material_kind(r),"")
static func fiber_source(w,r:Dictionary)->bool:
	return r.get("kind")=="grass" or (r.get("kind")=="aquatic" and w.Entities.More.water_food_kind(w,r)=="plant" and w.Entities.liquid_at(w,w.pos(r.cell)))
static func fiber(w,s:Dictionary,r:Dictionary,at:Vector2i,owner:String="trainer:player")->int:
	if w.biology_pending() or not surface_owner_at(w,s,owner,at) or not fiber_source(w,r) or r.get("stock",0)<=0 or r.get("environment",{}).get("health",0)<15 or not w.resources.has(r.get("id","")) or not is_same(w.resources[r.id],r) or not w.inside(at) or w.distance(at,w.pos(r.cell))>1:return 0
	var b=bag(w,owner)
	if b==null:return 0
	var n:=mini(4,mini(int(r.stock),b.capacity("ECO_FIBER")-b.quantity("ECO_FIBER")))
	if n<=0 or not b.add("ECO_FIBER",n) or not spend(s,2.0):return 0
	r.stock-=n;r.environment.health=maxf(1,float(r.environment.health)-1.0);r.environment.last_work=w.minute
	if r.kind=="aquatic":w.Entities.More.log_flow(w,"aquatic","used",n)
	else:w.totals.grass_lost=int(w.totals.get("grass_lost",0))+n
	w.totals.player_fiber_collected=int(w.totals.get("player_fiber_collected",0))+n
	w.trainers[owner].bag=b.snapshot()
	w.event("player_material_collected" if owner==w.Trainer.PLAYER else "human_material_collected","",{"owner":owner,"resource":r.id,"item":"ECO_FIBER","amount":n})
	return n
static func safe_work(w,r:Dictionary)->bool:
	if not r.get("occupants",[]).is_empty() or w.Caves.near_portal(w,w.pos(r.cell),1):return false
	if r.kind=="tree" and not w.Entities.free_tree(w,r):return false
	for a in w.animals.values():
		if a.get("rt_space",{}).get("host","")==r.id or a.get("defense",{}).get("refuge","")==r.id:return false
	if "detailed_records" in w:
		for a in w.detailed_records.values():
			var job:Dictionary=a.get("rt_space",{})
			if job.get("host","")==r.id or job.get("tree","")==r.id or a.get("defense",{}).get("refuge","")==r.id or a.get("courtship",{}).get("tree","")==r.id:return false
	return true
static func labor(w,person:Dictionary,owner:String,at:Vector2i,p:Vector2i,action:String,cost:float)->bool:
	if owner==w.Trainer.PLAYER or cost<=1.0:return spend(person,cost)
	var B=w.Entities.Buildings
	var helper:Dictionary=B.volunteer(w,person,p,at,owner,action)
	if helper.is_empty():return spend(person,cost)
	var share:float=minf(float(helper.energy)-1.0,cost*0.5)
	if share<=0.0:return spend(person,cost)
	if not spend(person,cost-share):return false
	B.pay_worker(w,helper,p,action,share)
	return true

static func gather(w,s:Dictionary,r:Dictionary,at:Vector2i,break_it:bool,tool:Dictionary={},owner:String="trainer:player")->Dictionary:
	var kind:=material_kind(r)
	if w.biology_pending() or not surface_owner_at(w,s,owner,at) or kind=="" or not w.resources.has(r.get("id","")) or not is_same(w.resources[r.id],r) or not w.inside(at) or w.distance(at,w.pos(r.cell))>1:return {"ok":false,"reason":"请靠近资源并等待当前结算"}
	if not safe_work(w,r):return {"ok":false,"reason":"资源正在被使用或支撑洞口"}
	var b=bag(w,owner)
	if b==null:return {"ok":false,"reason":"背包无法使用"}
	var id:String=material_item(w,r);var room:int=b.capacity(id)-b.quantity(id)
	if room<=0 or not b.can_add(id,1):return {"ok":false,"reason":"材料背包已满或物品未登记"}
	var e:Dictionary=r.environment
	var before:float=e.health;var stock:int=w.Materials.source_stock(w,r,kind)
	var rare:=""
	if r.kind=="ore" and stock>0 and stock<=mini(room,8):
		rare=preload("res://runtime/ecology/ecology_world_legacy.gd").inclusion(w,r)
		if rare!="" and not b.can_add(rare,1):return {"ok":false,"reason":"发现罕见夹晶，请留出背包空间"}
	if r.kind in ["tree","rock"] and break_it and before>0:
		var multiplier:float=float(tool.get("work_cost",1.0))
		if not labor(w,s,owner,at,w.pos(r.cell),"break", (8.0 if r.kind=="tree" else 10.0)*multiplier):return {"ok":false,"reason":"体力不足或生命值过低"}
		w.Entities.ResourceWear.damage(e,25.0*float(tool.get("work_damage",1.0)))
		if e.health<=0:w.Entities.finish_break(w,r)
		e.last_work=w.minute
		w.event("player_resource_hit" if owner==w.Trainer.PLAYER else "human_resource_hit","",{"owner":owner,"resource":r.id,"before":before,"after":e.health,"cell":r.cell.duplicate()})
		if e.health>0:return {"ok":true,"amount":0,"health":e.health,"broken":false,"tool_used":not tool.is_empty()}
		stock=w.Materials.source_stock(w,r,kind)
	elif r.kind in ["tree","rock"] and before>0 and not (r.kind=="rock" and kind=="stone" and stock>0):return {"ok":false,"reason":"先破坏实体，再采集材料"}
	elif stock<=0:return {"ok":false,"reason":"材料已耗尽"}
	elif not labor(w,s,owner,at,w.pos(r.cell),"gather",4.0):return {"ok":false,"reason":"体力不足或生命值过低"}
	var amount:=mini(stock,room)
	if r.kind in ["log","ore"] or r.kind=="rock" and before>0 and not break_it:amount=mini(amount,8)
	if amount>0:
		var ordinary:=amount-int(rare!="")
		if ordinary>0 and not b.add(id,ordinary):return {"ok":false,"reason":"背包空间不足"}
		if rare!="" and not b.add(rare,1):return {"ok":false,"reason":"背包空间不足"}
		if r.kind in ["log","ore"]:
			r.stock-=amount;w.Entities.More.log_flow(w,r.kind,"used",amount)
			if r.stock==0:e.health=0.0;w._rebuild_geometry()
		elif r.kind in w.Entities.Next.KINDS:
			if not w.Entities.Next.debit_material(w,r,kind,amount):return {"ok":false,"reason":"材料已耗尽"}
		else:
			e.products[kind]-=amount
			if kind=="wood" and r.kind=="tree" and e.get("natural_dead",false) and e.products.wood==0:w._rebuild_geometry()
		w.trainers[owner].bag=b.snapshot()
		var ledger_kind:="metal" if id=="ECO_RAW_METAL" else kind
		w.totals["player_"+ledger_kind+"_collected"]=int(w.totals.get("player_"+ledger_kind+"_collected",0))+amount
		if rare!="":w.event("treasure_extracted","",{"owner":owner,"resource":r.id,"item":rare,"cell":r.cell.duplicate(),"treasure_uid":str(w.get_meta("region_id","local"))+"|"+r.id})
		if amount>int(rare!=""):w.event("player_material_collected" if owner==w.Trainer.PLAYER else "human_material_collected","",{"owner":owner,"resource":r.id,"item":id,"amount":amount-int(rare!="")})
	return {"ok":true,"treasure":rare,"amount":amount,"kind":kind,"item":id,"health":e.health,"broken":before>0 and e.health<=0,"tool_used":before>0 and r.kind in ["tree","rock"] and break_it and not tool.is_empty()}
