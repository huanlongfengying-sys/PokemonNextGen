extends RefCounted
## Nutrient-equivalent milliunits, not invented grams. Only actual consumed
## food/water receipts create residue; soil mineralizes it into the existing
## fertility field. No hunger, HP, or second inventory ownership.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const UNIT:=1000
static func intake(w,a:Dictionary,kind:String,amount:float)->void:
	if not w.environment_enabled or not a.alive or a.is_egg or amount<=0.0: return
	var m:Dictionary=Profiles.get_profile(a).metabolism
	var n:=roundi(amount*int(m.residue_per_unit.get(kind,0)))
	if n<=0: return
	a.digestive_residue=int(a.get("digestive_residue",0))+n
	w.totals.residue_generated=int(w.totals.get("residue_generated",0))+n
static func surface_cell(w,a:Dictionary)->Vector2i:
	if a.has("underground") or a.has("rt_air") or a.has("rt_space") or a.has("rt_walk"): return Vector2i(-1,-1)
	var p:Vector3=w.Motor.point3(w,a)
	if p.z>0.0 and a.attached=="": return Vector2i(-1,-1)
	var cell:Vector2i=w.pos(w.resources[a.attached].cell) if a.attached!="" and w.resources.has(a.attached) else Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	if not w.inside(cell) or w.water_cells.has(w.key(cell)): return Vector2i(-1,-1)
	return cell
static func surface(w,a:Dictionary)->Dictionary:
	return w.soil.get(w.key(surface_cell(w,a)),{})
static func deposit(w,a:Dictionary,force:bool=false)->bool:
	var n:int=int(a.get("digestive_residue",0))
	if not w.environment_enabled or n<=0: return false
	var m:Dictionary=Profiles.get_profile(a).metabolism
	if not force and (not a.alive or a.is_egg or a.hp<=0 or n<int(m.deposit_threshold) or w.duel_of(a.uid)!="" or a.activity in ["sleep","pupa","pupa_rest"]): return false
	var cell:=surface_cell(w,a)
	# A resident feeding on the shoreline deposits its actual residue into
	# immediately adjacent runoff soil. Deep-water bodies keep their residue
	# until physical proximity to a bank; no global nutrient transfer.
	if cell.x<0 and Profiles.aquatic_resident(a) and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air"):
		var wet:Vector2i=w.pos(a.cell)
		if w.Entities.liquid_at(w,wet) and w.Motor.point(a).distance_to(Vector2(wet)*32.0)<0.01:
			if w.Entities.Basins.medium(w,wet)=="marine" and w.totals.get("world_geography_v3",false):
				var recycled:int=w.Entities.More.recycle_marine(w,wet,n)
				if recycled<=0:return false
				a.digestive_residue=n-recycled
				if a.digestive_residue==0:a.erase("digestive_residue")
				w.totals.residue_mineralized=int(w.totals.get("residue_mineralized",0))+recycled
				w.event("marine_waste_mineralized",a.uid,{"cell":w.xy(wet),"units":recycled})
				return true
			for d in w.DIRS:
				var bank:Vector2i=wet+d
				if w.walkable(bank): cell=bank; break
	if cell.x<0: return false
	var soil:Dictionary=w.Entities.soil_at(w,cell)
	if soil.is_empty(): return false
	# Sludge-bodied species convert actual digestive residue into the
	# existing wet solute channel. No additional material inventory.
	if Profiles.body_material(a)=="sludge" and int(soil.moisture)>=45 and n>=100:
		var units:int=n/100
		var spent:int=units*100
		w.AmbientTransport.advance(w)
		w.AmbientTransport.add(w,cell,"solute",units)
		w.ambient_minute=w.minute
		w.totals.ambient_solute_input=int(w.totals.get("ambient_solute_input",0))+units
		w.totals.residue_slime_released=int(w.totals.get("residue_slime_released",0))+spent
		n-=spent
		w.event("surface_slime",a.uid,{"cell":w.xy(cell),"units":units,"residue":spent})
	soil.waste_units=int(soil.get("waste_units",0))+n
	a.erase("digestive_residue")
	w.event("waste_deposited",a.uid,{"units":n,"cell":[cell.x,cell.y]})
	return true
static func hourly(w)->void:
	if not w.environment_enabled: return
	for s in w.soil.values():
		var n:int=int(s.get("waste_units",0)); if n<UNIT: continue
		var fertility:=mini(100-int(s.fertility),mini(2,n/UNIT))
		if fertility<=0: continue
		s.fertility+=fertility; s.waste_units=n-fertility*UNIT
		w.totals.residue_mineralized=int(w.totals.get("residue_mineralized",0))+fertility*UNIT
		if s.waste_units==0: s.erase("waste_units")
static func forage(w,a:Dictionary)->bool:
	if not w.environment_enabled or not Profiles.mobile(a) or Profiles.get_profile(a).get("diet","")!="waste" or a.has("rt_walk") or a.has("rt_space") or a.has("underground"): return false
	var here:Vector2i=w.pos(a.cell)
	var best_cell:=Vector2i(-1,-1)
	var best_stand:=Vector2i(-1,-1)
	var best_distance:=999
	var best_value:float=-INF
	var profile:Dictionary=Profiles.get_profile(a)
	var radius:int=20 if w.expanded_formal_kanto and a.hunger>=65 else 8
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if w.spatial_motion_enabled:blocked.merge(w.SpatialMotion.ground_mask(w,a,true),true)
	var reachable:Dictionary=Reach.distances(w,here,radius+1,blocked)
	# Soil is sparse and serialized. Search bounded cells, never every soil row.
	for y in range(maxi(0,here.y-radius),mini(w.map_height,here.y+radius+1)):
		for x in range(maxi(0,here.x-radius),mini(w.map_width,here.x+radius+1)):
			var cell:=Vector2i(x,y)
			var soil:Dictionary=w.soil.get(w.key(cell),{})
			var stock:int=int(soil.get("waste_units",0))/UNIT
			if stock<1: continue
			for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var stand:Vector2i=cell+d
				if not reachable.has(stand):continue
				var distance:int=reachable[stand]
				var gain:float=minf(float(a.hunger),Profiles.Size.food_satiation(a,float(stock),8.0,profile))
				var cost:float=float(distance)*0.16*Profiles.Size.inertia(a,profile)*w.movement_energy_factor()
				if cost>float(a.energy):continue
				var value:float=(gain-cost*Profiles.Size.EXERTION_HUNGER)/(1.0+float(distance)*0.12)
				if value<=0.0 or value<best_value or (is_equal_approx(value,best_value) and distance>=best_distance):continue
				best_cell=cell;best_stand=stand;best_distance=distance;best_value=value
	if best_cell.x<0: return false
	if best_distance>0:
		if w.expanded_formal_kanto:return w.FoodSearch.navigate_to(w,a,best_stand)
		w.approach(a,{"id":"","goal":best_stand},"crawl")
		return a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)==best_stand
	if a.attached!="" or w.distance(w.pos(a.cell),best_cell)>1 or w.Motor.point3(w,a).z>0.0: return false
	return w.SpecialFood.residue_debit(w,a,best_cell)>0
static func exposure(w,a:Dictionary)->float:
	if not w.environment_enabled or not a.alive or a.is_egg or a.hp<=0 or a.attached!="" or a.cleanliness>=55: return 0.0
	var s:=surface(w,a); var n:int=int(s.get("waste_units",0))
	return minf(0.8,float(n)/10000.0)*float(Profiles.get_profile(a).metabolism.susceptibility)*(100.0-float(a.cleanliness))/100.0
static func valid(actors:Dictionary,soil:Dictionary,totals:Dictionary,enabled:bool)->bool:
	var sum:=0
	for a in actors.values():
		var n:Variant=a.get("digestive_residue",0)
		if not integer(n) or n<0 or (n>0 and (a.is_egg or not enabled)): return false
		sum+=int(n)
	for s in soil.values():
		var n:Variant=s.get("waste_units",0)
		if not integer(n) or n<0 or (n>0 and not enabled): return false
		sum+=int(n)
	var g:Variant=totals.get("residue_generated",0); var used:Variant=totals.get("residue_mineralized",0); var eaten:Variant=totals.get("residue_ingested",0)
	var incoming:Variant=totals.get("residue_migrated_in",0);var outgoing:Variant=totals.get("residue_migrated_out",0)
	var slime:Variant=totals.get("residue_slime_released",0)
	return integer(g) and integer(used) and integer(eaten) and integer(incoming) and integer(outgoing) and integer(slime) and slime>=0 and g>=0 and used>=0 and eaten>=0 and incoming>=0 and outgoing>=0 and int(g)+int(incoming)==sum+int(used)+int(eaten)+int(outgoing)+int(slime) and (enabled or g==0 and incoming==0 and outgoing==0)
static func integer(n:Variant)->bool:
	return (n is int or n is float) and is_finite(float(n)) and n==floor(float(n))
