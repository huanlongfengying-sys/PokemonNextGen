extends RefCounted
# Explicit full-density test fixture. No official save, no altered
# production default, no relaxing the 296 real-body pressure contract.
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Policy=preload("res://tools/qa_formal_founder_policy.gd")
static func prepare(game)->bool:
	if game.autosave_enabled or game.ecology_clock_enabled or game.ecology==null:return false
	var w=S.model(S.Atlas.ANCHOR)
	w.setup()
	w.totals.population_density_full=true
	if not w.KantoTrialMap.install_founders(w) or w.animals.size()!=296 or not Policy.valid(w):return false
	var p:Vector2i=game.ecology_spawn(w)
	if p.x<0:return false
	var previous=game.ecology
	var old_uid:String=game.native_avatar.uid
	var old_ref=game.native_avatar.world_ref
	game.native_avatar.uid="";game.native_avatar.world_ref=null
	game.ecology=w
	if not game.load_map(w.region_id(p),p,2):
		game.ecology=previous;game.native_avatar.uid=old_uid;game.native_avatar.world_ref=old_ref;return false
	if not game.activate_native_avatar():return false
	print("EXPLICIT_DENSE_FIXTURE ",w.animals.size())
	return true
