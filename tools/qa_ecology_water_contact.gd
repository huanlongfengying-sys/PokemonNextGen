extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Animator=preload("res://runtime/presentation/ecology_readable_animator.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func fixture()->Model:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(); w.animals.clear(); w.activities.clear(); w.tribes.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	return w
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func test_case(species:String,q:float,d:int)->void:
	var w:=fixture(); var a:Dictionary={}; var site:Dictionary={}
	for p in w.banks:
		var probe:Dictionary={"uid":"probe","species_id":species,"is_egg":false,"size_value":q,"attached":""}
		var candidate:=Motor.Contact.water_site(w,probe,p,w.water_cells)
		if candidate.is_empty() or candidate.direction!=d or not Space.landing_clear(w,probe,p) or not Motor.clear(w,probe,Vector2(p)*32,candidate.stand): continue
		var uid:=w.spawn(species,p,"FEMALE",false,[],true)
		if uid=="": continue
		a=w.animals[uid]; a.size_value=q; a.hunger=0; a.thirst=75; a.energy=98; a.hp=Vitals.maximum(a); a.hp_residual=0.0; a.activity="rest"
		site=candidate; break
	var label:="%s %.1f dir%d"%[species,q,d]
	check(not a.is_empty(),label+" legal bank contact")
	if a.is_empty(): return
	var stock:int=w.resources["water:pond"].stock; var before:float=a.thirst
	w.drink(a)
	check(a.has("rt_space") and w.resources["water:pond"].stock==stock and a.thirst==before,label+" no consumption before physical contact")
	if not a.has("rt_space"): return
	for i in range(8): Motor.advance_space(w,a)
	var snap:=w.snapshot(); var c:=fixture(); check(c.restore(JSON.parse_string(JSON.stringify(snap))) and norm(c.snapshot())==norm(snap),label+" exact approach save")
	var legal:=true
	for i in range(3000):
		Motor.advance_space(w,a)
		var p:=Space.location(w,a,w.pos(a.cell),0,false)
		if Space.collision_count(w,a,p,true)>0: legal=false
		if not a.has("rt_space"): break
	check(legal and not a.has("rt_space") and Motor.point(a).distance_to(site.stand)<0.01 and a.thirst==before,label+" reaches legal subcell contact pose")
	w.drink(a)
	var receipt:Dictionary={}
	for e in w.events:
		if e.kind=="drink" and e.uid==a.uid: receipt=e
	check(not receipt.is_empty() and receipt.data.has("contact") and w.resources["water:pond"].stock<stock and a.thirst<before,label+" actual debit at contact")
	if receipt.is_empty() or not receipt.data.has("contact"): return
	var animator:=Animator.new(); animator.particles_enabled=false; animator.sounds_enabled=false
	var node:=animator.make(a); root.add_child(node); node.position=Motor.point(a)+Vector2(16,32); node.set_meta("physical_motion",true); node.set_meta("physical_height",0.0); node.set_meta("food_receipt",receipt); node.set_meta("food_anchor",Motor.unpack(receipt.data.contact)); node.set_meta("food_age",0.0)
	animator.change(node,a,false,true)
	var seen:=false; var max_line:=0.0
	for i in range(30):
		animator.update(node,a,1.0/60.0,1.0,true)
		var contact:Line2D=node.get_node("MouthContact")
		if contact.visible:
			seen=true; max_line=maxf(max_line,contact.points[0].distance_to(contact.points[-1]))
	check(seen and max_line<=3.0*Motor.Profiles.Size.scale(a)+1.01,label+" actual mouth near edge, no long fake straw")
	node.free()
func run()->void:
	for species in ["CATERPIE","BUTTERFREE"]:
		for q in [0.0,0.5,1.0]:
			for d in [4,6]: test_case(species,q,d)
	print("WATER_CONTACT_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
