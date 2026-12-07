extends RefCounted
## Nutrient-equivalent milliunits, not invented grams. Only actual consumed
## food/water receipts create residue; soil mineralizes it into the existing
## fertility field. No hunger, HP, or second inventory ownership.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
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
			for d in w.DIRS:
				var bank:Vector2i=wet+d
				if w.walkable(bank): cell=bank; break
	if cell.x<0: return false
	var soil:Dictionary=w.Entities.soil_at(w,cell)
	if soil.is_empty(): return false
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
	# Soil is sparse and serialized. Search bounded cells, never every soil row.
	for y in range(maxi(0,here.y-8),mini(w.map_height,here.y+9)):
		for x in range(maxi(0,here.x-8),mini(w.map_width,here.x+9)):
			var cell:=Vector2i(x,y)
			var soil:Dictionary=w.soil.get(w.key(cell),{})
			if int(soil.get("waste_units",0))<UNIT: continue
			for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var stand:Vector2i=cell+d
				var distance:int=w.distance(here,stand)
				if distance>=best_distance or not w.walkable(stand): continue
				if distance>1 and w.route(here,stand,false,w.ground_blockers(a.uid)).is_empty(): continue
				best_cell=cell; best_stand=stand; best_distance=distance
	if best_cell.x<0: return false
	if best_distance>0:
		w.approach(a,{"id":"","goal":best_stand},"crawl")
		return a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)==best_stand
	if a.attached!="" or w.distance(w.pos(a.cell),best_cell)>1 or w.Motor.point3(w,a).z>0.0: return false
	var source:Dictionary=w.soil.get(w.key(best_cell),{})
	var units:int=mini(int(source.get("waste_units",0)),maxi(1,int(Profiles.get_profile(a).get("meal",1)))*UNIT)
	if units<UNIT: return false
	source.waste_units=int(source.waste_units)-units
	if source.waste_units==0: source.erase("waste_units")
	w.totals.residue_ingested=int(w.totals.get("residue_ingested",0))+units
	a.hunger=maxf(0.0,float(a.hunger)-Profiles.Size.satiation(a,units/UNIT,8.0,Profiles.get_profile(a)))
	a.activity="eat_waste"
	w.event("waste_eaten",a.uid,{"cell":w.xy(best_cell),"units":units,"contact":w.Motor.pack(Vector2(best_cell.x*32+16,best_cell.y*32+16))})
	return true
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
	return integer(g) and integer(used) and integer(eaten) and integer(incoming) and integer(outgoing) and g>=0 and used>=0 and eaten>=0 and incoming>=0 and outgoing>=0 and int(g)+int(incoming)==sum+int(used)+int(eaten)+int(outgoing) and (enabled or g==0 and incoming==0 and outgoing==0)
static func integer(n:Variant)->bool:
	return (n is int or n is float) and is_finite(float(n)) and n==floor(float(n))
