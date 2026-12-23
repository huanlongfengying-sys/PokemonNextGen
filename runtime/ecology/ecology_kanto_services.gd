extends RefCounted
## Seed one small settlement per site, not one full town per map cell.
## A deterministic blueprint, not an NPC population or parallel economy.
const A=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const LANDMARK_USE={"oak_lab":"研究所","bill_lab":"研究所","power_plant":"发电","pokemon_tower":"纪念塔","silph":"西尔佛","department_store":"商场","ss_anne":"港口","cinnabar_lab":"研究所","indigo":"联盟"}
const SHARED={"商场":["商业"],"联盟":["医疗","训练"]}
const NATURAL=["郊区","扩张","农田","海角","河道","北桥","河港"]
static func plan(site:String)->Dictionary:
 var spec:Dictionary=A.Layout.SITES.get(site,{})
 if spec.get("kind","") not in ["settlement","facility"]:return {}
 var cells:Array=spec.cells
 var center:=Vector2.ZERO
 for id in cells:center+=Vector2(A.point(id))
 center/=float(cells.size())
 var hub:String=cells[cells.size()/2]
 var ordered:Array=cells.duplicate()
 ordered.sort_custom(func(a,b):
  var x:=Vector2(A.point(a)).distance_squared_to(center)
  var y:=Vector2(A.point(b)).distance_squared_to(center)
  return x<y or (is_equal_approx(x,y) and a==hub and b!=hub))
 var plan_:Dictionary={}
 for id in cells:plan_[id]=[]
 var covered:Dictionary={}
 for mark in A.Layout.LANDMARKS:
  var m:Dictionary=A.Layout.LANDMARKS[mark]
  if m.site!=site or not LANDMARK_USE.has(mark):continue
  var use:String=LANDMARK_USE[mark]
  plan_[m.cell].append({"use":use,"landmark":mark})
  covered[use]=true
  for alias in SHARED.get(use,[]):covered[alias]=true
 # Essential public services share the central, road-linked district.
 for use in ["医疗","商业","道馆"]:
  if use in spec.districts and not covered.has(use):
   plan_[ordered[0]].append({"use":use,"landmark":""});covered[use]=true
 # At most one specialist workshop or service per town. Spread these
 # across nearby districts rather than replicating the entire town.
 var i:=0
 for use in spec.districts:
  if use in NATURAL or use=="住宅" or covered.has(use):continue
  plan_[ordered[i%ordered.size()]].append({"use":use,"landmark":""})
  covered[use]=true;i+=1
 if "住宅" in spec.districts:
  # Initial housing stock only. Do not spawn residents or claim occupancy.
  var homes:=mini(4,maxi(2,ceili(float(cells.size())/2.0)+1))
  for j in range(homes):
   var target:String=ordered[(j+1)%ordered.size()]
   plan_[target].append({"use":"住宅","landmark":""})
 return plan_
static func local(id:String)->Array:
 var site:=A.Layout.site_at(A.point(id))
 return plan(site).get(id,[])
