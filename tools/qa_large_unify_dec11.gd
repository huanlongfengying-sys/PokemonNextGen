extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const C=O.Macro
const R=preload("res://tools/qa_solid_reference_dec11.gd")
const P=C.Profiles
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func food_ref(s:Dictionary,a:Dictionary,r:Dictionary,shore:bool,primary:bool)->Dictionary:
 var p:=P.get_profile(a);var kind:String=r.kind
 if P.aquatic_resident(a) and kind=="aquatic":
  var diet:=C.More.water_food_at(int(s.rng_seed),C.cell(r.cell),s.water_cells,s.totals.get("world_geography_v3",false))
  return {"stock":int(r.stock),"per":C.More.water_food_value(diet),"kind":"aquatic"} if diet in C.water_diet(a) else {}
 if P.aquatic_resident(a) and (not shore or kind not in ["berry","tree","shrub"]):return {}
 if primary and not P.aquatic_resident(a) and kind==p.get("diet","") and kind in ["tree","seed","flower"] and int(r.stock)>0 and r.get("environment",{}).get("health",100)>0:
  return {"stock":int(r.stock),"per":C.Special.ordinary_value(a,kind),"kind":kind}
 if kind=="berry":
  var bid:=C.Berries.id_of(r)
  return {"stock":int(r.stock),"per":float(C.Berries.rows()[bid].nutrition),"kind":"berry","berry":bid} if C.Berries.wild_food(bid) else {}
 if C.Berries.is_plant(r):
  var bid:=C.Berries.id_of(r)
  if C.Berries.wild_food(bid) and r.environment.health>0 and int(r.environment.products.fruit)>0:return {"stock":int(r.environment.products.fruit),"per":float(C.Berries.rows()[bid].nutrition),"kind":"berry_plant","berry":bid}
 if kind in ["tree","shrub"] and not C.Berries.is_plant(r) and r.get("environment",{}).get("health",100)>0 and int(r.get("environment",{}).get("products",{}).get("fruit",0))>0:
  return {"stock":int(r.environment.products.fruit),"per":C.Special.ordinary_value(a,"fruit"),"kind":"fruit"}
 if not P.aquatic_resident(a) and kind=="grass" and P.grass_nutrition(a)>0 and r.get("environment",{}).get("health",100)>=15:
  return {"stock":int(r.stock),"per":P.grass_nutrition(a),"kind":kind,"fallback":p.get("diet","") not in ["tree","grass"]}
 if not P.aquatic_resident(a) and kind==p.get("diet","") and kind in ["tree","seed","flower"] and r.get("environment",{}).get("health",100)>0:
  return {"stock":int(r.stock),"per":C.Special.ordinary_value(a,kind),"kind":kind}
 return {}
func run():
 var w:=S.model(S.Atlas.ANCHOR);w.setup()
 if not w.KantoTrialMap.install_founders(w):quit(2);return
 w.minute=720
 w.configure_cohort_policy(Vector2i(-1,-1),32,"")
 var l:=C.Ledger.new(O.ledger_state(w),S.Atlas.ANCHOR,w)
 l.detailed_records=w.animals
 var snap:Dictionary=w.snapshot()
 var rng:=RandomNumberGenerator.new();rng.seed=121126
 var actors:Array=w.animals.values()+w.habitat_records.values()
 if actors.is_empty():quit(2);return
 var resources:Array=[]
 for r in w.resources.values():
  if r.kind in ["tree","grass","shrub","flower","seed","berry","aquatic"]:resources.append(r)
 if resources.is_empty():quit(2);return
 var state:=O.ledger_state(w)
 var bad:=0;var old_food:=0;var new_food:=0;var foods:=0
 for a in actors:
  var p:=P.get_profile(a)
  for i in range(160):
   var r:Dictionary=resources[rng.randi_range(0,resources.size()-1)];var shore:bool=i%2==0;var primary:bool=i%4<2
   var t:=Time.get_ticks_usec();var expected:=food_ref(state,a,r,shore,primary);old_food+=Time.get_ticks_usec()-t
   t=Time.get_ticks_usec();var actual:=C.food_row(state,a,r,shore,primary,p);new_food+=Time.get_ticks_usec()-t
   bad+=int(expected!=actual);foods+=1
 ck(foods>0 and bad==0,"food classification across real species and resource stocks")
 var solid_bad:=0;var solid_samples:=0;var old_solid:=0;var new_solid:=0
 for i in range(3500):
  var a:Dictionary=actors[i%actors.size()]
  var p:=Vector2(rng.randf_range(16,w.map_width*32-16),rng.randf_range(16,w.map_height*32-16))
  var z:float=[0.0,0.0,10.0,55.0,-10.0][i%5]
  var f:=Vector3(p.x,p.y,z);var t:=f if i%3==0 else f+Vector3(rng.randf_range(-80,80),rng.randf_range(-80,80),float(i%4)*8.0)
  var stamp:=Time.get_ticks_usec();var expected:=R.solid_clear(w,a,f,t);old_solid+=Time.get_ticks_usec()-stamp
  stamp=Time.get_ticks_usec();var actual:=w.SpatialMotion.solid_clear(w,a,f,t);new_solid+=Time.get_ticks_usec()-stamp
  solid_bad+=int(expected!=actual);solid_samples+=1
 ck(solid_bad==0,"3500 actual swept ground, air and water geometry decisions equal")
 var sites:=0;var site_bad:=0;var site_old:=0;var site_new:=0;var clear_count:=0
 for i in range(12):
  var a:Dictionary=actors[i%actors.size()];var center:=w.pos(a.cell);var context:Dictionary={}
  for j in range(64):
   var p:=center+Vector2i(rng.randi_range(-12,12),rng.randi_range(-12,12))
   if not w.inside(p):continue
   var t:=Time.get_ticks_usec();var expected:=C.stage_site(l,a,p,true);site_old+=Time.get_ticks_usec()-t
   t=Time.get_ticks_usec();var actual:=C.stage_site(l,a,p,true,context);site_new+=Time.get_ticks_usec()-t
   clear_count+=int(actual);site_bad+=int(expected!=actual);sites+=1
 ck(site_bad==0 and clear_count>0,"shared per-search body samples preserve every placement decision")
 ck(snap==w.snapshot(),"all read-only queries preserve real world snapshot")
 print("LARGE_UNIFY_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"food_samples":foods,"food_bad":bad,"food_old_us":old_food,"food_new_us":new_food,"solid_samples":solid_samples,"solid_bad":solid_bad,"solid_old_us":old_solid,"solid_new_us":new_solid,"sites":sites,"site_bad":site_bad,"clear_sites":clear_count,"site_old_us":site_old,"site_new_us":site_new}))
 quit(0 if failures.is_empty() else 1)

