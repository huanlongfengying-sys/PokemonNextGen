extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var checks:=0
var failed:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failed.append(label)
func fixture()->Model:
	var w:=Model.new(); w.setup(); w.animals.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.spatial_motion_enabled=true; w.size_variation_enabled=true
	return w
func actor(w:Model,species:String,p:Vector2i,q:float)->Dictionary:
	var uid:=w.spawn(species,p,"FEMALE",false,[],true)
	var a:Dictionary=w.animals[uid]; a.size_value=q; a.hunger=65; a.thirst=65; a.energy=95; a.activity="rest"; return a
func run()->void:
	var w:=fixture(); var flower:Dictionary={}
	for r in w.resources.values():
		if r.kind=="flower" and Space.solid_clear(w,{"species_id":"BUTTERFREE","is_egg":false,"size_value":1.0},Vector3(w.pos(r.cell).x*32,w.pos(r.cell).y*32,0),Vector3(w.pos(r.cell).x*32,w.pos(r.cell).y*32,0)): flower=r; break
	var a:=actor(w,"BUTTERFREE",w.pos(flower.cell),0.0)
	var stock:int=flower.stock; w.eat(a,"flower"); var small_used:int=stock-int(flower.stock); var small_relief:float=65.0-a.hunger
	a.size_value=1.0; a.hunger=65; stock=flower.stock; w.eat(a,"flower"); var big_used:int=stock-int(flower.stock); var big_relief:float=65.0-a.hunger
	check(small_used>0 and big_used>small_used and small_relief>20 and big_relief>20 and w.totals.nectar_eaten==small_used+big_used,"actual nectar debits and normalized satiety differ with mass")
	print("SIZE_NECTAR small=",small_used," big=",big_used," relief=",small_relief,"/",big_relief)
	w=fixture(); var bank:=Vector2i(-1,-1)
	for p in w.banks:
		var at:=Vector3(p.x*32,p.y*32,0)
		if Space.solid_clear(w,{"species_id":"BUTTERFREE","is_egg":false,"size_value":1.0},at,at): bank=p; break
	a=actor(w,"BUTTERFREE",bank,0.0); var water:Dictionary=w.resources["water:pond"]
	stock=water.stock; w.drink(a); small_used=stock-int(water.stock); small_relief=65.0-a.thirst
	a.size_value=1.0; a.thirst=65; stock=water.stock; w.drink(a); big_used=stock-int(water.stock); big_relief=65.0-a.thirst
	check(small_used>0 and big_used>small_used and small_relief>40 and big_relief>40 and w.totals.water_drunk==small_used+big_used,"actual water debits scale without creating water")
	print("SIZE_WATER small=",small_used," big=",big_used," relief=",small_relief,"/",big_relief)
	var weak:Dictionary={}; var strong:Dictionary={}
	for r in w.resources.values():
		if r.kind!="tree": continue
		if Space.tree_capacity(r)==150.0: weak=r
		if Space.tree_capacity(r)==460.0: strong=r
	check(not Space.branch_load_clear(w,a,weak,0) and Space.branch_load_clear(w,a,strong,0),"large adult rejected by weak branch and accepted by strong branch")
	var pupa:=a.duplicate(true); pupa.species_id="METAPOD"
	check(Size.mass_kg(w,pupa)<Space.branch_capacity(weak,0) and not Space.branch_load_clear(w,pupa,weak,0),"immobile pupa reserves its actual adult emergence load")
	check(w.Nests.required({"size_value":0.0})==2 and w.Nests.required({"size_value":1.0})==11,"nest material requirement follows egg area")
	var rng_state:int=w.rng.state; var expected:=Size.predicted_egg(w,a,a)
	check(w.rng.state==rng_state,"egg prediction does not consume RNG")
	w.rng.randi_range(0,1); var egg_uid:=w.spawn("CATERPIE",bank,"FEMALE",true,[a.uid,a.uid]); var egg:Dictionary=w.animals[egg_uid]
	check(egg.size_value==expected.size_value and int(egg.personal_id)==int(expected.personal_id),"predicted nest requirement matches actual newborn")
	check(w.Habitat.fits_grass({"species_id":"CATERPIE","is_egg":false,"size_value":0.0}) and not w.Habitat.fits_grass({"species_id":"CATERPIE","is_egg":false,"size_value":1.0}),"large larva cannot hide inside the same small grass tile")
	w=fixture(); a=actor(w,"BUTTERFREE",Vector2i(12,35),1.0)
	var here:Vector2i=w.pos(a.cell); var p:=Vector3(here.x*32,here.y*32,0)
	check(not Space.player_clear(w,here+Vector2i(3,0),here+Vector2i(1,0)),"player cannot cross enlarged grounded body")
	w.player_obstacle=here+Vector2i(2,0)
	check(not Space.permits(w,a,p,p+Vector3(32,0,0)),"large actor cannot enter player footprint")
	w.player_obstacle=Vector2i(-1,-1)
	check(not Space.solid_clear(w,a,Vector3(0,0,0),Vector3(0,0,0)),"large body cannot protrude outside ecology boundary")
	var old_energy:float=a.energy; w.space_segments.clear(); Space.reserve(w,a,p,p+Vector3(32,0,0)); var large_cost:float=old_energy-a.energy
	a.size_value=0.0; a.energy=old_energy; w.space_segments.clear(); Space.reserve(w,a,p,p+Vector3(32,0,0)); var small_cost:float=old_energy-a.energy
	check(large_cost>small_cost and small_cost>0,"real movement segment charges size dependent energy")
	check(Size.impulse_response({"size_value":0.0},1.0)>Size.impulse_response({"size_value":1.0},1.0),"shared impulse response reflects mass without changing HP")
	w=fixture(); var leaf:Dictionary={}
	for r in w.resources.values():
		if r.kind=="leaf" and w.Habitat.leaf_mass(r)==0.15: leaf=r; break
	a=actor(w,"CATERPIE",w.pos(leaf.cell),0.0); leaf.stock=1
	var can_small:bool=w.Habitat.can_handle(w,a,leaf)
	var picked_small:bool=w.Habitat.pick(w,a,leaf)
	if picked_small: w.Habitat.drop(w,leaf,w.pos(a.cell))
	a.size_value=1.0
	check(not can_small and not picked_small and w.Habitat.pick(w,a,leaf) and leaf.carrier==a.uid and leaf.stock==1,"physical carry rejects small actor and transfers same heavy leaf to strong large actor")
	print("SIZE_LIFE_QA ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
