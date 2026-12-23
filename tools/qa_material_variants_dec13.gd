extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const M=preload("res://runtime/ecology/ecology_material_catalog.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const V=preload("res://runtime/ecology/ecology_building_orbit.gd")
var w
var needs:Dictionary
var gear:Dictionary
var checks:=0
var failures:Array=[]
var site_cursor:=0
var variants:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures.append(label);print("FAIL ",label)
 return ok
func done():
 print("MATERIAL_VARIANTS_RESULT ",JSON.stringify({"checks":checks,"variants":variants,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func place(item:String,p:Vector2i,at:Vector2i)->Dictionary:
 needs.energy=100.0
 if not B.place(w,needs,item,p,at):return {}
 return B.layer_at(w,p,B.layer(item))
func find_site(item:String)->Dictionary:
 for i in range(site_cursor,64*64):
  var p:=Vector2i(5+i%64,5+int(i/64))
  if w.resource_at(p)!="" or not B.safe_cell(w,p,item):continue
  for d in w.DIRS:
   var q:Vector2i=p+d
   if not w.walkable(q) or w.resource_at(q)!="":continue
   site_cursor=i+1
   return {"p":p,"at":q}
 return {}
func run():
 w=Session.create("0,0",600,0)
 if not ck(w!=null,"native region"):done();return
 T.register(w,T.PLAYER,0);needs=S.fresh();gear=E.fresh()
 var bag=T.bag(w,T.PLAYER)
 var total:Dictionary={"ECO_BUILD_BENCH":1,"ECO_BUILD_WALL":20}
 for form in M.FORMS:
  for mat in M.FORMS[form].options:
   var key:String="build_"+form+("" if mat==M.FORMS[form].default else "_"+mat)
   var recipe:Dictionary=E.RECIPES.get(key,{})
   if not ck(not recipe.is_empty(),"recipe "+key):continue
   for id in recipe["in"]:total[id]=int(total.get(id,0))+int(recipe["in"][id])
 for id in total:ck(bag.add(id,total[id]),"fixture input "+id)
 w.trainers[T.PLAYER].bag=bag.snapshot()
 var site:=find_site("ECO_BUILD_BENCH")
 if not ck(not site.is_empty(),"bench site"):done();return
 var bench:=place("ECO_BUILD_BENCH",site.p,site.at)
 if not ck(not bench.is_empty(),"paid base bench"):done();return
 var made:Dictionary={}
 var art:Dictionary={}
 for form in M.FORMS:
  var seen:Dictionary={}
  for mat in M.FORMS[form].options:
   var item:String=M.variant_id(form,mat)
   var key:String="build_"+form+("" if mat==M.FORMS[form].default else "_"+mat)
   var r:Dictionary=B.TYPES.get(item,{})
   if not ck(not r.is_empty() and E.GOODS.has(item) and w.individual.catalog.has_record("items",item),"registered "+item):continue
   variants+=1
   var texture:=B.texture(r.art)
   if ck(texture!=null,"actual world art "+item):
    var hash_value:String=texture.get_image().get_data().hex_encode().sha256_text()
    ck(not seen.has(hash_value),"distinct material pixels "+item);seen[hash_value]=true
   ck(FileAccess.file_exists(ProjectSettings.globalize_path(E.GOODS[item].asset)),"actual inventory icon "+item)
   if r.has("open_art"):
    var open_tex:=B.texture(r.open_art)
    ck(open_tex!=null and open_tex!=texture,"open door image "+item)
   needs.energy=100.0
   var before:=E.counts(w)
   var recipe:Dictionary=E.RECIPES[key]
   var result:=E.complete(w,gear,needs,key,false,T.PLAYER,site.at,bench.id)
   if not ck(result.ok,"paid recipe "+key+" "+str(result.get("reason",""))):continue
   var after:=E.counts(w)
   ck(int(after.get(item,0))==int(before.get(item,0))+int(recipe.quantity) and recipe["in"].keys().all(func(k):return int(after.get(k,0))==int(before.get(k,0))-int(recipe["in"][k])),"exact ingredients "+key)
   if form=="roof":continue
   var loc:=find_site(item)
   if not ck(not loc.is_empty(),"legal site "+item):continue
   var built:=place(item,loc.p,loc.at)
   if not ck(not built.is_empty(),"paid placement "+item):continue
   ck(built.building.hp==r.hp and B.base_type(built)==M.FORMS[form].base,"durability and base shape "+item)
   ck(B.valid(w,built,w.minute),"valid native building "+item)
   if form in ["bench","table"]:ck(B.station_matches(built,M.FORMS[form].base),"material-independent station "+item)
   if form in ["door","fence_gate"]:
    needs.energy=100.0
    ck(B.operate(w,needs,built,loc.at,"door") and B.art(built,w.minute)==r.open_art,"real gate operation "+item)
   made[item]=built.id
 # Each roof really encloses an independently supported cell.
 var light:Dictionary={}
 for mat in M.FORMS.roof.options:
  var item:String=M.variant_id("roof",mat)
  var center:=Vector2i(-1,-1)
  for i in range(64*64):
   var p:=Vector2i(5+i%64,5+int(i/64))
   if w.resource_at(p)!="" or not w.walkable(p):continue
   if w.DIRS.all(func(d):return w.resource_at(p+d)=="" and B.safe_cell(w,p+d,"ECO_BUILD_WALL")):
    center=p;break
  if not ck(center.x>=0,"roof site "+item):continue
  var ok:=true
  for d in w.DIRS:ok=not place("ECO_BUILD_WALL",center+d,center).is_empty() and ok
  if not ck(ok,"paid enclosure "+item):continue
  var roof:=place(item,center,center)
  if not ck(not roof.is_empty() and B.indoor(w,center),"supported enclosed roof "+item):continue
  light[mat]=B.daylight_factor(w,center)
  made[item]=roof.id
 ck(light.get("glass",0)>light.get("wood",1),"glass roof passes real daylight")
 var restored=Session.restore_native("0,0",w.snapshot())
 if ck(restored!=null,"full material region reload"):
  for item in made:ck(restored.resources.has(made[item]) and B.type_of(restored.resources[made[item]])==item,"same material after reload "+item)
 done()
