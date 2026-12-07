extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var candidates:=Save.new(Save.FORMAL_PATH).candidates()
 if candidates.is_empty():quit(1);return
 var state:Dictionary=candidates[0].state
 var id:String=state.regional_world.active
 var known:=S.known_ids(state.ecology,state.regional_world.dormant)
 var w:=S.restore_native(id,state.ecology,known)
 if w==null or not w.PopulationLimit.reactivate(w).ok:quit(1);return
 var initial:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
 var checks:=0;var positives:=0;var old_us:=0;var new_us:=0
 var actors:Array=[]
 for a in w.animals.values():
  if w.visible_body(a) and not a.is_egg and not w.Profiles.aquatic_resident(a) and (w.Profiles.bird(a) or w.Profiles.rodent(a)):actors.append(a)
 var water_ids:Array=w.resource_kind_index.get("water",[])
 for i in range(0,actors.size(),maxi(1,int(actors.size()/4))):
  var a:Dictionary=actors[i];var here:Vector2i=w.pos(a.cell)
  var old_query:Dictionary={"uid":a.uid};var new_query:Dictionary={"uid":a.uid}
  var sampled:Array=water_ids if i==0 else [water_ids[0],water_ids[int(water_ids.size()/2)],water_ids[-1]]
  for rid in sampled:
   var r:Dictionary=w.resources[rid]
   w.set_meta("exact_bounded_supply",false)
   var t:=Time.get_ticks_usec()
   var all:Array=w.resource_cells(a,r,true,-1,old_query)
   var old:Array=all.filter(func(p):return w.distance(here,p)<=7)
   old_us+=Time.get_ticks_usec()-t
   w.set_meta("exact_bounded_supply",true);t=Time.get_ticks_usec()
   var next:Array=w.nearby_resource_cells(a,r,true,7,new_query)
   new_us+=Time.get_ticks_usec()-t
   if old!=next:print("NEAR_DIFF ",a.uid," ",rid," ",old," ",next);quit(1);return
   var probes:Array=[here,Vector2i(0,0),Vector2i(w.map_width-1,w.map_height-1)]
   if not all.is_empty():
    probes.append(all[0]);probes.append(all[-1]);probes.append(all[int(all.size()/2)])
   for p in probes:
    var got:bool=w.resource_cell_contains(a,r,true,p,{"uid":a.uid})
    if got!=(p in all):print("MEMBERSHIP_DIFF ",a.uid," ",rid," ",p);quit(1);return
    positives+=int(got);checks+=1
  print("WATER_PAIR_PROGRESS ",i," checks=",checks," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 print("WATER_EXACT checks=",checks," positives=",positives," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 var x:=S.restore_native(id,initial,known);var y:=S.restore_native(id,initial,known)
 if x==null or y==null:quit(1);return
 x.set_meta("exact_bounded_supply",false)
 var tested:=0;old_us=0;new_us=0
 for a in x.animals.values():
  if not x.Profiles.bird(a) or not x.Profiles.mobile(a) or not x.Defense.grounded(a) or a.attached!="" or x.motor_active(a) or x.duel_of(a.uid)!="":continue
  var b:Dictionary=y.animals[a.uid]
  var kind:="water" if tested%2==0 else "seed"
  var t:=Time.get_ticks_usec()
  var old:bool=x.urgent_ground_supply(a,kind)
  old_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec()
  var next:bool=y.urgent_ground_supply(b,kind)
  new_us+=Time.get_ticks_usec()-t
  if old!=next or x.snapshot()!=y.snapshot():print("URGENT_DIFF ",a.uid," ",kind," ",old," ",next);quit(1);return
  tested+=1
  print("URGENT_PAIR ",tested," ",kind," success=",next," old_paths=",x.urgent_path_probes," new_paths=",y.urgent_path_probes," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
  if tested>=2:break
 print("URGENT_EXACT cases=",tested," old_paths=",x.urgent_path_probes," new_paths=",y.urgent_path_probes)
 if tested<2:quit(1);return
 x=S.restore_native(id,initial,known);y=S.restore_native(id,initial,known)
 if x==null or y==null:quit(1);return
 x.set_meta("exact_bounded_supply",false)
 old_us=0;new_us=0
 for i in range(10):
  var t:=Time.get_ticks_usec();x.tick();old_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();y.tick();new_us+=Time.get_ticks_usec()-t
  if x.snapshot()!=y.snapshot():
   var xx:=x.snapshot();var yy:=y.snapshot()
   for k in xx:
    if xx[k]!=yy.get(k):print("BIO_DIFF ",i," ",k)
   quit(1);return
  print("BIO_PAIR ",i," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 print("BIO_EXACT ticks=10 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
 quit(0)
