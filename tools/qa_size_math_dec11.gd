extends SceneTree
const P=preload("res://runtime/ecology/ecology_profiles.gd")
const Z=P.Size
func _initialize():call_deferred("run")
func legacy_scale(a:Dictionary)->float:
 var q:=Z.percentile(a);var tier:=6
 for i in range(7):
  if q<Z.QUANTILES[i+1]:tier=i;break
 return lerpf(Z.SCALES[tier],Z.SCALES[tier+1],(q-Z.QUANTILES[tier])/(Z.QUANTILES[tier+1]-Z.QUANTILES[tier]))
func legacy_mass(a:Dictionary,p:Dictionary)->float:return pow(legacy_scale(a),float(p.get("mass_exponent",3.0)))*float(p.get("density_ratio",1.0))
func legacy_demand(a:Dictionary,p:Dictionary)->float:
 var kg:=maxf(0.1,float(p.get("native_weight_hg",60))/10.0);var maturity:=1.0
 if p.get("life_stage","")=="adult" and not a.get("parents",[]).is_empty() and a.has("incubation_minutes"):
  var incubation:=maxi(1,int(a.incubation_minutes));var elapsed:=Z.post_hatch_age(a)
  maturity=lerpf(0.12,1.0,clampf(float(elapsed)/float(incubation*2),0.0,1.0))
 return pow(kg*maturity/6.0,0.75)*pow(legacy_mass(a,p),0.75)*(1.75 if a.species_id=="SNORLAX" else 1.0)
func run():
 var bad:=0;var samples:=0;var before:=0;var after:=0
 for species in P.FAMILY:
  var p:Dictionary=P.FAMILY[species]
  for q in Z.QUANTILES+[0.023,0.12,0.5,0.89,0.981]:
   for j in range(8):
    var a:Dictionary={"species_id":species,"size_value":q,"hunger":float(j)*14.1,"parents":["a","b"] if j%2==0 else [],"age":j*600,"incubation_minutes":1200}
    var stock:=j*10+1;var value:=float(j)+3.0
    var t:=Time.get_ticks_usec()
    var scale:=legacy_scale(a);var inertia:=legacy_mass(a,p)/maxf(0.01,legacy_scale(a)*legacy_scale(a))
    var d:=legacy_demand(a,p);var amount:=maxi(1,ceili(minf(Z.MEAL_HUNGER,float(a.hunger))*d/maxf(0.01,value*Z.FOOD_UNIT_FACTOR)))
    var expected:float=mini(stock,amount)*value*Z.FOOD_UNIT_FACTOR/legacy_demand(a,p)
    before+=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
    var actual_scale:=Z.scale(a);var actual_inertia:=Z.inertia(a,p);var actual:=Z.food_gain(a,stock,value,p)
    after+=Time.get_ticks_usec()-t
    if scale!=actual_scale or inertia!=actual_inertia or expected!=actual or d!=Z.food_demand(a,p):bad+=1
    samples+=1
 print("SIZE_MATH_RESULT ",JSON.stringify({"samples":samples,"bad":bad,"old_us":before,"new_us":after}))
 quit(0 if bad==0 and samples>1000 else 1)

