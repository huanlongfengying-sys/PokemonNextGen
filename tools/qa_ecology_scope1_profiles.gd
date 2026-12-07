extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Cap=P.Capability
func fresh()->Model:
	var w:=Model.new()
	w.configure_kanto_test_profile(); w.environment_enabled=true; w.caves_enabled=true
	w.bird_family_enabled=true; w.rodent_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true
	w.setup()
	return w
func run()->void:
	var w:=fresh()
	var ids:Array=w.Profiles.FAMILY.keys(); ids.sort()
	var land:Array=[]
	for y in range(5,w.map_height-5,7):
		for x in range(5,w.map_width-5,7):
			var p:=Vector2i(x,y)
			if w.walkable(p): land.append(p)
	var wet:Array=w.water_cells.values()
	var passed:=0; var offered:=0; var all_candidates:=0; var all_negatives:=0
	for id in ids:
		var profile:Dictionary=w.Profiles.FAMILY[id]
		var gender:="MALE"
		for g in ["MALE","FEMALE","GENDERLESS"]:
			if w.KantoRules.gender_valid(w.individual.catalog.get_record("species",id),g): gender=g; break
		var aquatic:bool=profile.body=="aquatic"
		var sites:Array=wet if aquatic else land
		var uid:=""
		for j in range(sites.size()):
			var index:int=posmod(hash(id)+j,sites.size())
			var p:Vector2i=w.pos(sites[index]) if aquatic else sites[index]
			uid=w.spawn(id,p,gender,false,[],true)
			if uid!="":
				sites.remove_at(index); break
		if uid=="": check(false,id+" native body admission"); continue
		var a:Dictionary=w.animals[uid]
		a.moves=[] # isolated no-move counterfactual; never remove a player's moves
		var candidates:Array=Cap.candidates(a)
		var valid:=not candidates.is_empty() and Cap.ready(a)
		for recipe in candidates:
			var public:=Cap.invention(recipe)
			var compiled:=P.compile(public)
			var graph:=P.invention_graph(public)
			var ok:=not public.has("base") and not graph.has("base") and not compiled.is_empty() and P.knows(w,a,compiled) and P.same_recipe(graph,compiled) and P.recipe_key(public)==P.recipe_key(graph) and P.recipe_key(public)==P.recipe_key(compiled)
			valid=valid and ok
			if ok: all_candidates+=1
		check(valid,id+" every declared primitive compiles, canonicalizes and authorizes without learned moves")
		if not valid: continue
		var unknown:String=P.TYPES.filter(func(t):return t not in profile.innate_energy)[0]
		var bad:=Cap.invention(candidates[0]); bad.mix={unknown:100}
		var rejected:=not P.knows(w,a,P.compile(bad))
		var egg:=a.duplicate(true); egg.is_egg=true
		rejected=rejected and not P.knows(w,egg,P.compile(Cap.invention(candidates[0])))
		check(rejected,id+" undeclared energy and egg rejected")
		if rejected: all_negatives+=1
		var proposal:=P.next_candidate(w,a)
		var created:=not proposal.is_empty() and Cap.internal(proposal.base) and P.knows(w,a,proposal)
		if created: offered+=1
		check(created,id+" autonomous generator without original moves")
		if not created: continue
		var accepted:bool=P.configure(w,a,Cap.invention(proposal),"grammar") and a.moves.is_empty() and a.skill_research.trials==0 and a.skill_research.hits==0
		check(accepted,id+" actual actor stores new research without move slot or granted mastery")
		if accepted: passed+=1
	check(passed==151 and offered==151 and all_negatives==151,"151/151 native actors create and authorize original research")
	var saved:Variant=JSON.parse_string(JSON.stringify(w.snapshot()))
	var copy:=fresh()
	check(copy.restore(saved),"151 original research records and empty move slots restore")
	if failures.is_empty():
		check(norm(copy.snapshot())==norm(w.snapshot()),"all 151 saved identities and recipes roundtrip exactly")
	print("SCOPE1_PROFILE_QA ",checks," failed=",failures," species=",passed," primitives=",all_candidates," generated=",offered)
	quit(0 if failures.is_empty() else 1)
