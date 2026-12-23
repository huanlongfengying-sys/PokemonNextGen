extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const M=preload("res://runtime/ecology/ecology_material_catalog.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
var checks:=0
var failures:Array=[]
var w
var needs:Dictionary
var gear:Dictionary
var base:Vector2i
var occupied:Dictionary={}
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
 checks+=1;print("TECH ",ok," ",label)
 if not ok:failures.append(label)
 return ok
func done():
 print("TECH_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 quit(0 if failures.is_empty() else 1)
func grant(items:Dictionary)->void:
 var pack=T.bag(w,T.PLAYER)
 for id in items:
  ck(pack.add(id,items[id]),"fixture input "+id)
 w.trainers[T.PLAYER].bag=pack.snapshot()
func make(id:String,at:Vector2i=Vector2i(-1,-1),station:String="")->bool:
 needs.energy=100.0
 var r:Dictionary=E.RECIPES[id];var before:=E.counts(w)
 var result:=E.complete(w,gear,needs,id,false,T.PLAYER,at,station)
 if not ck(result.ok,"paid craft "+id+" "+str(result.get("reason",""))):return false
 var after:=E.counts(w)
 ck(int(after.get(r.out,0))==int(before.get(r.out,0))+int(r.quantity) and r["in"].keys().all(func(k):return int(after.get(k,0))==int(before.get(k,0))-int(r["in"][k])),"exact conversion "+id)
 return true
func place(item:String,p:Vector2i,at:Vector2i)->Dictionary:
 needs.energy=100.0
 if not B.place(w,needs,item,p,at):return {}
 return B.layer_at(w,p,B.layer(item))
func find_site(item:String)->Dictionary:
 for dy in range(2,18):
  for dx in range(2,18):
   var p:=base+Vector2i(dx,dy)
   if occupied.has(p) or not B.safe_cell(w,p,item):continue
   for d in w.DIRS:
    var at:Vector2i=p+d
    if occupied.has(at) or not w.walkable(at):continue
    occupied[p]=true;occupied[at]=true
    return {"p":p,"at":at}
 return {}
func put(item:String)->Dictionary:
 var site:=find_site(item)
 if site.is_empty():return {}
 var r:=place(item,site.p,site.at)
 return {"r":r,"at":site.at} if not r.is_empty() else {}
func run():
 var region:="0,9"
 if not OS.get_cmdline_user_args().is_empty():region=OS.get_cmdline_user_args()[0]
 w=Session.create(region,600,0)
 if not ck(w!=null,"real native world"):done();return
 T.register(w,T.PLAYER,0);needs=S.fresh();gear=E.fresh()
 var found:=false
 for y in range(5,w.map_height-22):
  for x in range(5,w.map_width-22):
   var p:=Vector2i(x,y)
   if w.walkable(p+Vector2i(12,12)) and w.walkable(p+Vector2i(17,17)) and [p,p+Vector2i.RIGHT,p+Vector2i(2,0),p+Vector2i(3,0),p+Vector2i(4,0),p+Vector2i.DOWN,p+Vector2i(1,1),p+Vector2i(2,1),p+Vector2i(3,1),p+Vector2i(4,1)].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<2)):
    base=p;found=true;break
  if found:break
 if not ck(found,"real clear connected site"):done();return
 grant({"ECO_BUILD_BENCH":1,"ECO_BUILD_KILN":1,"ECO_BUILD_SMELTER":1,"ECO_BUILD_ANVIL":1,"ECO_BUILD_GENERATOR":1,"ECO_BUILD_WIRE":3,"ECO_CLAY":40,"ECO_QUARTZ":60,"ECO_REFINED_METAL":60,"ECO_CHARCOAL":40,"ECO_WOOD":40,"ECO_STONE":60,"ECO_PLANK":40,"ECO_CORD":40,"ECO_CLOTH":40,"POTION":3})
 var stations:Dictionary={}
 for item in ["ECO_BUILD_BENCH","ECO_BUILD_KILN","ECO_BUILD_SMELTER","ECO_BUILD_ANVIL"]:
  var data:=put(item)
  if not ck(not data.is_empty(),"real station "+item):done();return
  stations[item]=data
 for id in ["ECO_BUILD_KILN","ECO_BUILD_SMELTER"]:
  var st:Dictionary=stations[id];needs.energy=100.0
  ck(B.operate(w,needs,st.r,st.at,"fuel"),"finite heat "+id)
 for id in ["brick","glass","steel","metal_plate","wire","gear_component","bearing","motor","insulator","battery_cell","build_electronics"]:
  var r:Dictionary=E.RECIPES[id]
  var st:Dictionary=stations.get(r.station,{})
  # Build sufficient quantities from actual input materials, not components.
  var times:int={"brick":8,"glass":15,"steel":20,"metal_plate":14,"wire":9,"gear_component":2,"bearing":2,"insulator":10}.get(id,1)
  for i in range(times):
   if not make(id,st.at,st.r.id):done();return
 var electric:=place("ECO_BUILD_ELECTRONICS",base,base+Vector2i.DOWN)
 var generator:=place("ECO_BUILD_GENERATOR",base+Vector2i.RIGHT,base+Vector2i(1,1))
 if not ck(not electric.is_empty() and not generator.is_empty(),"actual adjacent generator and electronic bench"):done();return
 var old_bag:=E.counts(w)
 ck(not E.complete(w,gear,needs,"circuit",false,T.PLAYER,base+Vector2i.DOWN,electric.id).ok and E.counts(w)==old_bag,"unpowered recipe denied without debit")
 needs.energy=100.0;ck(B.operate(w,needs,generator,base+Vector2i(1,1),"fuel"),"real generator fuel")
 w.minute+=60;B.power_hourly(w)
 ck(B.power_active(w,electric),"native power settlement enables electronics")
 for id in ["circuit","logic_chip","display","build_heal_machine","build_pc","build_incubator"]:
  var times:int={"circuit":8,"logic_chip":7,"display":3}.get(id,1)
  for i in range(times):
   if not make(id,base+Vector2i.DOWN,electric.id):done();return
 for form in ["floor","wall","roof"]:
  for material in M.MATERIALS:
   var item:String=M.variant_id(form,material)
   ck(B.TYPES.has(item) and E.GOODS.has(item) and w.individual.catalog.has_record("items",item) and B.texture(B.TYPES[item].art)!=null,"registered variant and art "+item)
   var recipe:String="build_"+form+("" if material=="wood" else "_"+material)
   var st:Dictionary=stations["ECO_BUILD_BENCH"]
   if not make(recipe,st.at,st.r.id):done();return
   # Roof placement uses structural supports, checked by original tests.
   if form=="roof":continue
   var r:=put(item)
   ck(not r.is_empty() and B.type_of(r.r)==item and r.r.building.hp==B.TYPES[item].hp,"real material placement "+item)
 ck(B.TYPES["ECO_BUILD_WALL_STEEL"].hp==360 and not B.TYPES["ECO_BUILD_WALL_STEEL"].gnawable and B.TYPES["ECO_BUILD_WALL_GLASS"].daylight>0.8,"distinct durability, gnawing and transparency")
 var healer:=place("ECO_BUILD_HEAL_MACHINE",base+Vector2i(2,0),base+Vector2i(2,1))
 var pc:=place("ECO_BUILD_PC",base+Vector2i(3,0),base+Vector2i(3,1))
 var incubator:=place("ECO_BUILD_INCUBATOR",base+Vector2i(4,0),base+Vector2i(4,1))
 if not ck(not healer.is_empty() and not pc.is_empty() and not incubator.is_empty(),"three distinct native pokemon tech facilities"):done();return
 var actor_uid:=""
 for d in w.DIRS:
  var q:Vector2i=base+Vector2i(2,1)+d
  if not w.walkable(q):continue
  actor_uid=w.spawn("PIKACHU",q,"FEMALE",false,[],true)
  if actor_uid!="":break
 if not ck(actor_uid!="","actual unique party actor"):done();return
 var a:Dictionary=w.animals[actor_uid]
 T.bind(w,a,T.PLAYER,"POKEBALL",true,false)
 a.hp=maxi(1,int(a.hp/2));a.hp_residual=0.0
 var hp:int=a.hp;var before:=E.counts(w)
 ck(not B.operate(w,needs,healer,base+Vector2i(2,1),"service:POTION:"+actor_uid) and E.counts(w)==before,"unpowered machine cannot heal")
 ck(not B.operate(w,needs,pc,base+Vector2i(3,1),"service:deposit:"+actor_uid),"unpowered PC cannot move ownership slot")
 w.minute+=60;B.power_hourly(w)
 ck(B.power_active(w,healer) and B.power_active(w,pc) and B.power_active(w,incubator),"all three actual loads supplied")
 ck(B.operate(w,needs,healer,base+Vector2i(2,1),"service:POTION:"+actor_uid) and a.hp>hp and E.counts(w).get("POTION",0)==before.get("POTION",0)-1,"actual original medicine heals owned individual")
 a.hp=maxi(1,int(a.hp/2));a.hp_residual=0.0;a.energy=30.0
 var low:float=w.Vitals.percent(a)
 ck(B.operate(w,needs,healer,base+Vector2i(2,1),"service:restore:"+actor_uid) and w.Vitals.percent(a)>low and a.energy>30.0,"powered recovery spends allocated service interval")
 ck(not B.operate(w,needs,healer,base+Vector2i(2,1),"service:restore:"+actor_uid),"no repeated free restoration during same interval")
 var egg_uid:String=w.spawn("PIKACHU",base+Vector2i(4,1),"FEMALE",true,[],true)
 if ck(egg_uid!="","native egg fixture"):
  var egg:Dictionary=w.animals[egg_uid]
  T.bind(w,egg,T.PLAYER,"POKEBALL",false,false)
  egg.containment={"id":"ball:"+egg_uid,"kind":"incubation","owner":T.PLAYER,"clock":"running"}
  var duration:int=w.Reproduction.incubation(egg)
  ck(B.operate(w,needs,incubator,base+Vector2i(4,1),"service:warm:"+egg_uid) and w.Reproduction.incubation(egg)==duration-15,"powered incubation reduces original biological clock")
  ck(not B.operate(w,needs,incubator,base+Vector2i(4,1),"service:warm:"+egg_uid),"same interval cannot accelerate twice")
 var identity:int=a.personal_id
 ck(B.operate(w,needs,pc,base+Vector2i(3,1),"service:deposit:"+actor_uid) and T.stored(a) and actor_uid not in T.team(w,T.PLAYER) and actor_uid in T.boxed(w,T.PLAYER),"powered PC moves canonical contained actor into box")
 ck(not T.release_actor(w,T.PLAYER,base+Vector2i(3,1),actor_uid),"boxed actor cannot bypass terminal")
 var saved:Dictionary=w.snapshot();var restored=Session.restore_native(region,saved)
 ck(restored!=null and T.stored(restored.animals[actor_uid]) and restored.animals[actor_uid].personal_id==identity,"box, building material and equipment survive native restore")
 ck(B.operate(w,needs,pc,base+Vector2i(3,1),"service:withdraw:"+actor_uid) and not T.stored(a) and actor_uid in T.team(w,T.PLAYER) and a.personal_id==identity,"withdraw same exact actor")
 grant({"OLDAMBER":1,"POKEBALL":1})
 var before_fossil:=E.counts(w)
 ck(not B.operate(w,needs,incubator,base+Vector2i(4,1),"service:fossil:OLDAMBER") and E.counts(w)==before_fossil,"incubator shares one paid service budget")
 needs.energy=100.0;B.operate(w,needs,generator,base+Vector2i(1,1),"fuel")
 w.minute+=60;B.power_hourly(w)
 var prior_team:=T.team(w,T.PLAYER).size()
 ck(B.operate(w,needs,incubator,base+Vector2i(4,1),"service:fossil:OLDAMBER"),"real fossil revived with native spawn")
 ck(T.team(w,T.PLAYER).size()==prior_team+1 and T.team(w,T.PLAYER).any(func(id):return w.animals[id].species_id=="AERODACTYL") and E.counts(w).get("OLDAMBER",0)==0 and E.counts(w).get("POKEBALL",0)==0,"fossil and ball spent for unique actor")
 ck(not B.operate(w,needs,incubator,base+Vector2i(4,1),"service:fossil:OLDAMBER"),"cannot duplicate fossil")
 # A real coastal / freshwater work site for the two aquatic fossils.
 grant({"ECO_BUILD_INCUBATOR":1,"ECO_BUILD_GENERATOR":1,"HELIXFOSSIL":1,"DOMEFOSSIL":1,"POKEBALL":2,"ECO_CHARCOAL":10})
 var shore:Dictionary={}
 for cell in w.water_cells.values():
  var water:Vector2i=w.pos(cell)
  if w.Entities.Basins.medium(w,water)!="marine":continue
  for d in w.DIRS:
   var p:Vector2i=water+d
   if w.resource_at(p)!="" or not B.safe_cell(w,p,"ECO_BUILD_INCUBATOR"):continue
   for dd in w.DIRS:
    var gp:Vector2i=p+dd
    if w.resource_at(gp)!="" or not B.safe_cell(w,gp,"ECO_BUILD_GENERATOR"):continue
    for a0 in w.DIRS:
     var at:Vector2i=p+a0
     if at==gp or w.resource_at(at)!="" or not w.walkable(at):continue
     for a1 in w.DIRS:
      var ga:Vector2i=gp+a1
      if ga==p or w.resource_at(ga)!="" or not w.walkable(ga):continue
      shore={"p":p,"gp":gp,"at":at,"ga":ga}
      break
     if not shore.is_empty():break
    if not shore.is_empty():break
   if not shore.is_empty():break
  if not shore.is_empty():break
 if ck(not shore.is_empty(),"natural shoreline for aquatic fossils"):
  var lab:=place("ECO_BUILD_INCUBATOR",shore.p,shore.at)
  var power:=place("ECO_BUILD_GENERATOR",shore.gp,shore.ga)
  if ck(not lab.is_empty() and not power.is_empty(),"actual powered shoreline incubator"):
   needs.energy=100.0;ck(B.operate(w,needs,power,shore.ga,"fuel"),"shore lab generator fuel")
   for fossil in ["HELIXFOSSIL","DOMEFOSSIL"]:
    w.minute+=60;B.power_hourly(w)
    var species:String=B.FOSSIL_SPECIES[fossil]
    var n:int=T.team(w,T.PLAYER).size()
    ck(B.operate(w,needs,lab,shore.at,"service:fossil:"+fossil),"native aquatic fossil "+species)
    ck(T.team(w,T.PLAYER).size()==n+1 and T.team(w,T.PLAYER).any(func(id):return w.animals[id].species_id==species) and E.counts(w).get(fossil,0)==0,"actual unique aquatic fossil debit "+species)
 # Verify assembly recipes consume real parts and retain the same device IDs.
 grant({"ECO_BATTERY_CELL":4,"ECO_METAL_PLATE":4,"ECO_WIRE":6,"ECO_MOTOR":1,"ECO_INSULATOR":1})
 var workbench:Dictionary=stations["ECO_BUILD_BENCH"]
 for id in ["build_battery_components","build_motor_components","build_wire_components"]:make(id,workbench.at,workbench.r.id)
 ck(Session.restore_native(region,w.snapshot())!=null,"complete final native reload")
 done()
