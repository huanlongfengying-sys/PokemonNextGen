extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var meals:Dictionary={}
var deaths:Dictionary={}
var severe:Dictionary={}
var initial:Dictionary={}
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func record(w:S.W,e:Dictionary)->void:
 var id:String=w.animals.get(e.uid,{}).get("species_id","")
 if e.kind in ["eat_leaf","eat_seed","nectar","meat_eaten","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","feed_chick","drink"]:
  var row:Dictionary=meals.get(id,{})
  row[e.kind]=int(row.get(e.kind,0))+1;meals[id]=row
 if e.kind=="death":deaths[id+":"+str(e.data.get("cause","unknown"))]=int(deaths.get(id+":"+str(e.data.get("cause","unknown")),0))+1
func report(w:S.W)->Dictionary:
 var living:=0;var eggs:=0;var families:Dictionary={};var stocks:Dictionary={};var bounds:=true
 for a in w.animals.values():
  if not a.alive:continue
  living+=1
  if a.is_egg:eggs+=1
  var f:String=w.Profiles.get_profile(a).get("tribe_family",a.species_id)
  families[f]=int(families.get(f,0))+1
 for r in w.resources.values():
  stocks[r.kind]=int(stocks.get(r.kind,0))+int(r.stock)
  if r.stock<0 or r.stock>r.capacity:bounds=false
 var lost:Array=[]
 for f in initial:
  if not families.has(f):lost.append(f)
 return {"minute":w.minute,"living":living,"eggs":eggs,"families":families,"lost_families":lost,"stocks":stocks,"meals":meals,"deaths":deaths,"severe_actor_minutes":severe,"water":w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"bounds":bounds,"meat":w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"residue":w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"materials":w.Materials.valid_balance(w,w.animals,w.caves,w.totals),"ambient":w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves),"births":w.totals.births,"death_count":w.totals.deaths}
func run()->void:
 var id:="4,3";var max_seconds:=90;var target:=4320
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("region="):id=arg.substr(7)
  if arg.begins_with("seconds="):max_seconds=int(arg.substr(8))
 var w:=S.create_at_epoch(id,0)
 if w==null:print("REGION_LONG_SETUP_FAIL");quit(1);return
 var founders:=w.animals.size()
 for a in w.animals.values():initial[w.Profiles.get_profile(a).get("tribe_family",a.species_id)]=true
 w.ecology_receipt.connect(func(e):record(w,e))
 var start:=Time.get_ticks_msec();var last:=start;var next_day:=1440
 while w.minute<target and Time.get_ticks_msec()-start<max_seconds*1000:
  var goal:=S.clock(w)+480
  while not S.advance_toward(w,goal,0):pass
  for a in w.animals.values():
   if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95):severe[a.species_id]=int(severe.get(a.species_id,0))+5
  if not w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells):failures.append("water at "+str(w.minute));break
  if w.minute>=next_day:
   print("REGION_LONG_DAY ",id," ",JSON.stringify(report(w)))
   next_day+=1440
  if Time.get_ticks_msec()-last>=10000:
   last=Time.get_ticks_msec()
   print("REGION_LONG_PROGRESS ",id," minute=",w.minute," meal_species=",meals.size()," severe_species=",severe.size())
   await process_frame
 var out:=report(w)
 out.region=id;out.founders=founders;out.complete=w.minute>=target;out.target=target
 out.wall_ms=Time.get_ticks_msec()-start
 out.rate=float(S.clock(w))/60.0/maxf(0.001,float(out.wall_ms)/1000.0)
 out.population_balance=out.living==founders+out.births-out.death_count
 out.restore=S.restore_native(id,S.decode(S.encode(w.snapshot())))!=null
 print("REGION_LONG_RESULT ",JSON.stringify(out))
 for k in ["water","bounds","meat","residue","materials","ambient","population_balance","restore","complete"]:
  if not out[k]:failures.append(k)
 if not out.lost_families.is_empty():failures.append("extirpation")
 if not severe.is_empty():failures.append("severe needs")
 print("REGION_LONG_GATE ",failures)
 quit(0 if failures.is_empty() else 1)
