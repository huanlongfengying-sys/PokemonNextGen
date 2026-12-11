extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
var failures:=0
var checks:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",label)
func _initialize()->void:call_deferred("run")
func run()->void:
 var w:=S.model("4,3")
 var aquatic:="";var fruit:="";var seed:=""
 for id in w.Profiles.FAMILY:
  var p:Dictionary=w.Profiles.FAMILY[id]
  if float(p.get("hunger_rate",0))<=0:continue
  match G.nutrition_kind(p):
   "aquatic":aquatic=id
   "fruit":fruit=id
   "seed":seed=id
 check(aquatic!="" and fruit!="" and seed!="","registered real diets")
 if failures>0:quit(1);return
 var a:Dictionary={"species_id":aquatic,"size_value":0.5}
 var p:Dictionary=w.Profiles.get_profile(a)
 check(is_equal_approx(G.daily_food(w,a),w.Profiles.Size.daily_food(a,p,4.0)),"aquatic intake uses native four-unit nutrition")
 var f:Dictionary={"species_id":fruit,"size_value":0.5}
 check(is_equal_approx(G.daily_food(w,f),w.Profiles.Size.daily_food(f,w.Profiles.get_profile(f),16.0)),"fruit intake uses native sixteen-unit nutrition")
 # Detached controlled resource fixture, no production save or food grant.
 w.resources={"shrub:test":{"kind":"shrub","stock":10000,"capacity":10000,"environment":{"health":100,"products":{"fruit":0}}},"water:test":{"kind":"water","stock":10000,"capacity":10000,"environment":{"area":1000}}}
 var no_fruit:=G.capacity_report(w,fruit)
 check(no_fruit.food==0 and not no_fruit.room,"shrub biomass cannot masquerade as ripe fruit")
 w.resources["shrub:test"].environment.products.fruit=10000
 var ripe:=G.capacity_report(w,fruit)
 var seeds:=G.capacity_report(w,seed)
 check(is_equal_approx(ripe.food,2000.0) and ripe.room,"real ripe fruit enables admission")
 w.resources["water:test"].environment.water_medium="marine"
 var salty:=G.capacity_report(w,fruit)
 check(not salty.room and not salty.water_ok and salty.water_supply.fresh==0,"ocean cannot satisfy land animal thirst")
 w.resources["water:test"].environment.water_medium="fresh"
 check(G.capacity_report(w,fruit).water_ok,"fresh water restores compatible drinking budget")
 check(not G.water_budget_ok({"fresh":5.0,"marine":20.0},{"fresh":6.0,"marine":1.0,"flexible":1.0}),"marine surplus cannot offset fresh shortage")
 check(not G.water_budget_ok({"fresh":10.0,"marine":10.0},{"fresh":8.0,"marine":8.0,"flexible":5.0}),"flexible consumers cannot double-count reserved water")
 check(G.water_budget_ok({"fresh":10.0,"marine":10.0},{"fresh":8.0,"marine":8.0,"flexible":4.0}),"flexible consumers can use both genuine surpluses")
 check(is_equal_approx(seeds.food,2500.0),"seed eater converts actual fruit at native nutrition ratio")
 f.merge({"alive":true,"is_egg":false})
 w.animals={"fixture:fruit":f}
 check(is_equal_approx(G.capacity_report(w,seed).food,(2000.0-G.daily_food(w,f))*1.25),"seed admission reserves existing fruit specialists' food")
 w.animals={}
 var budget:Dictionary={"seed":10.0,"fruit":20.0}
 check(is_equal_approx(G.founder_food_available(budget,"seed"),35.0),"founder seed budget uses same fruit conversion")
 G.reserve_founder_food(budget,"seed",20.0)
 check(is_equal_approx(budget.seed,0.0) and is_equal_approx(budget.fruit,12.0),"founders cannot count shared fruit twice")
 w.resources["shrub:test"].environment.health=0
 check(G.capacity_report(w,fruit).food==0,"dead inaccessible fruit not credited")
 print("CAPACITY_DIET_QA ",checks-failures,"/",checks)
 quit(0 if failures==0 else 1)
