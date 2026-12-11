extends RefCounted
## Legacy avatar identity migration. Native species stats and individual
## validation are authoritative. Only the old overworld position/needs
## representation remains outside world.animals during this transition.
const I=preload("res://runtime/pokemon_individual.gd")
const H=preload("res://runtime/ecology/ecology_human_skill.gd")
const Owner=preload("res://runtime/ecology/ecology_individual.gd")
const UID="human:player"
const IDENTITY_FIELDS=["uid","species_id","base_species","form","level","exp","nickname","nature","stat_nature","ability","gender","shiny","personal_id","iv","ev","hp","status","status_turns","happiness","enjoyment","contest","held_item","ball","moves","is_egg","egg_steps","original_trainer","obtained_map","evolution_progress","custody"]
static func fresh(w)->Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash("nextgen:"+UID)
	var p=I.new(w.individual.catalog)
	var spec:Dictionary=w.Profiles.declaration("HUMAN")
	if not p.create("HUMAN",int(spec.initial_level),UID,rng,{"nature":"HARDY","gender":"MALE","shiny":false}):return {}
	var row:Dictionary=p.snapshot()
	row.custody="wild";row.ball="";row.original_trainer=""
	return row
static func valid(value:Variant)->bool:
	if not value is Dictionary or value.get("uid")!=UID or value.get("species_id")!="HUMAN" or value.get("is_egg")!=false or value.get("custody")!="wild" or value.get("ball")!="" or value.get("original_trainer")!="":return false
	if not value.keys().all(func(k):return k in IDENTITY_FIELDS) or not IDENTITY_FIELDS.all(func(k):return value.has(k)):return false
	# This record contains identity only. Old UI survival is migrated as a
	# percentage until the world actor becomes the sole owner of HP.
	var owner=Owner.new()
	if not owner.load_family(true):return false
	var p=I.new(owner.catalog)
	return p.validate(value) and int(value.hp)==int(p.stats_for(value).HP)
static func actor(w,identity:Dictionary,skills:Dictionary,needs:Dictionary)->Dictionary:
	var a:=H.projection(skills,needs)
	# Copy canonical identity fields, not its template HP or economy.
	for k in identity:
		if k!="hp":a[k]=identity[k]
	var cap:int=w.individual.stats(a).HP
	var exact:float=clampf(float(needs.hp),0.0,100.0)*cap/100.0
	a.hp=ceili(exact);a.hp_residual=exact-float(a.hp)
	a.alive=a.hp>0;a.human_skill_actor=true
	return a
