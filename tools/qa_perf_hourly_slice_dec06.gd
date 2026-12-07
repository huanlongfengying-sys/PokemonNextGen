extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const E=preload("res://runtime/ecology/ecology_entities.gd")
const PLANTS=E.PLANTS
const Basins=E.Basins
const SpringSoil=E.SpringSoil
const PlantGrowth=E.PlantGrowth
func _initialize()->void:call_deferred("run")
static func reference_hourly(w)->void:
	if not w.environment_enabled: return
	for k in w.soil:
		var s:Dictionary=w.soil[k]
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		# The temperate forest receives a finite, deterministic daily
		# precipitation pulse. No animal drinks from this external input.
		# Sandy soil still drains faster; drought remains possible.
		if w.minute%1440==0:
			var day:int=int(w.minute/1440)
			var rain:int=36+E.hash_cell(w,Vector2i(day%97,day%71),41)%25
			if w.has_meta("regional_climate"):rain=clampi(int(w.get_meta("regional_climate").rain)+E.hash_cell(w,Vector2i(day%97,day%71),41)%15-7,0,100)
			var accepted:=mini(100-int(s.moisture),rain)
			s.moisture=int(s.moisture)+accepted
			w.totals.soil_rain=int(w.totals.get("soil_rain",0))+accepted
		if int(s.moisture)<78:
			var body:Dictionary={}
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				for span in [1,2]:
					var q:Vector2i=p+d*span
					if not w.water_cells.has(w.key(q)):continue
					var source:=Basins.at(w,q)
					if source.get("stock",0)>0 and source.get("environment",{}).get("water_medium","fresh")=="fresh":body=source;break
				if not body.is_empty():break
			if not body.is_empty():
				body.stock-=1; s.moisture=mini(100,int(s.moisture)+4)
				w.totals.soil_water_draw=int(w.totals.get("soil_water_draw",0))+1
				w.totals.soil_water_absorbed=int(w.totals.get("soil_water_absorbed",0))+4
		var evaporation:int=mini(int(s.moisture),2 if s.type=="sand" and w.minute%120==0 else 1)
		var substrate:Dictionary=w.resources.get(w.resource_at(p),{})
		if substrate.get("kind")=="moss" and substrate.stock>0 and w.minute%120==0: evaporation=0
		s.moisture=int(s.moisture)-evaporation
		w.totals.soil_evaporation=int(w.totals.get("soil_evaporation",0))+evaporation
		s.compaction=maxi(0,int(s.compaction)-1)
		s.disturbed=maxi(0,int(s.disturbed)-1)
		# Mineral renewal comes from actual waste, carrion and substrate
		# flows. Rain replenishes water only; it cannot create fertility.
	SpringSoil.step(w)
	for r in w.resources.values():
		if not r.has("environment") or r.kind not in PLANTS: continue
		var e:Dictionary=r.environment; var s:=E.soil_at(w,w.pos(r.cell))
		if r.kind=="tree" and not e.has("geometry_age"): e.geometry_age=int(e.age)
		e.age+=60
		if r.kind=="tree" and e.health<=0: continue
		if int(s.moisture)>20 and int(s.fertility)>15:
			e.health=minf(100.0,float(e.health)+1.0)
			if w.minute%1440==0 and r.kind in ["tree","shrub","flower"]: s.fertility=maxi(0,int(s.fertility)-1)
		elif r.kind!="tree" or E.free_tree(w,r):
			e.health=maxf(0.0,float(e.health)-0.25)
		if r.kind=="grass": e.trampled=maxi(0,int(e.trampled)-8)
		if e.health<=0:
			if r.kind=="tree":
				w.totals.leaf_lost=int(w.totals.get("leaf_lost",0))+int(r.stock); e.products.wood+=roundi(20*pow(float(e.size),2.0)); w._rebuild_geometry()
			elif int(r.stock)>0:
				var loss:String={"grass":"grass_lost","flower":"nectar_lost","shrub":"shrub_lost"}[r.kind]
				w.totals[loss]=int(w.totals.get(loss,0))+int(r.stock)
			r.stock=0
			continue
		if w.minute%1440==0 and e.health>=65 and s.moisture>=30 and s.fertility>=20:
			if r.kind=="tree" and E.free_tree(w,r):
				e.erase("legacy_geometry")
				e.art_revision=3
				e.geometry_age=int(e.age)
				e.size=minf(2.0,snappedf(float(e.size)+0.005,0.000000001))
				r.capacity=E.capacity(r)
			elif r.kind in ["grass","shrub","flower"] and (r.kind!="flower" or E.free_flower(w,r)):
				var rate:float={"grass":0.06,"shrub":0.025,"flower":0.08}[r.kind]
				e.size=minf(2.0,snappedf(float(e.size)+rate*minf(1.0,float(s.moisture)/60.0)*PlantGrowth.nutrient_factor(float(s.fertility),20.0),0.000000001))
				r.capacity=E.capacity(r)
		if e.health<45: continue
		if r.kind in ["tree","shrub"] and w.minute%360==0 and s.moisture>=30:
			e.products.branch=mini(roundi(float(e.size)*6),int(e.products.branch)+1)
			if r.kind=="shrub" or int(e.variant)==0: e.products.fruit=mini(roundi(float(e.size)*8),int(e.products.fruit)+1)
		if r.kind=="flower":
			var visits:=maxi(0,int(r.pollinated)-int(e.pollen_seen))
			e.pollen_seen=int(r.pollinated)
			e.products.pollen=mini(12,int(e.products.pollen)+1)
			e.products.seed=mini(12,int(e.products.seed)+visits)
	if w.minute%1440==0: E.germinate(w)

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	var original:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var tests:=0
	for minute in [60,1440]:
		var a:=S.restore_native(game.region_active,original)
		var b:=S.restore_native(game.region_active,original)
		if a==null or b==null:print("HOURLY_RESTORE_FAIL");quit(1);return
		a.minute=minute;b.minute=minute
		var t:=Time.get_ticks_usec();reference_hourly(a);var old:=Time.get_ticks_usec()-t
		var state:Dictionary={};var units:=0;var peak:=0;var total:=0
		while true:
			t=Time.get_ticks_usec();var done:=E.advance_hourly(b,state)
			var cost:=Time.get_ticks_usec()-t;peak=maxi(peak,cost);total+=cost;units+=1
			if done:break
			if units>100000:quit(1);return
		var exact:=a.snapshot()==b.snapshot()
		print("HOURLY_SLICE minute=",minute," exact=",exact," soil=",b.soil.size()," resources=",b.resources.size()," units=",units," old_ms=",old/1000.0," new_ms=",total/1000.0," max_unit_ms=",peak/1000.0)
		if not exact:quit(1);return
		tests+=1
	root.remove_child(game);game.free();quit(0 if tests==2 else 1)
