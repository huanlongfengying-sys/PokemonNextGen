extends RefCounted
## One bounded player need planner. It uses native terrain/path ownership,
## player intents and the real bag/resource transactions. No per-actor AI loop.
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
var mind:Dictionary=Brain.fresh()
var project:=""
var project_retry:Dictionary={}
var task:Dictionary={}
var social_due:=-1
var research_due:=-1
var enabled:=false
var status:="手动"
var goal:=""
var cooldown:=0.0
var last_world:=0
var hygiene_minute:=-1
var rejected:Dictionary={}
var active_intent:Dictionary={}
var radius:=24
var searches:=0
var last_search_cells:=0
var scan:Dictionary={}
var explored:Dictionary={}
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
func reset(g,on:bool)->void:
	if not on and not task.is_empty() and task.get("kind")=="craft":g.cancel_craft("托管任务取消")
	task={};project=mind.aim if on else "";project_retry={}
	enabled=on;goal="";cooldown=0;rejected.clear();active_intent={};scan={};radius=24;status="观察需求" if on else "手动"
	g.player_nav_cancel()
	if not on:g.player_survival.activity="awake"
func set_activity(g,activity:String)->void:
	if g.player_survival.activity==activity:return
	g.player_nav_cancel()
	g.player_survival.activity=activity
	g.ecology.event("player_auto_activity","",{"activity":activity,"cell":g.ecology.xy(g.cell)})
	g.live_save_dirty=true
func bag_food(w,thirst:bool)->String:
	return Brain.bag_food(w,E.counts(w),E.GOODS,thirst)
func source(g,p:Vector2i,kind:String)->Dictionary:
	var w=g.ecology;var id:String=w.resource_at(p)
	var r:Dictionary=w.resources.get(id,{})
	var B=w.Entities.Buildings
	if kind.begins_with("place:"):
		var item:=kind.trim_prefix("place:")
		if not B.layer_allowed(w,p,item):return {}
		if not mind.home.is_empty() and mind.home.region==g.region_active and w.distance(p,w.pos(mind.home.cell))>8:return {}
		return {"kind":"auto_place","uid":item,"point":p}
	if kind.begins_with("station:"):
		if B.station_matches(r,kind.trim_prefix("station:")) and B.same_level(w,r,w.Trainer.PLAYER):return {"kind":"resource_approach","uid":id,"point":p}
		return {}
	if kind.begins_with("fuel:"):
		if B.station_matches(r,kind.trim_prefix("fuel:")) and B.same_level(w,r,w.Trainer.PLAYER):
			return {"kind":"resource_build_extinguish" if B.lit(w,r) else "resource_build_fuel","uid":id,"point":p}
		return {}
	if kind.begins_with("storewater"):
		if B.water_capacity(B.type_of(r))>0 and B.same_level(w,r,w.Trainer.PLAYER) and B.network_room(B.network_stores(w,r))>=5:return {"kind":"resource_build_water_store","uid":id,"point":p}
		return {}
	if kind=="fill":
		if B.water_capacity(B.type_of(r))>0 and B.same_level(w,r,w.Trainer.PLAYER) and B.network_water(w,r)>=5:return {"kind":"resource_build_water_fill","uid":id,"point":p}
		if w.water_cells.has(w.key(p)) and w.Entities.potable_at(w,p):
			r=w.Entities.Basins.at(w,p)
			if r.get("stock",0)>=5:return {"kind":"resource_fill","uid":r.id,"point":p}
		if r.get("kind")=="spring" and r.get("stock",0)>=5:return {"kind":"resource_fill","uid":id,"point":p}
		return {}
	if kind.begins_with("sow:"):
		if not w.Entities.Berries.can_plant(w,kind.trim_prefix("sow:"),p):return {}
		if not mind.home.is_empty() and mind.home.region==g.region_active and w.distance(p,w.pos(mind.home.cell))>8:return {}
		return {"kind":"auto_sow","uid":kind.trim_prefix("sow:"),"point":p}
	if kind.begins_with("collect:"):
		var item:=kind.trim_prefix("collect:")
		if item=="ECO_FIBER" and r.get("kind")=="grass" and r.stock>0 and r.get("environment",{}).get("health",0)>=15:return {"kind":"resource_fiber","uid":id,"point":p}
		if S.material_item(w,r)==item and item!="":
			if not S.safe_work(w,r):return {}
			var material:=S.material_kind(r)
			var alive:bool=r.kind in ["tree","rock"] and r.environment.health>0
			if alive or w.Materials.source_stock(w,r,material)>0:return {"kind":"resource_break" if alive else "resource_material","uid":id,"point":p}
		if w.Entities.Berries.id_of(r)!=item:return {}
		kind="food"
	if kind=="water":
		if B.water_capacity(B.type_of(r))>0 and B.same_level(w,r,w.Trainer.PLAYER) and B.network_water(w,r)>0:return {"kind":"resource_build_water_drink","uid":id,"point":p}
		if w.water_cells.has(w.key(p)) and w.Entities.potable_at(w,p):
			r=w.Entities.Basins.at(w,p);id=str(r.get("id",""))
			if r.get("stock",0)>0:return {"kind":"resource_drink","uid":id,"point":p}
		if r.get("kind")=="spring" and r.get("stock",0)>0:return {"kind":"resource_drink","uid":id,"point":p}
	elif kind in ["sleep","rest"]:
		var bonus:float=w.Entities.Buildings.sleep_bonus(r) if kind=="sleep" else w.Entities.Buildings.rest_bonus(r)
		if bonus>1.0:return {"kind":"resource_build_"+kind,"uid":id,"point":p}
	else:
		var b=w.Entities.Berries
		if not b.wild_food(b.id_of(r)):return {}
		if r.get("kind")=="berry" and r.get("stock",0)>0:return {"kind":"resource_pickup","uid":id,"point":p}
		if b.is_plant(r) and r.environment.health>0 and r.environment.products.fruit>0:return {"kind":"resource_harvest","uid":id,"point":p}
	return {}
func rejected_key(q:Dictionary)->String:return str(q.get("kind",""))+":"+str(q.get("uid",""))+":"+str(q.get("point",Vector2i.ZERO))
func search(g,kind:String,limit:int=24,wide:bool=false)->Dictionary:
	var w=g.ecology
	var start:Vector2i=g.cell
	if scan.get("start")!=start or scan.get("kind")!=kind or scan.get("limit")!=limit or scan.get("wide")!=wide or scan.get("map")!=g.map_id or scan.get("world")!=w.get_instance_id():
		var seed:Array[Vector2i]=[start]
		scan={"start":start,"kind":kind,"limit":limit,"wide":wide,"exits":{},"world":w.get_instance_id(),"map":g.map_id,"blocked":g.player_nav_mask(),"queue":seed,"seen":{start:true},"prev":{},"read":0,"points":{}}
		searches+=1
	var blocked:Dictionary=scan.blocked
	var queue:Array[Vector2i]=scan.queue
	var seen:Dictionary=scan.seen
	var prev:Dictionary=scan.prev
	var read:int=scan.read
	var t:=Time.get_ticks_usec()
	var stop:=read+160
	while read<queue.size() and read<stop:
		var at:Vector2i=queue[read];read+=1
		var candidates:Array[Dictionary]=[]
		for d in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
			var p:Vector2i=at+d
			if not w.inside(p) or (not wide and not g.in_bounds(p,g.current)):continue
			if not scan.points.has(p):scan.points[p]=source(g,p,kind)
			var q:Dictionary=scan.points[p]
			if q.is_empty() or rejected.get(rejected_key(q),0)>Time.get_ticks_msec():continue
			if q.kind in ["auto_place","auto_sow"]:
				if at==p or w.distance(at,p)!=1:continue
			elif not g.player_intent_ready(q,at):continue
			candidates.append(q)
		# Pick up already-harvested food before taking more off a plant.
		candidates.sort_custom(func(a,b):return int(a.kind=="resource_pickup")>int(b.kind=="resource_pickup"))
		if not candidates.is_empty() and (at==start or w.SpatialMotion.player_clear(w,at,at)):
			var q:Dictionary=candidates[0].duplicate()
			var route:Array[Vector2i]=[]
			var c:=at
			while c!=start:
				route.push_front(c);c=prev[c]
			q.route=route;q.stand=at;last_search_cells=read;scan={}
			return seam_route(g,q) if wide else q
		for d in w.DIRS:
			var p:Vector2i=at+d
			if not w.inside(p):
				if wide:
					var next:String=Atlas.neighbor(g.region_active,d)
					if next!="" and not scan.exits.has(next):scan.exits[next]={"at":at,"delta":d}
				continue
			if seen.has(p) or (not wide and not g.in_bounds(p,g.current)) or w.distance(start,p)>limit or blocked.has(w.key(p)) or not w.walkable(p) or not w.Entities.Heightfield.edge_allowed(w,at,p):continue
			seen[p]=true;prev[p]=at;queue.append(p)
		if Time.get_ticks_usec()-t>=1200:break
	last_search_cells=read
	if read<queue.size():
		scan.read=read;return {"pending":true}
	if wide and not scan.exits.is_empty():
		var ids:Array=scan.exits.keys()
		ids.sort_custom(func(a,b):return exploration_score(g,a,scan.exits[a].at)>exploration_score(g,b,scan.exits[b].at))
		var target:String=ids[0];var e:Dictionary=scan.exits[target]
		var route:Array[Vector2i]=[];var c:Vector2i=e.at
		while c!=start:
			route.push_front(c);c=prev[c]
		var q:Dictionary={"kind":"auto_cross","uid":target,"point":e.at,"stand":e.at,"route":route,"delta":e.delta}
		scan={}
		return seam_route(g,q)
	scan={}
	return {}
func exploration_score(g,id:String,p:Vector2i)->float:
	var age:float=float(g.ecology.minute-int(explored.get(id,-100000)))
	return minf(1440.0,age)*0.3+float(Atlas.tile(id).get("moisture",0.5))*50.0-float(g.ecology.distance(g.cell,p))
func seam_route(g,q:Dictionary)->Dictionary:
	var route:Array[Vector2i]=[]
	var last:Vector2i=g.cell
	for p in q.route:
		if not g.in_bounds(p,g.current):
			return {"kind":"auto_cross","uid":"seam","point":last,"stand":last,"route":route,"delta":p-last}
		route.append(p);last=p
	return q
func issue(g,q:Dictionary)->void:
	var w=g.ecology
	g.player_nav_cancel()
	if q.kind in ["auto_place","auto_sow","auto_cross"]:
		task=q.duplicate();task.world=w.get_instance_id();task.map=g.map_id
		g.player_nav_path=q.route;g.player_nav_goal=q.stand;g.player_nav_world=w.get_instance_id();g.player_nav_map=g.map_id
		g.player_survival.activity="awake";return
	g.player_intent={"kind":q.kind,"uid":q.uid,"point":q.point,"map":g.map_id,"world":w.get_instance_id(),"deadline":Time.get_ticks_msec()+maxi(25000,ceili(float(q.route.size())*maxf(0.15,g.step_duration)*3000.0)+10000),"auto":true,"value":q.get("value","")}
	active_intent=g.player_intent.duplicate()
	g.player_intent_clock=0.0
	g.player_nav_path=q.route
	g.player_nav_goal=q.stand;g.player_nav_world=w.get_instance_id();g.player_nav_map=g.map_id
	g.player_survival.activity="awake"
	g.player_intent_tick(0.0)
func receipt(g,q:Dictionary,ok:bool)->void:
	if not q.get("auto",false):return
	Brain.remember(mind,str(q.kind),ok,g.region_active,g.ecology.minute)
	g.live_save_dirty=true
	active_intent={}
	if not ok:
		rejected[rejected_key(q)]=Time.get_ticks_msec()+8000
		cooldown=0.6
	else:
		cooldown=0.2;radius=24
func observed_facilities(g)->Dictionary:
	return g.ecology.Entities.Buildings.station_catalog(g.ecology,g.cell,32)
func food_stock(w)->int:
	return Brain.food_stock(w,E.counts(w),E.GOODS)
func finish_task(g)->void:
	if task.is_empty():return
	var w=g.ecology;var q:=task;task={}
	var ok:=false
	if q.kind=="craft":ok=int(E.counts(w).get(q.item,0))>int(q.before)
	elif q.world==w.get_instance_id() and q.map==g.map_id and q.stand==g.cell:
		if q.kind=="auto_cross":
			for d in g.STEPS:
				if g.STEPS[d]!=q.delta:continue
				var prior:String=g.region_active
				ok=g.request_step(d)
				if ok and q.uid!="seam":explored[prior]=w.minute
				break
			if ok:
				w.event("player_auto_explore","",{"from":g.region_active,"target":q.uid,"cell":w.xy(q.stand)})
				scan={};cooldown=0
		elif q.kind=="auto_place":
			ok=w.Entities.Buildings.place(w,g.player_survival,q.uid,q.point,g.cell)
		elif q.kind=="auto_sow" and g.player_survival.energy>=2:
			ok=w.Entities.Berries.plant_selected(w,q.uid,g.cell,q.point,w.Trainer.PLAYER)
			if ok:S.spend(g.player_survival,2)
		if ok:g.refresh_building();g.player_gesture("","work")
	if not ok:
		rejected[rejected_key(q)]=Time.get_ticks_msec()+8000
		project_retry[project]=w.minute+30;project=""
	Brain.remember(mind,str(q.kind),ok,g.region_active,w.minute);g.live_save_dirty=true
func choose_project(g,facilities:Dictionary)->String:
	return Brain.choose_project(mind,E.counts(g.ecology),facilities,project_retry,g.ecology.minute,E.GOODS)
func search_work(g,kind:String,label:String,limit:int=24)->bool:
	var q:=search(g,kind,limit)
	if q.get("pending",false):status=label;cooldown=0;return true
	if not q.is_empty():status=label;issue(g,q);return true
	return false
func productive(g)->bool:
	var w=g.ecology;var bag:=E.counts(w);var B=w.Entities.Buildings
	if mind.home.is_empty() or mind.home.region!=g.region_active:
		mind.home={"region":g.region_active,"cell":w.xy(g.cell)}
		project="";g.live_save_dirty=true
	# First equip already-owned usable tools, without flipping an equipped slot.
	var gear:=Brain.equipment_choice(g.player_equipment,E.GOODS)
	if gear!="":
		g.queue_gear("equip",gear,true);return true
	if bag.get("ECO_CANTEEN",0)>0 and bag.get("ECO_CANTEEN_FULL",0)==0 and int(project_retry.get("fill",-1))<=w.minute:
		if search_work(g,"fill","储备饮水"):return true
		project_retry.fill=w.minute+60
	if food_stock(w)<3 and int(project_retry.get("food",-1))<=w.minute:
		if search_work(g,"food","储备食物"):return true
		project_retry.food=w.minute+60
	var facilities:=observed_facilities(g)
	if project=="" or int(project_retry.get(project,-1))>w.minute:
		project=choose_project(g,facilities);mind.aim=project;g.live_save_dirty=true
	if project=="":
		if g.player_survival.energy>55 and food_stock(w)>=5 and int(project_retry.get("farm",-1))<=w.minute:
			for id in bag:
				if w.Entities.Berries.wild_food(id) and bag[id]>=3:
					if search_work(g,"sow:"+str(id),"开垦树果",12):return true
					break
			project_retry.farm=w.minute+180
		return false
	if B.TYPES.has(project) and facilities.has(project) or not B.TYPES.has(project) and bag.get(project,0)>0:
		project="";mind.aim="";return false
	var step:=Brain.next_step(project,1,bag,facilities,E.RECIPES,E.GOODS,B.TYPES)
	var name:String=w.individual.catalog.display_name("items",str(step.get("item",project)))
	match step.kind:
		"ready":
			if B.TYPES.has(project) and search_work(g,"place:"+project,"建设 "+name,12):return true
		"place":
			if search_work(g,"place:"+str(step.item),"建设 "+name,12):return true
		"collect":
			# Switch to matching mining/woodworking tool only when it exists.
			var tools:=["ECO_FORGED_BLADE","ECO_METAL_BLADE","ECO_STONE_BLADE"] if step.item=="ECO_WOOD" else ["ECO_FORGED_HAMMER","ECO_METAL_HAMMER","ECO_STONE_HAMMER"] if step.item in ["ECO_STONE","ECO_RAW_METAL"] else []
			for item in tools:
				if bag.get(item,0)>0:
					if g.player_equipment.slots.get("hand","")!=item:g.queue_gear("equip",item,true);return true
					break
			if search_work(g,"collect:"+str(step.item),"采集 "+name,32):return true
		"fuel":
			if search_work(g,"fuel:"+str(step.item),"准备炉火",32):return true
		"craft":
			if step.station!="" and B.nearby(w,g.cell,step.station).is_empty():
				if search_work(g,"station:"+str(step.station),"前往生产设施",32):return true
			elif E.can_work(w,g.player_equipment,g.player_survival,step.recipe)=="" and E.heat_remaining(w,g.cell,E.RECIPES[step.recipe]):
				task={"kind":"craft","item":step.item,"before":bag.get(step.item,0)}
				g.queue_gear("craft",step.recipe,true);status="制作 "+name;return true
	project_retry[project]=w.minute+90
	Brain.remember(mind,"project:"+project,false,g.region_active,w.minute)
	project="";return false
func social_action(g)->bool:
	var w=g.ecology
	if w.minute<social_due:return false
	social_due=w.minute+60
	if not w.trainers.has(w.Trainer.PLAYER):return false
	var best:Dictionary={};var score:=-1.0
	var can_join:bool=w.Trainer.slot(w,w.Trainer.PLAYER)>=0 and E.counts(w).get("POKEBALL",0)>0
	for a in w.animals.values():
		if a.get("custody","")!="wild" or not a.alive or a.is_egg or a.hp<=0 or a.has("underground") or not w.visible_body(a):continue
		if w.distance(g.cell,w.pos(a.cell))>3 or not w.Trainer.contact(w,w.Trainer.PLAYER,g.cell,a,3) or not w.Trainer.quiet(w,a) or w.Defense.active(a):continue
		var relation:Dictionary=w.Trainer.relation(a,w.Trainer.PLAYER)
		if relation.last_contact>=0 and w.minute-int(relation.last_contact)<60:continue
		var interest:float=w.Trainer.willingness(a,w.Trainer.PLAYER)
		if interest>score:score=interest;best=a
	if best.is_empty():return false
	var kind:="join" if can_join and score>=0.65 else "greet"
	var empty_route:Array[Vector2i]=[]
	issue(g,{"kind":kind,"uid":best.uid,"point":w.pos(best.cell),"stand":g.cell,"route":empty_route,"value":"POKEBALL"})
	status="邀请伙伴" if kind=="join" else "与宝可梦交流"
	return true
func study(g)->bool:
	var w=g.ecology
	if w.minute<research_due or g.player_survival.energy<75 or g.player_survival.hunger>30 or g.player_survival.thirst>30 or g.player_skills.practice_wait>0:return false
	if not g.native_avatar.active() or w.biology_pending():return false
	var B=w.Entities.Buildings
	for r in B.providers(w,"training",g.cell,2):
		if not B.near(w,r,g.cell) or r.building.get("builder","") not in [w.Trainer.PLAYER,"trainer:public_works"]:continue
		if not g.building_action(r,"practice"):continue
		research_due=w.minute+60
		Brain.remember(mind,"exercise",true,g.region_active,w.minute)
		g.live_save_dirty=true
		return true
	return false
func safe_sleep(g)->bool:
	var w=g.ecology
	for a in w.animals.values():
		if not a.alive or a.hp<=0 or a.is_egg or a.get("custody","")!="wild" or a.has("underground"):continue
		if w.distance(g.cell,w.pos(a.cell))<=3 and (w.rampage_ids.has(a.uid) or w.duel_of(a.uid)!=""):return false
	return true
# Underground coordinates are not surface coordinates. Use the existing
# cave navigation and portal transactions, never the surface source scan.
func cave_route(g,targets:Array)->bool:
	targets.sort_custom(func(a,b):return a.distance_squared_to(g.cell)<b.distance_squared_to(g.cell))
	for p in targets:
		var route:Array[Vector2i]=g.player_nav_route(p)
		if p!=g.cell and route.is_empty():continue
		g.player_nav_path=route;g.player_nav_goal=p;g.player_nav_world=g.ecology.get_instance_id();g.player_nav_map=g.map_id;g.player_nav_failures=0;g.player_nav_retry=0.0
		g.player_survival.activity="awake"
		return true
	return false
func cave_safe(g,c:Dictionary)->bool:
	var w=g.ecology
	for a in w.animals.values():
		if a.get("underground",{}).get("cave","")!=c.id or not a.alive or a.is_egg:continue
		if w.distance(g.cell,w.pos(a.underground.cell))<=3 and (w.rampage_ids.has(a.uid) or w.duel_of(a.uid)!=""):return false
	return true
func cave_tick(g,delta:float)->void:
	var w=g.ecology;var s:Dictionary=g.player_survival
	if s.hp<=0:enabled=false;g.player_nav_cancel();status="生命耗尽";return
	if not g.player_nav_path.is_empty() or g.player_nav_goal.x>=0 or not g.survival_food_pending.is_empty():return
	cooldown=maxf(0,cooldown-delta)
	if cooldown>0:return
	cooldown=0.5
	var c:Dictionary=w.caves.get(w.cave_player.get("cave",""),{})
	if c.is_empty():return
	if s.activity=="sleep" and s.thirst<62 and s.hunger<65 and (s.sleep_pressure>8 or s.energy<80):return
	if s.activity=="rest" and s.thirst<55 and s.hunger<55 and (s.energy<80 or s.hp<75):return
	if s.activity!="awake":set_activity(g,"awake")
	if s.thirst>=48:
		if S.cave_drink(w,s,c,g.cell):
			status="饮用地下暗河";g.live_save_dirty=true;return
		if int(c.get("river",{}).get("stock",0))>0:
			var banks:Array=[]
			for k in c.river.get("banks",[]):
				var q:Vector2i=w.Caves.point(k)
				if q!=g.cell:banks.append(q)
			if cave_route(g,banks.slice(0,16)):
				status="寻找地下水源";return
		var drink:=bag_food(w,true)
		if drink!="":g.player_eat_request(drink);status="使用携带饮水";return
	if s.hunger>=48:
		var food:=bag_food(w,false)
		if food!="":g.player_eat_request(food);status="食用携带食物";return
	if s.thirst<65 and s.hunger<65 and cave_safe(g,c):
		if s.sleep_pressure>=60 or s.energy<22 and s.sleep_pressure>=35:set_activity(g,"sleep");status="洞内睡眠";return
		if s.energy<40 or s.hp<70:set_activity(g,"rest");status="洞内休息";return
	# No surface forage or crafting through rock; leave through an open
	# actual portal when underground supplies are insufficient.
	var exits:Array=[]
	for e in c.portals:
		if e.get("aquatic",false) or not e.open:continue
		var q:Vector2i=w.pos(e.inside)
		if q==g.cell:
			if g.mountain_portal():
				scan={};active_intent={};task={};goal="";status="返回地表";return
		else:exits.append(q)
	if cave_route(g,exits):status="寻找洞穴出口";return
	status="出口受阻，稍后重试";cooldown=2.0

func tick(g,delta:float)->void:
	if not enabled or g.ecology==null:return
	var w=g.ecology
	if last_world!=w.get_instance_id():
		last_world=w.get_instance_id();hygiene_minute=-1;active_intent={};task={};scan={};rejected.clear();radius=24
	if w.biology_pending() or g.busy or g.dialog_open or g.autosave_suspended or not g.region_pending.is_empty() or (not g.region_wild_pending.is_empty() and not g.region_wild_pending.get("async",false)) or g.human_fight.active() or g.player_bag_open() or (is_instance_valid(g.craft_view) and g.craft_view.visible) or (is_instance_valid(g.human_editor) and g.human_editor.visible):return
	if g.is_cave_map(g.map_id):
		cave_tick(g,delta);return
	if not g.is_ecology_map(g.map_id):return
	var s:Dictionary=g.player_survival
	if s.hp<=0:
		g.player_nav_cancel()
		var patient:Dictionary=g.native_avatar.body(g)
		if not patient.is_empty() and patient.alive:
			status="\u91cd\u75c7\u5012\u5730\uff0c\u9700\u8981\u771f\u5b9e\u6551\u63f4" if w.Vitals.critical(patient,w) else "\u5012\u5730\uff0c\u7b49\u5f85\u81ea\u7136\u6062\u590d"
			return
		status="\u751f\u547d\u8017\u5c3d\uff0c\u6258\u7ba1\u505c\u6b62";enabled=false;return
	if s.thirst>=80 or s.hunger>=82 or s.sleep_pressure>=92:
		if (not task.is_empty() and task.get("kind")!="auto_cross") or not active_intent.is_empty() and active_intent.kind not in ["resource_drink","resource_build_water_drink","resource_harvest","resource_pickup"]:
			g.cancel_craft();g.player_nav_cancel();task={};active_intent={};scan={};goal=""
	if not g.craft_job.is_empty() or not g.gear_pending.is_empty():return
	var body:Dictionary=g.native_avatar.body(g)
	if not body.is_empty() and w.minute>=hygiene_minute+5 and s.hunger<45 and s.thirst<60 and g.player_intent.is_empty() and g.survival_food_pending.is_empty() and not body.has("rt_walk") and not body.has("rt_space") and not body.has("rt_air"):
		# Do not let a long elective route starve a physical hygiene turn.
		if w.Injury.self_care(w,body):
			hygiene_minute=w.minute;g.player_nav_cancel();active_intent={};task={};scan={}
			g.native_avatar.publish(g);g.live_save_dirty=true
			status="\u536b\u751f\u4e0e\u4f24\u75c5\u62a4\u7406";return
		var trip:Dictionary=w.Waste.toilet_goal(w,body)
		if trip.is_empty():trip=w.Injury.clinic_site(w,body)
		if not trip.is_empty() and s.hunger<35 and s.thirst<30 and g.player_intent.is_empty():
			var B=w.Entities.Buildings
			var gate:Dictionary=B.layer_at(w,trip.door,2)
			var target:Vector2i=trip.goal
			if B.live(w,gate) and B.gate(B.type_of(gate)) and not gate.building.open:
				if B.near(w,gate,g.cell) and B.operate(w,body,gate,g.cell,"door",w.Trainer.PLAYER):
					hygiene_minute=w.minute;g.live_save_dirty=true;return
				target=trip.door
			if target==trip.door and not w.walkable(target):target=g.player_nav_choose(target)
			var route:Array[Vector2i]=g.player_nav_route(target) if target.x>=0 else []
			if not route.is_empty():
				g.player_nav_cancel();g.player_nav_path=route;g.player_nav_goal=target;g.player_nav_world=w.get_instance_id();g.player_nav_map=g.map_id
				hygiene_minute=w.minute;status="\u5bfb\u6c42\u533b\u7597" if trip.has("room") else "\u5bfb\u627e\u536b\u751f\u573a\u6240";return
	if not active_intent.is_empty() and g.player_intent.is_empty():
		Brain.remember(mind,str(active_intent.kind),false,g.region_active,w.minute)
		rejected[rejected_key(active_intent)]=Time.get_ticks_msec()+8000;active_intent={};cooldown=0.6
	if not g.player_intent.is_empty() or g.player_nav_goal.x>=0 or not g.survival_food_pending.is_empty():return
	if not task.is_empty():finish_task(g);return
	cooldown=maxf(0,cooldown-delta)
	if cooldown>0:return
	cooldown=0.4
	for k in rejected.keys():
		if rejected[k]<=Time.get_ticks_msec():rejected.erase(k)
	if s.activity=="sleep" and s.thirst<62 and s.hunger<65 and (s.sleep_pressure>8 or s.energy<80):
		status="睡眠恢复中";return
	if s.activity=="rest" and s.thirst<55 and s.hunger<55 and s.sleep_pressure<65 and (s.energy<80 or s.hp<75):
		status="休息恢复中";return
	if s.activity!="awake":set_activity(g,"awake")
	goal=Brain.need_goal(s,goal)
	if goal in ["water","food"]:
		var food:=bag_food(w,goal=="water")
		if food!="" and (goal=="food" or s.thirst>=70 and s.hunger>=20):
			scan={}
			status="食用背包树果";g.player_eat_request(food);return
		if goal=="water" and E.usable(food) and E.GOODS[food].use.get("thirst",0)>0:
			scan={};status="饮用携带饮料";g.player_eat_request(food);return
		var q:=search(g,goal,w.map_width+w.map_height,true)
		if q.get("pending",false):
			status="搜索可达水源" if goal=="water" else "搜索可达食物";cooldown=0.0;return
		if not q.is_empty():
			status="前往其他区域寻找补给" if q.kind=="auto_cross" else ("寻找饮水" if goal=="water" else "采集食物");issue(g,q);return
		status="连通地形无可达水源，重新规划" if goal=="water" else "连通地形无可达食物，重新规划"
		if goal=="water" and food!="" and s.thirst>=65:
			status="暂无水源，食用含水树果";g.player_eat_request(food);return
		# Retain the unmet need, but do not spin searches or fabricate resources.
		cooldown=2.0
		if s.energy<18 and safe_sleep(g):set_activity(g,"rest")
		return
	goal="";radius=24
	if s.hp<65 and E.counts(w).get("ECO_DRESSING",0)>0:
		status="使用急救包扎";g.player_eat_request("ECO_DRESSING");return
	if (s.sleep_pressure>=60 or s.energy<22 and s.sleep_pressure>=35) and safe_sleep(g):
		if not w.resource_kind_index.get("structure",[]).is_empty():
			var q:=search(g,"sleep",12)
			if q.get("pending",false):status="寻找可达床铺";cooldown=0.0;return
			if not q.is_empty():status="前往床铺";issue(g,q);return
		set_activity(g,"sleep");status="睡眠恢复中";return
	if (s.energy<40 or s.hp<70) and safe_sleep(g):
		if not w.resource_kind_index.get("structure",[]).is_empty():
			var q:=search(g,"rest",12)
			if q.get("pending",false):status="寻找可达座椅";cooldown=0.0;return
			if not q.is_empty():status="前往座椅";issue(g,q);return
		set_activity(g,"rest");status="休息恢复中";return
	if s.energy>=40 and s.hunger<45 and s.thirst<45 and safe_sleep(g):
		if mind.traits.curiosity>=0.50 and study(g):return
		if mind.traits.sociability>=0.50 and social_action(g):return
		if productive(g):return
	scan={}
	status="需求正常 · 待机"
