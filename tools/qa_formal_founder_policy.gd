extends RefCounted
# Admission contract for a fresh regional formal scene, not for an evolved
# save or a deliberately high-density benchmark. The expected roster comes
# from the founder plan and current family admission policy, not a number.
static func valid(w)->bool:
	if w==null or not w.initialized or not w.expanded_formal_kanto or not w.has_meta("region_id") or not w.totals.get("kanto_founders_installed",false):return false
	var plan:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_founder_plan.json"))
	if not plan is Dictionary or not plan.get("founders") is Array:return false
	var expected:Dictionary={};var families:Dictionary={}
	var full:bool=w.totals.get("population_density_full",false)
	for row in (plan.founders if full else w.PopulationLimit.founder_rows(w,plan.founders)):
		if row.species in w.KantoTrialMap.RETIRED_SPECIES:continue
		var family:String=w.PopulationLimit.family(w,{"species_id":row.species})
		if not full and int(families.get(family,0))>=w.PopulationLimit.FAMILY_LIMIT:continue
		families[family]=int(families.get(family,0))+1
		expected[row.species]=int(expected.get(row.species,0))+1
	var actual:Dictionary={}
	var actual_families:Dictionary={}
	for uid in w.animals:
		var a:Dictionary=w.animals[uid]
		if a.get("player_avatar",false):
			if a.uid!=uid or a.species_id!="HUMAN" or w.get_meta("native_player_uid","")!=uid:return false
			continue
		if a.uid!=uid or not w.PopulationLimit.wild(a) or a.is_egg:return false
		actual[a.species_id]=int(actual.get(a.species_id,0))+1
		var family:String=w.PopulationLimit.family(w,a)
		actual_families[family]=int(actual_families.get(family,0))+1
	var ok:bool=not expected.is_empty() and actual==expected and actual_families==families
	print("FORMAL_FOUNDER_POLICY wild=",actual.values().reduce(func(total,n):return total+int(n),0)," expected=",families.values().reduce(func(total,n):return total+int(n),0)," families=",families.size()," full=",full," pass=",ok)
	return ok
