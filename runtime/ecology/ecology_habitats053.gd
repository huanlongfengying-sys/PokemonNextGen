extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## ENV053: existing world.resources, soil, physical motor and cave owner only.
## Reuses ENV052 donor range search and nutrient factor; no independent clock.
const LATE=["rubble","quicksand","vent","driftwood","sediment"]
const BASIC=["puddle","web","hive","mound","lava"]
const KINDS=["litter","humus","mud","sand","bamboo","roots","floating","hollow","shell","puddle","web","hive","mound","lava"]+LATE
const CAP={"litter":16,"humus":16,"mud":1,"sand":1,"bamboo":24,"roots":12,"floating":12,"hollow":1,"shell":3,"puddle":12,"web":3,"hive":8,"mound":12,"lava":48,"rubble":16,"quicksand":1,"vent":48,"driftwood":12,"sediment":24}
const LIMITS={"litter":5,"humus":5,"mud":4,"sand":4,"bamboo":5,"roots":5,"floating":5,"hollow":2,"shell":12,"puddle":96,"web":6,"hive":5,"mound":8,"lava":48,"rubble":18,"quicksand":12,"vent":4,"driftwood":32,"sediment":32}
const LABEL={"litter":"落叶堆","humus":"腐殖质","mud":"泥潭","sand":"沙地","bamboo":"竹林","roots":"灌木与树木根系","floating":"浮萍与荷叶","hollow":"树洞","shell":"贝壳","puddle":"积水","web":"蛛网","hive":"蜂巢","mound":"松土堆","lava":"熔岩","rubble":"碎石堆","quicksand":"流沙","vent":"地热喷气孔","driftwood":"漂流木","sediment":"泥沙沉积"}
const STOCK_MATERIAL={"bamboo":"branch","shell":"shell","web":"fiber","hive":"honey","mound":"soil","rubble":"stone","driftwood":"wood","sediment":"soil"}
const COVER=["litter"]
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const SurfaceFlow=preload("res://runtime/ecology/ecology_surface_flow.gd")
static func log_flow(w,kind:String,flow:String,n:int)->void:
	var k:="habitat053_"+kind+"_"+flow
	w.totals[k]=int(w.totals.get(k,0))+n
static func make(w,r:Dictionary)->void:
	r.capacity=int(CAP[r.kind]); r.stock=clampi(int(r.stock),0,int(r.capacity))
	r.environment={"variant":0,"age":0,"size":1.0,"health":100.0,"trampled":0,"products":{"branch":0,"wood":0,"fruit":0,"stone":0,"pollen":0,"seed":0},"last_work":-1,"area":0,"pollen_seen":0}
	if r.kind!="floating":
		var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
		if r.kind=="sand": soil.type="sand"; soil.moisture=mini(soil.moisture,35)
		if r.kind=="mud": soil.type="clay"
		if r.kind=="quicksand":soil.type="sand"
	if r.kind in LATE and r.stock==0:r.environment.health=0.0
	log_flow(w,r.kind,"created",int(r.stock))
static func geometry(r:Dictionary)->Vector2:
	return {"litter":Vector2(32,24),"humus":Vector2(32,32),"mud":Vector2(48,48),"sand":Vector2(32,32),"bamboo":Vector2(32,84),"roots":Vector2(32,24),"floating":Vector2(28,28),"hollow":Vector2(42,76),"shell":Vector2(16,16),"puddle":Vector2(26,18),"web":Vector2(30,30),"hive":Vector2(24,24),"mound":Vector2(32,24),"lava":Vector2(32,32),"rubble":Vector2(28,20),"quicksand":Vector2(32,32),"vent":Vector2(28,24),"driftwood":Vector2(30,16),"sediment":Vector2(32,24)}[r.kind]
static func trunk(r:Dictionary)->Vector3:
	return Vector3(6,6,34) if r.kind=="bamboo" else Vector3.ZERO
static func solid(r:Dictionary)->bool:
	return r.kind=="bamboo" and int(r.stock)>0 and float(r.environment.health)>0
static func insert(w,kind:String,p:Vector2i,host:String="",stock:int=-1)->Dictionary:
	var id:String=kind+":habitat053_%d_%d"%[p.x,p.y]
	w.add_resource(id,kind,p,int(CAP[kind]) if stock<0 else stock)
	var r:Dictionary=w.resources[id]
	if host!="": r.host=host
	return r
## Finite shoreline deposits. Fresh map generation only: never refill a
## loaded world, and never overwrite an existing producer or body.
static func install_shells(w)->void:
	if not w.environment_enabled or w.minute!=0 or w.totals.get("shells_installed",false):return
	var sites:Dictionary={}
	for cell in w.water_cells.values():
		for d in w.DIRS:
			var p:Vector2i=w.pos(cell)+d
			if not w.inside(p) or w.water_cells.has(w.key(p)) or w.resource_at(p)!="" or p==w.player_obstacle:continue
			if p.x<3 or p.y<3 or p.x>=w.map_width-3 or p.y>=w.map_height-3:continue
			sites[p]=w.Entities.hash_cell(w,p,191)
	var cells:Array=sites.keys()
	cells.sort_custom(func(a,b):return sites[a]<sites[b] if sites[a]!=sites[b] else a.y<b.y or (a.y==b.y and a.x<b.x))
	var placed:Array=[]
	var regional:bool=w.totals.get("kanto_regional_ecology_v1",false)
	var marine_count:=0;var fresh_count:=0
	for p in cells:
		if placed.size()>=LIMITS.shell:break
		if regional:
			if w.Entities.Heightfield.reserved_public(w,p):continue
			var marine:=false
			for d in w.DIRS:
				if w.Entities.Basins.medium(w,p+d)=="marine":marine=true;break
			if marine and marine_count>=LIMITS.shell-2 or not marine and fresh_count>=2:continue
			
		if w.Caves.near_portal(w,p,2) or placed.any(func(q):return w.distance(p,q)<4):continue
		if w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==p):continue
		insert(w,"shell",p);placed.append(p)
		if regional:
			if w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d)) and w.Entities.Basins.medium(w,p+d)=="marine"):marine_count+=1
			else:fresh_count+=1
	w.totals.shells_installed=true
	if not placed.is_empty():w._rebuild_geometry()
## Regional nature sites share the existing resource grid and finite stock
## receipts. Initial deposits are not replenished on load. Puddles collect
## only existing soil moisture; honey converts a real nearby flower stock.
static func basic_site(w,p:Vector2i)->bool:
	return not w.Entities.Heightfield.reserved_public(w,p) and p.x>=3 and p.y>=3 and p.x<w.map_width-3 and p.y<w.map_height-3 and w.inside(p) and w.walkable(p) and w.resource_at(p)=="" and p!=w.player_obstacle and not w.Caves.near_portal(w,p,2) and not w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==p)
static func regional_shore(w,p:Vector2i,kind:String)->bool:
	if kind not in ["mud","sand","floating"]:return true
	var marine:=false;var fresh:=false
	for d in w.DIRS:
		var q:Vector2i=p+d if kind!="floating" else p
		if not w.water_cells.has(w.key(q)):continue
		var m:String=w.Entities.Basins.medium(w,q)
		marine=marine or m=="marine";fresh=fresh or m=="fresh"
	return marine if kind=="sand" else fresh
static func basic_near(w,p:Vector2i,kind:String)->Vector2i:
	for d in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]:
		var q:Vector2i=p+d
		if basic_site(w,q):return q
	return Vector2i(-1,-1)
static func install_basic(w)->void:
	if not w.environment_enabled or w.minute!=0 or w.totals.get("basic_nature_dec10",false):return
	var rows:Array=w.resources.keys();rows.sort()
	var counts:Dictionary={}
	for kind in BASIC+["mud","sand"]:counts[kind]=0
	for id in rows:
		var r:Dictionary=w.resources[id]
		if counts.has(r.kind):counts[r.kind]+=1
	for id in rows:
		var r:Dictionary=w.resources[id]
		var kind:String={"tree":"web","flower":"hive","rock":"mound"}.get(r.kind,"")
		if kind=="" or counts[kind]>=LIMITS[kind] or r.get("environment",{}).get("health",0)<=0:continue
		var p:Vector2i=w.pos(r.cell)
		if w.Entities.hash_cell(w,p,193)%3!=0:continue
		var q:=basic_near(w,p,kind)
		if q.x<0:continue
		insert(w,kind,q,r.id if kind in ["web","hive"] else "");counts[kind]+=1
	var banks:Dictionary={}
	for cell in w.water_cells.values():
		for d in w.DIRS:
			var p:Vector2i=w.pos(cell)+d
			if basic_site(w,p):banks[p]=w.Entities.hash_cell(w,p,197)
	var sites:Array=banks.keys()
	sites.sort_custom(func(a,b):return banks[a]<banks[b] if banks[a]!=banks[b] else a.y<b.y or (a.y==b.y and a.x<b.x))
	for kind in ["puddle","mud","sand"]:
		for p in sites:
			if counts[kind]>=mini(12,LIMITS[kind]):break
			if not basic_site(w,p):continue
			if w.totals.get("kanto_regional_ecology_v1",false) and not regional_shore(w,p,kind):continue
			insert(w,kind,p,"",0 if kind=="puddle" else -1);counts[kind]+=1
	# Only geologically plausible highland regions have exposed lava; the
	# deterministic rare vent is a finite hot deposit, not a global refill.
	var climate:Dictionary=w.get_meta("regional_climate",{})
	if climate.get("biome","")=="volcanic" or (not w.totals.get("kanto_regional_ecology_v1",false) and climate.get("biome","")=="highland" and int(climate.get("seed",0))%7==0):
		for id in rows:
			if counts.lava>=4:break
			var r:Dictionary=w.resources[id]
			if r.kind!="rock":continue
			var q:=basic_near(w,w.pos(r.cell),"lava")
			if q.x<0:continue
			insert(w,"lava",q);counts.lava+=1
	w.totals.basic_nature_dec10=true
	w.totals.habitats053=true
	install_late(w)
	w._rebuild_geometry()

## Existing rock/spring/ice owners plus finite secondary deposits.
## No additional scheduler or per-frame scan. All sites use deterministic
## host/watershed geometry and retain the original resource accounting.
static func geothermal(w,p:Vector2i)->bool:
	var climate:Dictionary=w.get_meta("regional_climate",{})
	return float(climate.get("elevation",0))>=0.58 and w.Entities.Heightfield.height(w,p)>=16 and int(climate.get("seed",1))%5==0
static func frozen_puddle(w,r:Dictionary)->bool:
	return r.get("kind")=="puddle" and r.stock>0 and (ice_column(w,r) or w.Entities.Climate.air_temperature(w)<=0.0)
static func ice_column(w,r:Dictionary)->bool:
	return r.get("kind")=="puddle" and r.stock>0 and int(r.environment.variant)==2
static func ice_column_tick(w,r:Dictionary,s:Dictionary)->bool:
	var p:Vector2i=w.pos(r.cell);var H=w.Entities.Heightfield
	var heat:float=w.Entities.Climate.air_temperature(w)+float(w.AmbientTransport.amount(w,p,"heat"))/60.0
	if heat>0.0 and not ice_column(w,r):return false
	var drop:=0
	for d:Vector2i in w.DIRS:drop=maxi(drop,H.height(w,p+d)-H.height(w,p))
	if ice_column(w,r) and (heat>0.0 or drop<=H.MAX_WALK_RISE):
		var n:int=r.stock;r.environment.variant=0
		for a in w.animals.values():
			if a.alive and not a.has("underground") and a.attached=="" and not w.Profiles.airborne(a) and w.pos(a.cell)==p:
				w.Vitals.harm(w,a,minf(12.0,float(n)*float(maxi(drop,8))/32.0))
		w.event("ice_column_fell","",{"resource":r.id,"cell":r.cell.duplicate(),"amount":n})
		return true
	if heat<=0.0 and drop>H.MAX_WALK_RISE and not s.is_empty() and int(s.moisture)>=80:
		var n:=mini(2,mini(int(s.moisture)-78,int(r.capacity)-int(r.stock)))
		if n>0:
			s.moisture-=n;r.stock+=n;log_flow(w,"puddle","grown",n)
			w.totals.puddle_from_soil=int(w.totals.get("puddle_from_soil",0))+n
		if r.stock>=4:r.environment.variant=2
		return true
	return ice_column(w,r)
## Coral is a marine benthic producer, not an unrelated food registry.
## Its existing aquatic stock and nutrient/trophic transactions stay intact.
static func classify_reef(w,r:Dictionary)->bool:
	if r.kind!="aquatic" or w.Entities.More.water_food_kind(w,r)!="benthos" or w.Entities.Basins.medium(w,w.pos(r.cell))!="marine":return false
	if w.get_meta("regional_climate",{}).get("geography",false) and w.Entities.water_depth(w,w.pos(r.cell))>2:return false
	r.environment.variant=2
	return true
static func install_late(w)->void:
	if not w.environment_enabled or w.minute!=0 or w.totals.get("natural_entities_dec10",false):return
	w.totals.natural_entities_dec10=true
	var H=w.Entities.Heightfield
	var rows:Array=w.resources.keys();rows.sort_custom(func(a,b):return w.Entities.hash_cell(w,w.pos(w.resources[a].cell),331)<w.Entities.hash_cell(w,w.pos(w.resources[b].cell),331))
	var rubble:=0;var vents:=0;var drifts:=0
	for id in rows:
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell)
		if r.kind=="aquatic":classify_reef(w,r)
		if r.kind=="rock" and not r.environment.has("ridge_tile") and H.height(w,p)>=24:
			if w.Entities.hash_cell(w,p,333)%5==0:
				r.environment.size=2.0;r.capacity=w.Entities.capacity(r);r.stock=r.capacity
				r.environment.products.stone=24
			if rubble<12:
				var q:=basic_near(w,p,"rubble")
				if q.x>=0:
					insert(w,"rubble",q,"",8);rubble+=1
			if vents<LIMITS.vent and geothermal(w,p):
				var q:=basic_near(w,p,"vent")
				if q.x>=0:insert(w,"vent",q);vents+=1
		elif r.kind=="spring" and geothermal(w,p):
			r.environment.variant=1
		elif r.kind=="log" and drifts<4 and r.stock>4:
			var found:=false
			for dy in range(-4,5):
				for dx in range(-4,5):
					if absi(dx)+absi(dy)>4:continue
					var q:=p+Vector2i(dx,dy)
					if not w.water_cells.has(w.key(q)) or w.resource_at(q)!="" or not w.Entities.liquid_at(w,q):continue
					if w.Entities.Basins.medium(w,q)=="marine":continue
					r.stock-=4;w.Entities.More.log_flow(w,"log","converted",4)
					insert(w,"driftwood",q,"",4);drifts+=1;found=true;break
				if found:break
	var banks:Dictionary={}
	for v in w.water_cells.values():
		var source:Vector2i=w.pos(v)
		for d:Vector2i in w.DIRS:
			var p:=source+d
			if basic_site(w,p) and H.height(w,p)<=16 and w.Entities.soil_default(w,p).moisture>=60:banks[p]=w.Entities.hash_cell(w,p,337)
	var sites:Array=banks.keys();sites.sort_custom(func(a,b):return banks[a]<banks[b])
	var placed:Array=[]
	for p:Vector2i in sites:
		if placed.size()>=8:break
		if not basic_site(w,p) or placed.any(func(q):return w.distance(p,q)<8):continue
		insert(w,"quicksand",p);placed.append(p)
static func deposit_sediment(w,source:Vector2i,n:int)->int:
	if not w.totals.get("natural_entities_dec10",false) or n<=0:return 0
	var budget:int=int(w.totals.get("surface_sediment",0))-int(w.totals.get("surface_sediment_deposited",0))
	n=mini(n,budget)
	if n<=0:return 0
	var H=w.Entities.Heightfield
	var candidates:Array=[]
	for d:Vector2i in w.DIRS:
		var q:=source+d
		if w.water_cells.has(w.key(q)):
			for off:Vector2i in w.DIRS:candidates.append(q+off)
		else:candidates.append(q)
	candidates.sort_custom(func(a,b):return H.height(w,a)<H.height(w,b))
	for p:Vector2i in candidates:
		if not w.inside(p) or w.water_cells.has(w.key(p)) or H.height(w,p)>H.height(w,source)+H.STEP:continue
		var r:Dictionary=w.resources.get(w.resource_at(p),{})
		if r.get("kind")!="sediment":
			if not basic_site(w,p) or w.resource_kind_index.get("sediment",[]).size()>=LIMITS.sediment:continue
			r=insert(w,"sediment",p,"",0)
		var amount:=mini(n,int(r.capacity)-int(r.stock))
		if amount<=0:continue
		r.stock+=amount;r.environment.health=100.0;log_flow(w,"sediment","grown",amount)
		w.totals.surface_sediment_deposited=int(w.totals.get("surface_sediment_deposited",0))+amount
		w.event("sediment_deposited","",{"from":w.xy(source),"cell":r.cell.duplicate(),"amount":amount})
		return amount
	return 0
static func drift(w,r:Dictionary)->bool:
	if r.stock<=0:return false
	var p:Vector2i=w.pos(r.cell)
	var basin:Dictionary=w.Entities.Basins.at(w,p)
	if basin.is_empty() or not w.Entities.liquid_at(w,p):return false
	var d:=SurfaceFlow.downhill(w,basin,p)
	if d==Vector2i.ZERO:return false
	var q:=p+d;var target:Dictionary=w.resources.get(w.resource_at(q),{})
	if not target.is_empty() and target.kind!="driftwood":return false
	if target.is_empty():
		if w.resource_kind_index.get("driftwood",[]).size()>=LIMITS.driftwood:return false
		target=insert(w,"driftwood",q,"",0)
	var n:=mini(int(r.stock),int(target.capacity)-int(target.stock))
	if n<=0:return false
	r.stock-=n;target.stock+=n;target.environment.health=100.0
	if r.stock==0:r.environment.health=0.0
	log_flow(w,"driftwood","used",n);log_flow(w,"driftwood","grown",n)
	w.event("surface_transfer","",{"from":w.xy(p),"to":w.xy(q),"material":"driftwood","amount":n})
	return true
static func emit_vent(w,r:Dictionary)->bool:
	if r.kind!="vent" or r.stock<=0:return false
	var p:Vector2i=w.pos(r.cell);var n:=mini(2,int(r.stock));var heat:=n*12
	r.stock-=n;log_flow(w,"vent","used",n)
	if r.stock==0:r.environment.health=0.0
	w.AmbientTransport.advance(w)
	w.AmbientTransport.add_node(w,w.AmbientTransport.air_key(w,p),"heat",heat)
	w.totals.ambient_heat_input=int(w.totals.get("ambient_heat_input",0))+heat
	w.ambient_minute=w.minute
	w.event("surface_vent","",{"resource":r.id,"cell":w.xy(p),"amount":n,"heat":heat})
	return true

static func basic_hourly(w,r:Dictionary,s:Dictionary)->void:
	match r.kind:
		"puddle":
			if w.totals.get("natural_entities_dec10",false) and ice_column_tick(w,r,s):return
			if int(s.get("moisture",0))>=94 and w.Entities.Climate.air_temperature(w)>0.0:
				var n:=mini(4,mini(int(r.capacity)-int(r.stock),int(s.moisture)-90))
				if n>0:
					s.moisture-=n;r.stock+=n;log_flow(w,r.kind,"grown",n)
					w.totals.puddle_from_soil=int(w.totals.get("puddle_from_soil",0))+n
			elif r.stock>0 and w.Entities.Climate.air_temperature(w)>0.0:
				var n:=mini(int(r.stock),2 if w.Entities.Climate.air_temperature(w)>25 else 1)
				r.stock-=n;log_flow(w,r.kind,"used",n)
				w.totals.puddle_evaporated=int(w.totals.get("puddle_evaporated",0))+n
		"hive":
			if w.minute%360!=0 or r.stock>=r.capacity:return
			var host:Dictionary=w.resources.get(r.get("host",""),{})
			if host.get("kind")!="flower" or host.get("environment",{}).get("health",0)<=0 or int(host.stock)<2:return
			host.stock-=2;r.stock+=1;log_flow(w,r.kind,"grown",1)
			w.totals.nectar_lost=int(w.totals.get("nectar_lost",0))+2
			w.totals.hive_nectar_used=int(w.totals.get("hive_nectar_used",0))+2
		"lava":
			if r.stock<=0:return
			var n:=mini(2,int(r.stock))
			r.stock-=n;log_flow(w,r.kind,"converted",n)
			r.environment.products.stone+=n
			if r.stock==0:r.environment.health=0.0
		"web":
			var host:Dictionary=w.resources.get(r.get("host",""),{})
			if r.stock>0 and host.get("environment",{}).get("health",0)<=0:
				var n:=int(r.stock);r.stock=0;r.environment.health=0.0;log_flow(w,r.kind,"used",n)
## Native silk-producing bodies pay actual metabolism and use the same
## finite web row. Existing and new webs are never filled by a timer alone.
static func spin_web(w,a:Dictionary)->bool:
	if not w.totals.get("natural_entities_dec10",false) or not a.alive or a.is_egg or a.has("underground") or a.attached!="" or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.energy<70 or a.hunger>30 or a.thirst>45:return false
	if w.duel_of(a.uid)!="" or a.get("leisure_id","")!="" or a.activity in ["sleep","pupa","courtship"] or not a.get("courtship",{}).is_empty():return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	if "BUG" not in profile.get("innate_energy",[]) or "net" not in profile.get("techniques",[]) or profile.get("body","") not in ["worm","quadruped"]:return false
	var p:Vector2i=w.pos(a.cell)
	if w.events.any(func(e):return e.minute==w.minute and e.kind=="web_spun" and e.uid==a.uid):return false
	var host:Dictionary={}
	var r:Dictionary={}
	for q:Vector2i in [p,p+Vector2i.LEFT,p+Vector2i.RIGHT,p+Vector2i.UP,p+Vector2i.DOWN]:
		var row:Dictionary=w.resources.get(w.resource_at(q),{})
		if row.get("kind")!="web" or row.stock>=row.capacity or row.environment.last_work==w.minute:continue
		var tree:Dictionary=w.resources.get(row.get("host",""),{})
		if tree.get("kind")=="tree" and tree.environment.health>0 and w.distance(p,w.pos(tree.cell))<=2:r=row;host=tree;break
	if r.is_empty():
		if w.resource_kind_index.get("web",[]).size()>=LIMITS.web:return false
		host=w.Entities.More.near(w,p,"tree",2)
		if host.is_empty() or host.environment.health<=0:return false
		for d:Vector2i in w.DIRS:
			var q:=p+d
			if basic_site(w,q) and w.distance(q,w.pos(host.cell))<=2:
				r=insert(w,"web",q,host.id,0);break
	if r.is_empty():return false
	NutritionSize.pay_energy(a,float(a.energy)-5.0)
	a.hunger=minf(100.0,float(a.hunger)+3.0)
	r.stock+=1;r.environment.health=100.0;r.environment.last_work=w.minute
	log_flow(w,"web","grown",1)
	w.event("web_spun",a.uid,{"resource":r.id,"cell":r.cell.duplicate(),"amount":1})
	return true
static func slime_at(w,p:Vector2i)->int:
	if w.ambient_energy.is_empty():return 0
	var s:Dictionary=w.soil.get(w.key(p),{})
	return w.AmbientTransport.amount(w,p,"solute") if int(s.get("moisture",0))>=45 else 0
## Existing cave tiles own finite fungal biomass. The only food sources
## are decaying stored seeds and actual spoiled meat; seep water pays growth.
static func cave_feed(w,c:Dictionary,n:int)->int:
	if c.is_empty() or n<=0:return 0
	var amount:=mini(n,64-int(c.get("fungus_nutrient",0)))
	if amount<=0:return 0
	c.fungus_nutrient=int(c.get("fungus_nutrient",0))+amount
	c.fungus_input=int(c.get("fungus_input",0))+amount
	return amount
static func cave_fungus_hour(w,c:Dictionary)->void:
	if not w.totals.get("natural_entities_dec10",false) or c.kind!="mountain":return
	for i in range(c.cache.size()-1,-1,-1):
		var pack:Dictionary=c.cache[i]
		if int(pack.expires)>w.minute:continue
		cave_feed(w,c,int(pack.amount))
		w.totals.cave_seed_lost=int(w.totals.get("cave_seed_lost",0))+int(pack.amount)
		c.cache.remove_at(i)
	if w.minute%360!=0 or int(c.get("fungus_input",0))==0:return
	var candidates:Array=[]
	for k in c.tiles:
		var t:Dictionary=c.tiles[k]
		if t.room not in ["hall","chamber","storage","rest"] or c.get("river",{}).get("cells",{}).has(k) or c.portals.any(func(e):return w.key(w.pos(e.inside))==k):continue
		if int(t.get("fungus",0))<8:candidates.append(k)
	if candidates.is_empty():return
	if int(c.get("fungus_nutrient",0))>0 and int(c.get("seep_stock",0))>0:
		candidates.sort_custom(func(a,b):return int(c.tiles[a].get("fungus",0))>int(c.tiles[b].get("fungus",0)) if int(c.tiles[a].get("fungus",0))!=int(c.tiles[b].get("fungus",0)) else a<b)
		var k:String=candidates[0];var t:Dictionary=c.tiles[k]
		t.fungus=int(t.get("fungus",0))+1;c.fungus_nutrient-=1;c.seep_stock-=1
		w.totals.cave_water_lost=int(w.totals.get("cave_water_lost",0))+1
		w.event("cave_fungus_grew","",{"cave":c.id,"cell":w.xy(w.Caves.point(k)),"amount":1})
	elif w.minute%1440==0 and int(c.get("seep_stock",0))==0:
		for t in c.tiles.values():
			if int(t.get("fungus",0))<=0:continue
			t.fungus-=1;c.fungus_decayed=int(c.get("fungus_decayed",0))+1
			if t.fungus==0:t.erase("fungus")
			break
static func cave_fungus_eat(w,a:Dictionary,c:Dictionary)->bool:
	var profile:Dictionary=w.Profiles.get_profile(a)
	if not (w.Profiles.rodent(a) or profile.get("diet","") in ["tree","grass","seed"]):return false
	var p:Vector2i=w.pos(a.underground.cell);var t:Dictionary=w.Caves.tile(c,p)
	if int(t.get("fungus",0))>0:
		t.fungus-=1;c.fungus_eaten=int(c.get("fungus_eaten",0))+1
		if t.fungus==0:t.erase("fungus")
		a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.food_satiation(a,1,5.0,profile))
		a.activity="eat_seed";w.Waste.intake(w,a,"seed",1.0)
		w.Experience.nutrition(w,a,"seed",1.0/w.Profiles.Size.demand(a,profile))
		w.event("cave_fungus_eaten",a.uid,{"cave":c.id,"cell":w.xy(p),"amount":1})
		return true
	for k in c.tiles:
		if int(c.tiles[k].get("fungus",0))<=0:continue
		var q:Vector2i=w.Caves.point(k)
		if w.Caves.path(c,p,q,w.Caves.required_width(a),w.Caves.blocked(w,c.id,a.uid)).size()>1:
			return w.Caves.request_move(w,a,q)
	return false
static func safe_site(w,p:Vector2i,kind:String)->bool:
	if w.Entities.Heightfield.reserved_public(w,p):return false
	if kind=="floating":
		# Shore-connected plant sites are on legal real swim lanes, not arbitrary
		# shoreline decoration a swimmer can never touch.
		if not w.inside(p) or w.resource_at(p)!="" or not w.water_cells.has(w.key(p)) or w.Entities.water_depth(w,p)!=1 or w.Caves.near_portal(w,p,2): return false
		for d in w.DIRS:
			var left:=1; var right:=1
			while left<8 and w.water_cells.has(w.key(p-d*left)): left+=1
			while right<8 and w.water_cells.has(w.key(p+d*right)): right+=1
			if left+right<=8 and w.walkable(p-d*left) and w.walkable(p+d*right): return true
		return false
	if kind=="roots":
		if not w.inside(p) or not w.walkable(p) or w.resource_at(p)!="" or p==w.player_obstacle or not w.Caves.portal_at(w,p).is_empty() or w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==p): return false
		return true
	if not w.Entities.More.site_ok(w,p,"vine" if kind=="bamboo" else kind): return false
	# Hollow entrances are installed after the earlier habitat layer. Keep
	# that layer's existing two-cell portal exclusion valid in both directions.
	if kind=="hollow" and (w.Entities.Heightfield.public_margin(w,p,2) or w.resources.values().any(func(r):return r.kind in w.Entities.More.KINDS and w.distance(p,w.pos(r.cell))<=2)): return false
	if kind=="bamboo" and w.DIRS.any(func(d):return not w.walkable(p+d)): return false
	return true
static func choose_near(w,root:Vector2i,kind:String,range_min:int,range_max:int)->Vector2i:
	for radius in range(range_min,range_max+1):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if absi(x)+absi(y)!=radius: continue
				var p:=root+Vector2i(x,y)
				if safe_site(w,p,kind) and w.Entities.More.near(w,p,kind,2).is_empty(): return p
	return Vector2i(-1,-1)
static func make_hollow(w,r:Dictionary,host:Dictionary,other:Vector2i)->void:
	# Same Cave owner, compact rooms and two physical escape paths.
	var p:Vector2i=w.pos(r.cell)
	var id:String="hollow:"+str(r.id)
	var c:Dictionary={"id":id,"kind":"hollow","site":r.id,"host":host.id,"size":[8,7],"tiles":{},"portals":[],"owner":"","cache":[],"excavated":0,"created":w.minute,"last_used":w.minute,"dig":{}}
	w.Caves.corridor(c,Vector2i(1,3),Vector2i(6,3),36)
	w.Caves.room(c,Rect2i(2,1,2,2),"rest",44)
	w.Caves.room(c,Rect2i(4,1,2,2),"storage",44)
	w.Caves.room(c,Rect2i(2,4,4,2),"nursery",44)
	c.portals=[{"surface":w.xy(p),"inside":[1,3],"width":36,"open":true},{"surface":w.xy(other),"inside":[6,3],"width":36,"open":true}]
	w.caves[id]=c; r.cave=id
static func install(w)->void:
	var modern:bool=w.totals.get("natural_landforms_v2",false)
	if not w.environment_enabled or w.totals.get("habitats053",false) or (w.kanto_test_profile and not modern): return
	var ids:Array=w.resources.keys(); ids.sort()
	var trees:Array=[]; var shrubs:Array=[]
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind=="tree" and float(r.get("environment",{}).get("health",0))>0: trees.append(r)
		if r.kind=="shrub": shrubs.append(r)
	if modern:
		trees.sort_custom(func(a,b):return w.Entities.hash_cell(w,w.pos(a.cell),253)<w.Entities.hash_cell(w,w.pos(b.cell),253))
		shrubs.sort_custom(func(a,b):return w.Entities.hash_cell(w,w.pos(a.cell),254)<w.Entities.hash_cell(w,w.pos(b.cell),254))
	var counts:Dictionary={}
	for kind in KINDS: counts[kind]=0
	for tree in trees:
		var root:Vector2i=w.pos(tree.cell)
		for kind in ["litter","bamboo"]:
			var cap:int=LIMITS[kind]
			if kind=="bamboo" and w.totals.get("kanto_regional_ecology_v1",false):
				cap={"forest":5,"wetland":4,"lowland":2,"grassland":1}.get(w.get_meta("regional_climate",{}).get("biome",""),0)
			if counts[kind]>=cap: continue
			var p:=choose_near(w,root,kind,1 if kind=="roots" else 2,3 if kind!="bamboo" else 2)
			if p.x<0: continue
			var r:=insert(w,kind,p,tree.id,8 if kind=="litter" else int(CAP[kind]))
			counts[kind]+=1
			if kind=="litter" and counts.humus<LIMITS.humus:
				var h:=choose_near(w,p,"humus",1,2)
				if h.x>=0: insert(w,"humus",h,r.id,4); counts.humus+=1
		if counts.hollow>=LIMITS.hollow or not w.caves_enabled or w.caves.size()>=w.Caves.capacity(w) or w.Entities.tree_size(tree)<1.1: continue
		var entries:Array[Vector2i]=[]
		for d in w.DIRS:
			var p:Vector2i=root+d
			if safe_site(w,p,"hollow"): entries.append(p)
		if entries.size()<2: continue
		var r:=insert(w,"hollow",entries[0],tree.id)
		make_hollow(w,r,tree,entries[1]); counts.hollow+=1
	for c in w.caves.values():
		if c.kind!="hollow" or counts.roots>=2: continue
		var host:Dictionary=w.resources[c.host]
		var p:=choose_near(w,w.pos(host.cell),"roots",1,2)
		if p.x>=0:
			var root:=insert(w,"roots",p,host.id)
			root.root_cave=c.id; root.root_tile=[2,1]; counts.roots+=1
	for shrub in shrubs:
		if counts.roots>=LIMITS.roots: break
		var p:=choose_near(w,w.pos(shrub.cell),"roots",1,2)
		if p.x>=0: insert(w,"roots",p,shrub.id); counts.roots+=1
	for tree in trees:
		if counts.roots>=LIMITS.roots: break
		var p:=choose_near(w,w.pos(tree.cell),"roots",1,2)
		if p.x>=0: insert(w,"roots",p,tree.id); counts.roots+=1
	var cells:Array[Vector2i]=[]
	if modern:
		var shore:Dictionary={}
		for v in w.water_cells.values():
			var p:Vector2i=w.pos(v)
			for d:Vector2i in w.DIRS:
				var q:=p+d
				if w.inside(q) and not w.water_cells.has(w.key(q)):
					shore[p]=true;shore[q]=true
		for p:Vector2i in shore:cells.append(p)
	else:
		for y in range(2,w.map_height-2):
			for x in range(2,w.map_width-2): cells.append(Vector2i(x,y))
	cells.sort_custom(func(a,b):return w.Entities.hash_cell(w,a,53)<w.Entities.hash_cell(w,b,53))
	for kind in ["mud","sand","floating"]:
		for p in cells:
			if counts[kind]>=LIMITS[kind]: break
			if not safe_site(w,p,kind) or not w.Entities.More.near(w,p,kind,2).is_empty(): continue
			if w.totals.get("kanto_regional_ecology_v1",false) and not regional_shore(w,p,kind):continue
			if kind=="mud" and not w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d))): continue
			if kind=="sand" and (w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d)))!=modern): continue
			if kind=="sand" and not w.Caves.clear_surface(w,p): continue
			insert(w,kind,p); counts[kind]+=1
	w.totals.habitats053=true
	w._rebuild_geometry()
static func advance_hourly(w,state:Dictionary)->bool:
	if not w.totals.get("habitats053",false) and not w.totals.get("basic_nature_dec10",false):return true
	if not state.has("surface_flow"):state.surface_flow={}
	if not SurfaceFlow.advance_hourly(w,state.surface_flow):return false
	hourly(w,true);return true
static func hourly(w,flow_done:bool=false)->void:
	if not w.totals.get("habitats053",false) and not w.totals.get("basic_nature_dec10",false): return
	if not flow_done:SurfaceFlow.hourly(w)
	if w.minute%360==0:
		for c in w.caves.values():cave_fungus_hour(w,c)
	if w.minute%360==0 and w.totals.get("natural_entities_dec10",false):
		for a in w.animals.values():spin_web(w,a)
		for id in w.resource_kind_index.get("aquatic",[]):classify_reef(w,w.resources[id])
	var ids:Array=[]
	if w.expanded_formal_kanto:
		for kind in KINDS:ids.append_array(w.resource_kind_index.get(kind,[]))
	else:ids=w.resources.keys()
	ids.sort()
	# Host membership cannot change during this litter/humus transaction.
	# Preserve original resource insertion order, and check stock live.
	# The old nested scan visited every region resource for each litter.
	var humus_by_host:Dictionary={}
	var indexed:bool=w.expanded_formal_kanto and w.get_meta("exact_hourly_host_index",true)
	if indexed and w.minute%360==0:
		for id in w.resource_kind_index.get("humus",[]):
			var h:Dictionary=w.resources[id]
			var host_id:String=h.get("host","")
			if not humus_by_host.has(host_id):humus_by_host[host_id]=[]
			humus_by_host[host_id].append(h)
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind not in KINDS: continue
		var e:Dictionary=r.environment; e.age+=60; e.trampled=maxi(0,int(e.trampled)-6)
		if e.has("track") and w.minute-int(e.track.minute)>=w.Entities.Thermal.track_lifetime(r): e.erase("track")
		var s:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
		if r.kind in BASIC:basic_hourly(w,r,s);continue
		if r.kind in LATE:
			if r.kind=="vent":emit_vent(w,r)
			elif r.kind=="driftwood":drift(w,r)
			elif r.kind=="sediment" and w.minute%360==0:w.Entities.Heightfield.build_sandbar(w,r)
			continue
		var host:Dictionary=w.resources.get(r.get("host",""),{})
		if w.minute%360!=0: continue
		match r.kind:
			"litter":
				if r.stock<r.capacity and not host.is_empty() and host.stock>0 and host.environment.health>0 and w.Entities.free_tree(w,host):
					host.stock-=1; r.stock+=1
					w.totals.leaf_lost=int(w.totals.get("leaf_lost",0))+1
					log_flow(w,r.kind,"grown",1)
				if r.stock>0 and not s.is_empty() and s.moisture>=25:
					var humus:Dictionary={}
					var candidates:Array=humus_by_host.get(id,[]) if indexed else w.resources.values()
					for h in candidates:
						if h.kind=="humus" and h.get("host","")==id and h.stock<h.capacity: humus=h; break
					if not humus.is_empty():
						r.stock-=1; humus.stock+=1; log_flow(w,"litter","converted",1); log_flow(w,"humus","grown",1)
			"humus":
				if r.stock>0 and not s.is_empty() and s.moisture>=25 and s.fertility<=98:
					r.stock-=1; s.fertility+=2; log_flow(w,r.kind,"used",1)
			"bamboo","roots":
				if r.stock<r.capacity and r.stock>0 and not s.is_empty() and s.moisture>=30 and s.fertility>=20 and (r.kind!="roots" or host.get("environment",{}).get("health",0)>0):
					if w.Entities.PlantGrowth.nutrient_factor(float(s.fertility),20.0)>=0.8:
						r.stock+=1; s.fertility-=1; log_flow(w,r.kind,"grown",1)
				if r.kind=="roots" and not host.is_empty() and host.environment.health>0 and r.stock>0 and s.moisture>=30:
					var target:Dictionary=w.Entities.soil_at(w,w.pos(host.cell))
					if int(target.moisture)+4<int(s.moisture):
						s.moisture-=1; target.moisture+=1
					if r.has("root_cave") and r.stock>=2 and w.caves.has(r.root_cave):
						var tile:Dictionary=w.Caves.tile(w.caves[r.root_cave],w.pos(r.root_tile))
						if not tile.is_empty() and tile.stability<=97:
							r.stock-=1; log_flow(w,r.kind,"used",1); tile.stability+=3
							w.event("root_support","",{"resource":r.id,"cave":r.root_cave,"cell":r.root_tile.duplicate()})
			"floating":
				if r.stock<r.capacity and r.stock>0 and w.Entities.liquid_at(w,w.pos(r.cell)):
					r.stock+=1; log_flow(w,r.kind,"grown",1)
static func physical(w,a:Dictionary,r:Dictionary)->bool:
	return not a.has("underground") and a.attached=="" and w.Entities.reachable(w,a,r) and a.energy>=10 and (r.stock>0 or (r.kind=="lava" and r.environment.products.stone>0)) and r.environment.last_work!=w.minute and w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)<0.01
static func material_kind(r:Dictionary)->String:
	return STOCK_MATERIAL.get(r.get("kind"),"")
static func debit_material(w,r:Dictionary,kind:String,n:int)->bool:
	if n<=0 or not is_same(w.resources.get(r.get("id",""),{}),r):return false
	if r.get("kind")=="lava" and r.stock==0 and kind=="stone":
		if int(r.environment.products.stone)<n:return false
		r.environment.products.stone-=n;r.environment.last_work=w.minute;return true
	if material_kind(r)!=kind or r.stock<n:return false
	r.stock-=n;log_flow(w,r.kind,"used",n);r.environment.last_work=w.minute
	if r.stock==0 and r.kind!="hive":
		r.environment.health=0.0
		if r.kind=="bamboo":w.Entities.refresh_resource_geometry(w,r)
	return true
static func take_material(w,a:Dictionary,r:Dictionary,kind:String,n:int)->bool:
	if not physical(w,a,r) or n<=0:return false
	if w.animals.values().any(func(b):return b.get("rt_space",{}).get("host","")==r.id): return false
	if not debit_material(w,r,kind,n):return false
	w.event("habitat053_work",a.uid,{"resource":r.id,"action":"gather","amount":n})
	return true
static func work(w,a:Dictionary,r:Dictionary,action:String)->bool:
	if r.get("kind") not in KINDS or not physical(w,a,r): return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var s:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
	match action:
		"eat":
			if not ((r.kind in ["litter","bamboo"] and profile.diet=="tree") or (r.kind=="roots" and w.Profiles.rodent(a))): return false
			if r.kind=="bamboo" and w.animals.values().any(func(b):return b.get("rt_space",{}).get("host","")==r.id): return false
			r.stock-=1; log_flow(w,r.kind,"used",1)
			a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.food_satiation(a,1,4.0,profile))
			a.activity="eat_seed" if r.kind=="roots" else "eat_leaf"
			w.Experience.nutrition(w,a,"seed" if r.kind=="roots" else "leaf",1.0/w.Profiles.Size.demand(a,profile))
			if r.kind=="bamboo" and r.stock==0: r.environment.health=0.0; w.Entities.refresh_resource_geometry(w,r)
		"bath":
			if r.kind not in ["mud","sand"] or w.pos(a.cell)!=w.pos(r.cell) or a.hunger>=45 or a.thirst>=45: return false
			if r.kind=="mud":
				if int(s.moisture)<25: return false
				s.moisture-=1; w.totals.soil_evaporation=int(w.totals.get("soil_evaporation",0))+1
				a.cleanliness=maxf(0.0,float(a.cleanliness)-2.0)
			else:
				if int(s.moisture)>45: return false
				a.cleanliness=minf(100.0,float(a.cleanliness)+6.0)
			w.Entities.disturb(w,w.pos(r.cell),3)
			a.stress=maxf(0.0,float(a.stress)-2.0); a.entertainment=minf(100.0,float(a.entertainment)+2.0)
			NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.5)); a.activity="groom"
		"rest":
			if r.kind!="litter" or w.pos(a.cell)!=w.pos(r.cell) or a.hunger>=45 or a.thirst>=45: return false
			a.activity="sleep" if a.sleep_pressure>35 else "rest"
			w.Vitals.restore_energy(a,1.0,a.activity=="sleep")
		"hollow":
			if r.kind!="hollow" or not w.caves.has(r.get("cave","")) or w.pos(a.cell)!=w.pos(r.cell): return false
			return w.Rodents.approach_home(w,a,r.cave) if w.Profiles.rodent(a) else w.Caves.enter(w,a,r.cave,0)
		_: return false
	r.environment.last_work=w.minute
	w.event("habitat053_work",a.uid,{"resource":r.id,"action":action})
	return true
static func step(w,a:Dictionary)->void:
	var r:Dictionary=w.resources.get(w.resource_at(w.pos(a.cell)),{})
	if a.alive and not a.is_egg and not a.has("underground") and a.attached=="" and not w.Profiles.airborne(a) and w.Profiles.body_material(a)!="sludge":
		var slime:=slime_at(w,w.pos(a.cell))
		if slime>=8:
			NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-minf(3.0,float(slime)/16.0)))
			a.cleanliness=maxf(0.0,float(a.cleanliness)-minf(5.0,float(slime)/8.0))
			w.event("slime_contact",a.uid,{"cell":a.cell.duplicate(),"solute":slime})
	if r.get("kind")=="structure":
		w.Entities.Buildings.contact(w,a,r)
	if r.get("kind") in BASIC+LATE and r.stock>0 and a.alive and not a.is_egg and not a.has("underground") and a.attached=="" and not w.Profiles.airborne(a):
		match r.kind:
			"web":
				if not w.Profiles.capability(a,"climb"):
					NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-1.0))
					r.stock-=1;log_flow(w,r.kind,"used",1)
					if r.stock==0:r.environment.health=0.0
					w.event("surface_contact",a.uid,{"resource":r.id,"kind":r.kind})
			"puddle":
				if not frozen_puddle(w,r):a.cleanliness=maxf(0.0,float(a.cleanliness)-1.0)
				w.event("surface_contact",a.uid,{"resource":r.id,"kind":r.kind})
			"lava":
				if "FIRE" not in w.Profiles.get_profile(a).get("innate_energy",[]):w.Vitals.harm(w,a,8.0)
				w.event("surface_contact",a.uid,{"resource":r.id,"kind":r.kind})
			"quicksand":
				var s:Dictionary=w.soil.get(w.key(w.pos(a.cell)),{})
				if int(s.get("moisture",0))>=60:
					var cost:=clampf(float(w.Profiles.Size.mass_kg(w,a))/10.0,1.0,6.0)
					NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-cost))
					a.cleanliness=maxf(0.0,float(a.cleanliness)-4.0)
					w.Entities.disturb(w,w.pos(a.cell),4)
					w.event("surface_contact",a.uid,{"resource":r.id,"kind":r.kind})
			"vent":
				var traits:Dictionary=w.Entities.Thermal.physiology(a)
				if w.Entities.Thermal.ambient(w,a)>float(traits.optimum)+float(traits.tolerance):
					w.Vitals.harm(w,a,2.0)
					w.event("surface_contact",a.uid,{"resource":r.id,"kind":r.kind})
	if r.get("kind") in ["litter","mud","sand"] and not a.has("underground"):
		r.environment.trampled=mini(100,int(r.environment.trampled)+8)
		w.Entities.Thermal.track(w,a,r)
static func speed_factor(w,a:Dictionary,profile:Dictionary={})->float:
	if not w.environment_enabled or a.has("underground") or a.attached!="":return 1.0
	if profile.is_empty():profile=w.Profiles.get_profile(a)
	if w.Profiles.airborne(a,profile):return 1.0
	var at:Vector2i=w.pos(a.cell)
	if not w.ambient_energy.is_empty() and slime_at(w,at)>=8 and w.Profiles.body_material(a,profile)!="sludge":return 0.45
	var r:Dictionary=w.resources.get(w.resource_at(at),{})
	if r.get("kind")=="mud":
		var s:Dictionary=w.soil.get(w.key(at),{})
		return 0.65 if int(s.get("moisture",0))>=25 else 0.9
	if r.get("kind")=="sand": return 0.82
	if r.get("kind")=="structure":return float(w.Entities.Buildings.TYPES.get(w.Entities.Buildings.type_of(r),{}).get("contact_speed",1.0))
	if int(r.get("stock",0))>0:
		if r.kind=="web" and not bool(profile.get("climb",false)):return 0.45
		if r.kind=="puddle":return 0.55 if frozen_puddle(w,r) else 0.8
		if r.kind=="mound":return 0.88
		if r.kind=="rubble":return 0.76
		if r.kind=="sediment":return 0.83
		if r.kind=="quicksand":
			var s:Dictionary=w.soil.get(w.key(at),{})
			return 0.25 if int(s.get("moisture",0))>=60 else 0.82
	return 1.0
static func opportunistic(w,a:Dictionary)->bool:
	if not w.totals.get("habitats053",false) or not w.Profiles.mobile(a) or w.Profiles.flies(a) or a.attached!="" or a.has("underground") or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.energy<10 or w.Defense.active(a) or w.duel_of(a.uid)!="" or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or w.Tribes.on_duty(w,a.uid) or a.has("material_carry") or a.has("material_job") or a.has("cave_food") or a.has("meat_carry"): return false
	var here:Vector2i=w.pos(a.cell); var diet:String=w.Profiles.get_profile(a).diet
	var desired:Array=[]
	if a.hunger>=45 and a.thirst<78: desired=["litter","bamboo"] if diet=="tree" else ["roots"] if w.Profiles.rodent(a) else []
	elif a.thirst<45 and a.hunger<38 and a.energy<35: desired=["hollow","litter"]
	elif a.hunger<35 and a.thirst<40 and a.energy>=55 and a.entertainment<60 and w.minute%60==0: desired=["mud","sand"]
	if desired.is_empty(): return false
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if w.spatial_motion_enabled: blocked.merge(w.SpatialMotion.ground_mask(w,a),true)
	var distances:=Reach.distances(w,here,6,blocked)
	var best:Dictionary={}; var cost:=7
	var candidates:Array=[]
	if w.expanded_formal_kanto:
		for kind in desired:
			for id in w.indexed_resource_ids(kind,here,7):candidates.append(w.resources[id])
	else:candidates=w.resources.values()
	for r in candidates:
		if r.kind not in desired or r.stock<=0 or r.environment.last_work==w.minute: continue
		var action:String="eat" if r.kind in ["bamboo","roots"] or (r.kind=="litter" and a.hunger>=45) else "rest" if r.kind=="litter" else "hollow" if r.kind=="hollow" else "bath"
		if r.kind=="hollow" and (not w.caves_enabled or not w.caves.has(r.get("cave","")) or w.Caves.required_width(a)>36): continue
		if r.kind in ["mud","sand"]:
			var soil:Dictionary=w.soil.get(w.key(w.pos(r.cell)),{})
			if (r.kind=="mud" and int(soil.get("moisture",0))<25) or (r.kind=="sand" and int(soil.get("moisture",100))>45): continue
		var sites:Array=[w.pos(r.cell)] if action in ["bath","rest","hollow"] else w.available_cells(r,false)
		for p in sites:
			if not distances.has(p) or not w.walkable(p) or int(distances[p])>=cost: continue
			best={"id":r.id,"goal":p,"action":action}; cost=int(distances[p])
	if best.is_empty(): return false
	if best.action=="eat":
		var primary:Dictionary=w.nearest(a,diet)
		if not primary.is_empty() and cost>=int(primary.distance): return false
	if w.approach(a,{"id":"","goal":best.goal},"crawl"):
		return work(w,a,w.resources[best.id],best.action)
	return a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)!=here
static func underground_roots(w,a:Dictionary,c:Dictionary)->bool:
	if a.hunger<38 or a.thirst>=48 or a.energy<10 or a.underground.has("motion") or a.underground.has("local_point") or a.hp<=0: return false
	if int(c.get("fungus_input",0))>0 and cave_fungus_eat(w,a,c):return true
	if not w.Profiles.rodent(a):return false
	for r in w.resources.values():
		if r.kind!="roots" or r.get("root_cave","")!=c.id or r.stock<=0 or r.environment.last_work==w.minute: continue
		var goal:Vector2i=w.pos(r.root_tile)
		if w.pos(a.underground.cell)==goal:
			r.stock-=1; log_flow(w,r.kind,"used",1); r.environment.last_work=w.minute
			a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.food_satiation(a,1,4.0,w.Profiles.get_profile(a)))
			a.activity="eat_seed"
			w.Experience.nutrition(w,a,"seed",1.0/w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))
			w.event("habitat053_work",a.uid,{"resource":r.id,"action":"root_browse","cave":c.id,"cell":r.root_tile.duplicate()})
			return true
		var path:Array=w.Caves.path(c,w.pos(a.underground.cell),goal,w.Caves.required_width(a),w.Caves.blocked(w,c.id,a.uid))
		if path.size()>1:
			w.Caves.request_move(w,a,goal); return true
	return false
static func water_contact(w,a:Dictionary,p:Vector3)->bool:
	if not w.totals.get("habitats053",false) or not w.Profiles.rodent(a) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or a.get("rt_space",{}).get("action") not in ["swim","water_dive"] or p.z!=0 or w.Motor.point3(w,a).distance_to(p)>0.001: return false
	var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	if p.distance_to(Vector3(cell.x*32,cell.y*32,0))>8.0: return false
	var r:Dictionary=w.resources.get(w.resource_at(cell),{})
	if r.get("kind")!="floating" or r.stock<=0 or not w.Entities.liquid_at(w,cell) or r.environment.last_work==w.minute: return false
	if a.hunger>=30:
		r.stock-=1; log_flow(w,r.kind,"used",1)
		a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.food_satiation(a,1,4.0,w.Profiles.get_profile(a)))
		w.Experience.nutrition(w,a,"seed",1.0/w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))
		r.environment.last_work=w.minute
		w.event("habitat053_work",a.uid,{"resource":r.id,"action":"water_graze"})
		return true
	if a.energy<55 and a.thirst<45 and float_fits(w,a,r) and not a.rt_space.has("float_site") and not a.rt_space.has("float_done"):
		if w.animals.values().any(func(b):return b.uid!=a.uid and b.get("rt_space",{}).get("float_site","")==r.id): return false
		a.rt_space.float_site=r.id; a.rt_space.float_until=w.minute+10; a.rt_space.float_done=true
		r.environment.last_work=w.minute
		w.event("habitat053_work",a.uid,{"resource":r.id,"action":"float_rest"})
		return true
	return false
static func float_fits(w,a:Dictionary,r:Dictionary)->bool:
	return r.get("kind")=="floating" and r.stock>=4 and w.Caves.required_width(a)<=minf(28.0,12.0+float(r.stock)*1.5) and w.Profiles.Size.mass_kg(w,a)<=float(r.stock)*0.5
static func float_supported(w,a:Dictionary,j:Dictionary,rs:Dictionary,water:Dictionary,now:int)->bool:
	var r:Dictionary=rs.get(j.get("float_site",""),{})
	if not float_fits(w,a,r) or j.get("action")!="swim" and j.get("action")!="water_dive" or not w.Profiles.rodent(a) or not w.Combat.integral(j.get("float_until")) or int(j.float_until)<0 or int(j.float_until)>now+10: return false
	var p:Vector3=w.Motor.unpack3(j.point)
	var cell:Vector2i=w.pos(r.cell)
	return water.has(w.key(cell)) and p.distance_to(Vector3(cell.x*32,cell.y*32,0))<=8.001
static func hold_float(w,a:Dictionary)->bool:
	var j:Dictionary=a.get("rt_space",{})
	if not j.has("float_site"): return false
	if j.get("returning",false) or w.minute>=int(j.float_until) or a.thirst>=45 or a.hunger>=45 or not float_supported(w,a,j,w.resources,w.water_cells,w.minute) or not w.Entities.liquid_at(w,w.pos(w.resources[j.float_site].cell)):
		j.erase("float_site"); j.erase("float_until"); return false
	a.activity="rest"; j.velocity=0.0
	return true
static func float_tick(w,a:Dictionary)->bool:
	if not hold_float(w,a): return false
	w.Vitals.restore_energy(a,1.0)
	return true
static func valid(w,rs:Dictionary,water:Dictionary,totals:Dictionary,enabled:bool,soil:Dictionary,cs:Dictionary)->bool:
	var sums:Dictionary={}; var counts:Dictionary={}
	for kind in KINDS: sums[kind]=0; counts[kind]=0
	for r in rs.values():
		if r.kind not in KINDS: continue
		var flag:String="natural_entities_dec10" if r.kind in LATE else "shells_installed" if r.kind=="shell" else "basic_nature_dec10" if r.kind in BASIC else "habitats053"
		if not enabled or not totals.get(flag,false) or not r.has("environment") or not r.occupants.is_empty() or r.capacity!=CAP[r.kind] or r.id!=r.kind+":habitat053_%d_%d"%[r.cell[0],r.cell[1]]: return false
		var wet:bool=r.kind in ["floating","driftwood"]
		if water.has(w.key(w.pos(r.cell)))!=wet or (not wet and not soil.has(w.key(w.pos(r.cell)))): return false
		counts[r.kind]+=1; sums[r.kind]+=int(r.stock)
		if counts[r.kind]>LIMITS[r.kind]: return false
		if r.kind=="bamboo" and (r.stock==0)!=(r.environment.health==0): return false
		# Shells can remain stranded after a legitimate shoreline recession.
		if r.kind=="shell" and (r.stock==0)!=(r.environment.health==0):return false
		if r.kind in ["web","mound","lava"] and (r.stock==0)!=(r.environment.health==0):return false
		if r.kind in LATE and (r.stock==0)!=(r.environment.health==0):return false
		if r.kind in ["web","hive"]:
			var source:Dictionary=rs.get(r.get("host",""),{})
			if source.get("kind")!=("tree" if r.kind=="web" else "flower") or w.distance(w.pos(source.cell),w.pos(r.cell))>2:return false
		if r.kind in ["litter","roots","bamboo","hollow","humus"]:
			var host:Dictionary=rs.get(r.get("host",""),{})
			var allowed:Array=["tree","shrub"] if r.kind=="roots" else ["litter"] if r.kind=="humus" else ["tree"]
			if host.get("kind") not in allowed or w.distance(w.pos(r.cell),w.pos(host.cell))>(1 if r.kind=="hollow" else 3): return false
		if r.kind=="roots" and (r.has("root_cave") or r.has("root_tile")):
			var root_c:Dictionary=cs.get(r.get("root_cave",""),{})
			if root_c.get("kind")!="hollow" or root_c.get("host")!=r.host or not w.Caves.coord(r.get("root_tile")) or w.pos(r.root_tile)!=Vector2i(2,1) or w.Caves.tile(root_c,w.pos(r.root_tile)).get("room")!="rest": return false
		if r.kind=="hollow":
			var c:Dictionary=cs.get(r.get("cave",""),{})
			if c.get("kind")!="hollow" or c.get("site")!=r.id or c.get("host")!=r.host: return false
	for kind in KINDS:
		var total:=0
		for flow in ["created","grown","used","converted"]:
			var v:Variant=totals.get("habitat053_"+kind+"_"+flow,0)
			if not w.Combat.integral(v) or v<0: return false
			total+=int(v)*(1 if flow in ["created","grown"] else -1)
		if total!=sums[kind]: return false
	var deposited:Variant=totals.get("surface_sediment_deposited",0)
	if not w.Combat.integral(deposited) or deposited<0 or deposited>totals.get("surface_sediment",0) or deposited!=totals.get("habitat053_sediment_grown",0) or totals.get("habitat053_sediment_created",0)!=0:return false
	for c in cs.values():
		var left:=0
		for t in c.tiles.values():
			var n:Variant=t.get("fungus",0)
			if not w.Combat.integral(n) or n<0 or n>8 or n>0 and (c.kind!="mountain" or t.room not in ["hall","chamber","storage","rest"]):return false
			left+=int(n)
		for k in ["fungus_nutrient","fungus_input","fungus_eaten","fungus_decayed"]:
			if not w.Combat.integral(c.get(k,0)) or c.get(k,0)<0:return false
		if c.get("fungus_nutrient",0)>64 or int(c.get("fungus_input",0))!=left+int(c.get("fungus_nutrient",0))+int(c.get("fungus_eaten",0))+int(c.get("fungus_decayed",0)):return false
	return true
