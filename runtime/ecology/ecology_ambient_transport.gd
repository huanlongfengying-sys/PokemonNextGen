extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
## Sparse, conservative cell transfer. Reuses the deferred pair-transfer
## method of the existing SpringSoil (fluid2d_demo MIT) and active-cell
## approach of the retained GopherSand donor. Values are game energy
## units absorbed from paid carriers, NOT degrees, volts or material grams.
const CHANNELS=["heat","charge","solute"]
const DIRS=[Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
const MELT_COST=60
const IGNITION_HEAT:=120
const FUEL_HEAT:=120
const DRY_FUEL:=25
const FUEL_LOSSES={"tree":"leaf_lost","grass":"grass_lost","shrub":"shrub_lost","flower":"nectar_lost"}
# The only fire state is actual sparse heat and remaining plant stock.
# Fuel contributes finite recorded heat, rather than minting a second field.
static func fuel_at(w,p:Vector2i)->Dictionary:
	var key:String=w.key(p)
	if not w.environment_enabled or w.water_cells.has(key):return {}
	var r:Dictionary=w.resources.get(w.resource_at(p),{})
	if not FUEL_LOSSES.has(r.get("kind","")) or int(r.stock)<=0 or float(r.get("environment",{}).get("health",0))<=0:return {}
	var soil:Dictionary=w.soil.get(key,{})
	if soil.is_empty() or int(soil.moisture)>DRY_FUEL or int(soil.get("snowpack",0))>0:return {}
	if Climate.daily(w).weather in ["rain","storm","snow","blizzard"]:return {}
	return r
static func burn_fuel(w,p:Vector2i,heat:int)->bool:
	if heat<IGNITION_HEAT:return false
	var r:=fuel_at(w,p)
	if r.is_empty():return false
	var fuel:=mini(int(r.stock),clampi(int(heat/IGNITION_HEAT),1,3))
	var before:int=r.stock
	r.stock-=fuel
	var lost:String=FUEL_LOSSES[r.kind]
	w.totals[lost]=int(w.totals.get(lost,0))+fuel
	var released:=fuel*FUEL_HEAT
	add(w,p,"heat",released)
	w.totals.ambient_heat_input=int(w.totals.get("ambient_heat_input",0))+released
	w.event("vegetation_burned","",{"resource":r.id,"cell":r.cell.duplicate(),"kind":r.kind,"before":before,"after":r.stock,"fuel":fuel,"heat":released})
	return true
static func ignite(w,p:Vector2i,energy:int)->bool:
	if energy<IGNITION_HEAT or not w.expanded_formal_kanto or fuel_at(w,p).is_empty():return false
	if not w.ambient_energy.is_empty():advance(w)
	if not burn_fuel(w,p,energy):return false
	w.ambient_minute=w.minute
	return true

static func channel(kind:String)->String:
	return {"quench":"heat","ground_charge":"charge","contaminate_water":"solute"}.get(kind,"")
static func medium(w,p:Vector2i)->int:
	if not w.inside(p): return 0
	if w.water_cells.has(w.key(p)): return 1 if w.Entities.liquid_at(w,p) else 3
	var resource:Dictionary=w.resources.get(w.resource_at(p),{})
	if not resource.is_empty() and w.Entities.solid(resource): return 4
	if not w.walkable(p) or not w.soil.has(w.key(p)): return 0
	return 2
static func point(key:String)->Vector2i:
	var k:=key.get_slice("|",1) if "|" in key else key
	return Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
static func air_key(w,p:Vector2i)->String:
	return "air|"+w.key(p)
static func cave_key(w,id:String,p:Vector2i)->String:
	return id+"|"+w.key(p)
static func node_medium(w,key:String)->int:
	var p:=point(key)
	if not "|" in key: return medium(w,p)
	if key.begins_with("air|"): return 5 if w.inside(p) else 0
	var cave:Dictionary=w.caves.get(key.get_slice("|",0),{})
	return 6 if cave.get("tiles",{}).has(w.key(p)) else 0
static func neighbors(w,key:String)->Array:
	var p:=point(key); var out:Array=[]
	var prefix:=key.get_slice("|",0) if "|" in key else ""
	for d in DIRS:
		var q:Vector2i=p+d
		out.append((prefix+"|" if prefix!="" else "")+w.key(q))
	if prefix=="":
		out.append(air_key(w,p))
	elif prefix=="air":
		out.append(w.key(p))
		for cave in w.caves.values():
			for portal in cave.portals:
				if portal.open and w.pos(portal.surface)==p: out.append(cave_key(w,cave.id,w.pos(portal.inside)))
	else:
		var cave:Dictionary=w.caves.get(prefix,{})
		for portal in cave.get("portals",[]):
			if portal.open and w.pos(portal.inside)==p: out.append(air_key(w,w.pos(portal.surface)))
	return out
static func node_conductance(w,a:String,b:String,k:String)->int:
	var x:=node_medium(w,a); var y:=node_medium(w,b)
	if x==0 or y==0: return 0
	if x<=3 and y<=3: return conductance(w,point(a),point(b),k)
	if k=="heat":
		# Open cave mouths exchange moving air rather than conducting
		# through a solid boundary. This edge only exists for open portals.
		if (x==5 and y==6) or (x==6 and y==5): return 8
		return 4 if x==y else 2
	# Charge can only pass between conductive solid/wet substrate. Air
	# and cave air are insulators at these residual energy levels.
	if k=="charge":
		if x>=5 or y>=5 or x==3 or y==3: return 0
		for key in [a,b]:
			var p:=point(key)
			if node_medium(w,key)==4:
				var r:Dictionary=w.resources.get(w.resource_at(p),{})
				if r.get("kind") not in ["metal","ore"] and int(w.soil.get(w.key(p),{}).get("moisture",0))<75: return 0
			elif node_medium(w,key)==2 and int(w.soil.get(w.key(p),{}).get("moisture",0))<45: return 0
		return 2
	# Dissolved solute can enter air only with thermal energy present.
	# Once airborne, it diffuses through connected open air/portals;
	# deposition back into a wet substrate needs no additional source.
	if k=="solute":
		if x==3 or y==3 or x==4 or y==4: return 0
		if x>=5 and y>=5: return 8 if x!=y else 4
		var wet_key:String=a if x<5 else b
		var air:String=b if x<5 else a
		var wet_type:=node_medium(w,wet_key)
		if wet_type==2 and int(w.soil.get(w.key(point(wet_key)),{}).get("moisture",0))<45: return 0
		if node_amount(w,wet_key,k)>node_amount(w,air,k) and node_amount(w,wet_key,"heat")<16: return 0
		return 2
	return 0
static func conductance(w,a:Vector2i,b:Vector2i,k:String)->int:
	var x:=medium(w,a); var y:=medium(w,b)
	if x==0 or y==0: return 0
	if k=="heat": return 4 if x==y else 2
	if x==3 or y==3: return 0
	var wet:=100
	for p in [a,b]:
		if medium(w,p)==2: wet=mini(wet,int(w.soil[w.key(p)].moisture))
	if wet<45: return 0
	return 4 if wet>=75 else 2
static func amount(w,p:Vector2i,k:String)->int:
	return node_amount(w,w.key(p),k)
static func node_amount(w,key:String,k:String)->int:
	return int(w.ambient_energy.get(key,{}).get(k,0))
static func add(w,p:Vector2i,k:String,n:int)->void:
	add_node(w,w.key(p),k,n)
static func add_node(w,key:String,k:String,n:int)->void:
	if n==0: return
	var row:Dictionary=w.ambient_energy.get(key,{})
	row[k]=int(row.get(k,0))+n
	if row[k]==0: row.erase(k)
	if row.is_empty(): w.ambient_energy.erase(key)
	else: w.ambient_energy[key]=row
static func absorb(w,d:Dictionary)->int:
	var k:=channel(d.kind)
	if not w.environment_enabled or k=="" or int(d.energy)<=0: return 0
	var p:Vector2i=w.pos(d.cell)
	if medium(w,p)==0: return 0
	if not w.ambient_energy.is_empty(): advance(w)
	w.ambient_minute=w.minute
	add(w,p,k,int(d.energy))
	var key:="ambient_"+k+"_input"
	w.totals[key]=int(w.totals.get(key,0))+int(d.energy)
	return int(d.energy)
# Weather is an explicit finite external energy input, like rainfall.
# One deterministic storm pulse daily, independent of resident positions.
static func storm(w)->void:
	if not w.expanded_formal_kanto or not w.environment_enabled or w.minute<=0 or w.minute%1440!=720 or Climate.daily(w).weather!="storm": return
	if w.events.any(func(e):return e.kind=="ambient_storm_charge" and e.minute==w.minute):return
	var day:int=int(w.minute/1440)
	var strikes:=0
	for y in range(12,w.map_height,24):
		for x in range(12,w.map_width,24):
			if posmod(int(x/24)+int(y/24)+day,3)!=0: continue
			var p:=Vector2i(x+posmod(day*7+x,13)-6,y+posmod(day*11+y,13)-6)
			if not w.inside(p): continue
			if w.walkable(p) and not w.soil.has(w.key(p)): w.Entities.soil_at(w,p)
			if medium(w,p) not in [1,2,4]: continue
			var n:=128
			add(w,p,"charge",n)
			w.ambient_minute=w.minute
			w.totals.ambient_charge_input=int(w.totals.get("ambient_charge_input",0))+n
			w.event("ambient_storm_charge","",{"cell":w.xy(p),"units":n})
			strikes+=1
			if strikes>=64: return
static func advance(w)->void:
	if w.ambient_energy.is_empty(): return
	var elapsed:=int(w.minute)-int(w.ambient_minute)
	if elapsed<5: return
	w.ambient_minute=w.minute
	if elapsed==5: step(w)
	else:
		# No retroactive spatial transfer when intermediate geometry and
		# weather were not observed. The finite residual still decays.
		for i in range(mini(256,floori(float(elapsed)/5.0))):
			dissipate(w)
			if w.ambient_energy.is_empty(): break
	if w.ambient_energy.is_empty(): w.ambient_minute=-1
static func step(w)->void:
	if not w.environment_enabled or w.ambient_energy.is_empty(): return
	var keys:Array=w.ambient_energy.keys(); keys.sort()
	if w.expanded_formal_kanto:
		for key in keys:
			var heat:int=w.ambient_energy[key].get("heat",0)
			if heat>=IGNITION_HEAT and "|" not in key:burn_fuel(w,point(key),heat)
	# All fluxes are calculated from the same old state, applied once.
	var delta:Dictionary={}; var edges:Dictionary={}
	for key in keys:
		for other in neighbors(w,key):
			var pair:String=key+"|"+other if key<other else other+"|"+key
			if edges.has(pair): continue
			edges[pair]=true
			for k in CHANNELS:
				var coef:=node_conductance(w,key,other,k)
				if coef==0: continue
				var diff:=node_amount(w,key,k)-node_amount(w,other,k)
				var n:=signi(diff)*floori(float(abs(diff)*coef)/32.0)
				if n==0: continue
				var from_key:String=key if n>0 else other
				var to_key:String=other if n>0 else key
				var src:Dictionary=delta.get(from_key,{}); var dst:Dictionary=delta.get(to_key,{})
				var available:=node_amount(w,from_key,k)+int(src.get(k,0))
				var transfer:=mini(absi(n),maxi(available,0))
				# A liquid-to-air phase transfer consumes finite residual
				# thermal energy. Heat and solute use the same old-state
				# flux buffer, so no other edge can spend that heat twice.
				if k=="solute" and node_medium(w,from_key)<5 and node_medium(w,to_key)>=5:
					var heat:=maxi(0,node_amount(w,from_key,"heat")+int(src.get("heat",0)))
					transfer=mini(transfer,heat)
					if transfer>0:
						src.heat=int(src.get("heat",0))-transfer
						w.totals.ambient_heat_sink=int(w.totals.get("ambient_heat_sink",0))+transfer
						w.event("ambient_aerosol","",{"from":from_key,"to":to_key,"units":transfer,"heat":transfer})
				if transfer==0: continue
				src[k]=int(src.get(k,0))-transfer; dst[k]=int(dst.get(k,0))+transfer
				delta[from_key]=src; delta[to_key]=dst
	for key in delta:
		for k in delta[key]: add_node(w,key,k,int(delta[key][k]))
	react(w)
	dissipate(w)
static func react(w)->void:
	# A transported residual can drive the same authoritative water
	# phase change as direct contact, but pays from its own finite budget.
	for row in w.Entities.Basins.rows(w):
		var e:Dictionary=row.get("environment",{})
		for key in e.get("frozen",{}).keys():
			if int(e.frozen[key])<=w.minute or node_amount(w,key,"heat")<MELT_COST: continue
			var before:int=int(e.frozen[key])
			add_node(w,key,"heat",-MELT_COST)
			w.totals.ambient_heat_sink=int(w.totals.get("ambient_heat_sink",0))+MELT_COST
			e.frozen.erase(key)
			if w.has_method("surface_ice_changed"):w.surface_ice_changed(point(key))
			w.event("ambient_phase_reaction","",{"kind":"melt","cell":w.xy(point(key)),"units":MELT_COST,"before":before,"after":0})
		if e.get("frozen",{}).is_empty(): e.erase("frozen")
static func dissipate(w)->void:
	# Dissipation/neutralization is a real sink, not a new source.
	for key in w.ambient_energy.keys():
		for k in CHANNELS:
			var n:=node_amount(w,key,k)
			if n<=0: continue
			var lifetime:=8.0 if k=="heat" else 12.0 if k=="solute" and node_medium(w,key)>=5 else 4.0
			var loss:=n if node_medium(w,key)==0 else mini(n,maxi(1,floori(float(n)/lifetime)))
			add_node(w,key,k,-loss)
			var sink:String="ambient_"+str(k)+"_sink"
			w.totals[sink]=int(w.totals.get(sink,0))+loss
static func valid(w,state:Variant,totals:Dictionary,soil:Dictionary,water:Dictionary,enabled:bool,stamp:Variant,now:int,events:Array=[],resources:Dictionary={},caves:Dictionary={})->bool:
	if not state is Dictionary or state.size()>2*w.map_width*w.map_height+4096 or (not enabled and not state.is_empty()): return false
	if not w.Combat.integral(stamp) or (stamp!=-1 if state.is_empty() else stamp!=now): return false
	var sums:Dictionary={}
	for key in state:
		if not key is String or not state[key] is Dictionary or state[key].is_empty() or state[key].size()>CHANNELS.size(): return false
		var p:=point(key)
		if key.begins_with("air|"):
			if not w.inside(p) or key!=air_key(w,p): return false
		elif "|" in key:
			var id:String=key.get_slice("|",0)
			if not caves.has(id) or not caves[id].get("tiles",{}).has(w.key(p)) or key!=cave_key(w,id,p): return false
		else:
			if not w.inside(p) or w.key(p)!=key: return false
			if not soil.has(key) and not water.has(key) and not resources.values().any(func(r):return w.pos(r.cell)==p and w.Entities.solid(r)): return false
		for k in state[key]:
			var n:Variant=state[key][k]
			if k not in CHANNELS or not w.Combat.integral(n) or n<=0 or n>1000000000: return false
			sums[k]=int(sums.get(k,0))+int(n)
	# Sediment remains a recoverable part of the recorded solute sink.
	# A snapshot cannot mint a second stock of previously removed solute.
	var retained:=0
	for r in resources.values():
		if not r is Dictionary or not r.get("building",{}) is Dictionary:return false
		var n:Variant=r.get("building",{}).get("sediment",0)
		if not w.Combat.integral(n) or n<0:return false
		retained+=int(n)
	if not w.Combat.integral(totals.get("ambient_solute_sink",0)) or retained>int(totals.get("ambient_solute_sink",0)):return false
	var observed:Dictionary={}
	var reaction_sink:=0
	for e in events:
		if not e is Dictionary or not e.get("data") is Dictionary: return false
		if e.get("kind")=="ambient_storm_charge":
			var storm_data:Dictionary=e.data
			if not storm_data.get("cell") is Array or storm_data.cell.size()!=2 or not w.inside(w.pos(storm_data.cell)) or storm_data.get("units")!=128 or int(e.minute)%1440!=720: return false
			observed.charge=int(observed.get("charge",0))+128
		if e.get("kind")=="ambient_aerosol":
			var q:Dictionary=e.data
			if q.size()!=4 or not q.get("from") is String or not q.get("to") is String or "|" in q.from or q.to!="air|"+q.from or not w.inside(point(q.from)) or w.key(point(q.from))!=q.from or not w.Combat.integral(q.get("units")) or q.units<=0 or q.get("heat")!=q.units: return false
			reaction_sink+=int(q.units)
		if e.get("kind")=="building_heat_captured":
			var use:Dictionary=e.data
			if not use.get("id") is String or not w.Combat.integral(use.get("input")) or not w.Combat.integral(use.get("until")):return false
			var minutes:int=int(use.until)-int(e.minute)
			if minutes<=0 or use.input<ceili(float(minutes)/60.0)*FUEL_HEAT or int(use.input)%FUEL_HEAT!=0:return false
			reaction_sink+=int(use.input)
		if e.get("kind")=="ambient_phase_reaction":
			var r:Dictionary=e.data
			if r.get("kind")!="melt" or r.get("units")!=MELT_COST or r.get("after")!=0 or not r.get("cell") is Array or r.cell.size()!=2 or not water.has(w.key(w.pos(r.cell))) or not w.Combat.integral(r.get("before")) or int(r.before)<=int(e.minute): return false
			reaction_sink+=MELT_COST
		if e.get("kind")=="surface_phase_change":
			var r:Dictionary=e.data
			if r.get("material")!="steam" or not w.Combat.integral(r.get("amount")) or r.amount<=0 or r.amount>4 or r.get("stone")!=r.amount or not r.get("cell") is Array or r.cell.size()!=2 or not w.inside(w.pos(r.cell)):return false
			observed.heat=int(observed.get("heat",0))+int(r.amount)*8
		if e.get("kind")=="vegetation_burned":
			var r:Dictionary=e.data
			if not FUEL_LOSSES.has(r.get("kind","")) or not r.get("resource") is String or not r.get("cell") is Array or r.cell.size()!=2 or not w.inside(w.pos(r.cell)):return false
			for k in ["before","after","fuel","heat"]:
				if not w.Combat.integral(r.get(k)) or r[k]<0:return false
			if r.fuel<1 or r.fuel>3 or r.before-r.after!=r.fuel or r.heat!=r.fuel*FUEL_HEAT:return false
			observed.heat=int(observed.get("heat",0))+int(r.heat)
		if e.get("kind")=="surface_vent":
			var r:Dictionary=e.data
			var vent:Dictionary=resources.get(r.get("resource",""),{})
			if vent.get("kind")!="vent" or not w.Combat.integral(r.get("amount")) or r.amount<=0 or r.amount>2 or r.get("heat")!=r.amount*12:return false
			# JSON restores integral coordinates as floats, while a new vent
			# receipt is emitted with integer coordinates. Compare the same
			# validated grid point, not the Variant element representation.
			for cell in [r.get("cell"),vent.get("cell")]:
				if not cell is Array or cell.size()!=2 or not cell.all(func(n):return w.Combat.integral(n)):return false
			if not w.inside(w.pos(r.cell)) or w.pos(r.cell)!=w.pos(vent.cell):return false
			observed.heat=int(observed.get("heat",0))+int(r.heat)
		if e.get("kind")=="surface_slime":
			var r:Dictionary=e.data
			if not w.Combat.integral(r.get("units")) or r.units<=0 or r.get("residue")!=r.units*100 or not r.get("cell") is Array or r.cell.size()!=2 or not w.inside(w.pos(r.cell)):return false
			observed.solute=int(observed.get("solute",0))+int(r.units)
		var d:Dictionary=e.data if e.get("kind") in ["skill_material_contact","skill_deposit"] else e.data.get("material",{}) if e.get("kind")=="world_field_ended" else {}
		if not d.has("ambient_units"): continue
		var k:=channel(d.get("kind",""))
		var n:Variant=d.ambient_units
		if k=="" or not w.Combat.integral(n) or n<=0 or n!=d.get("energy"): return false
		observed[k]=int(observed.get(k,0))+int(n)
	for k in CHANNELS:
		var i:Variant=totals.get("ambient_"+k+"_input",0); var s:Variant=totals.get("ambient_"+k+"_sink",0)
		if not w.Combat.integral(i) or not w.Combat.integral(s) or i<0 or s<0 or int(i)-int(s)!=int(sums.get(k,0)): return false
		if i<int(observed.get(k,0)) or (events.size()<500 and i!=int(observed.get(k,0))): return false
		if k=="heat" and s<reaction_sink: return false
	return true
