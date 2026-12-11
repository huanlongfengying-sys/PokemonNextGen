extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var w=S.create("4,3",0,0)
	check(w!=null,"real regional world")
	if w==null:result();return
	var valid_profiles:=0
	for species in w.Profiles.FAMILY:
		var p:Dictionary={"species_id":species,"is_egg":false,"size_value":0.5}
		var recipe:Array=w.Meat.normalized_recipe(p)
		if recipe.size()==2 and recipe[0]>=0 and recipe[0]<=0.78 and recipe[1]>=80 and recipe[1]<=220:valid_profiles+=1
	check(valid_profiles==w.Profiles.FAMILY.size(),"all registered meat profiles bounded by mass and density")
	var actor:Dictionary={}
	for y in range(4,35):
		for x in range(4,35):
			var q:=Vector2i(x,y)
			if not w.walkable(q):continue
			var id:String=w.spawn("SNORLAX",q,"MALE",false,[],true)
			if id!="":actor=w.animals[id];break
		if not actor.is_empty():break
	check(not actor.is_empty(),"real large body")
	if actor.is_empty():result();return
	actor.hunger=10.0;actor.wound=0.0
	var mass:float=w.Profiles.Size.mass_kg(w,actor)
	var old_yield:int=w.Meat.yield_g(w,actor,1)
	var old_density:int=w.Meat.density(actor,1)
	w.die(actor,"age")
	check(actor.has("meat") and actor.meat.material_version==2 and actor.meat.initial_g<=mass*1000.0 and actor.meat.nutrition_per_kg<=220,"new material never exceeds body mass")
	print("MEAT_MASS actual_kg=",mass," old_g=",old_yield," new_g=",actor.meat.initial_g," old_density=",old_density," new_density=",actor.meat.nutrition_per_kg)
	check(S.restore_native("4,3",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"new material save roundtrip")
	var legacy:Dictionary=w.snapshot()
	var m:Dictionary=legacy.animals[actor.uid].meat
	legacy.totals.meat_generated_g+=old_yield-int(m.initial_g)
	m.initial_g=old_yield;m.nutrition_per_kg=old_density;m.lots[0].g=old_yield;m.erase("material_version")
	check(S.restore_native("4,3",JSON.parse_string(JSON.stringify(legacy)))!=null,"historical ledger retains old exact recorded valuation")
	var forged:Dictionary=w.snapshot()
	forged.animals[actor.uid].meat.lots[0].g+=1
	check(S.restore_native("4,3",forged)==null,"forged new grams rejected")
	result()
