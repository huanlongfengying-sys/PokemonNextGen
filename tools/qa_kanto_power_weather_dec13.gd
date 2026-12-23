extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
var failed:=0
func _initialize():call_deferred("run")
func city_case():
 var path:="res://qa_reports/urban_soak_checkpoint_dec14.json"
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
 var id:String=doc.snapshot.regional_world.active
 var results:Array=[]
 for enabled in [false,true]:
  var w:=S.restore_native(id,doc.snapshot.ecology)
  if w==null:quit(2);return
  w.set_meta("essential_power_reserve",enabled)
  var start:int=w.minute;var heal:=0;var pc:=0;var lights:=0;var invalid:=0;var energy:=0
  for hour in range(1,49):
   w.minute=start+hour*60
   B.power_hourly(w)
   for r in w.resources.values():
    if B.power_role(r)=="battery" and (r.building.charge<0 or r.building.charge>B.TYPES[B.type_of(r)].charge_capacity):invalid+=1
    if not B.power_active(w,r):continue
    var spec:Dictionary=B.TYPES[B.type_of(r)]
    if not B.power_requested(w,r):invalid+=1
    heal+=int(spec.get("service","")=="heal");pc+=int(spec.get("service","")=="pc");lights+=int(spec.get("night_light",false));energy+=int(spec.demand)
   for e in w.recent_events("building_power_settled"):
    if e.minute!=w.minute:continue
    var d:Dictionary=e.data
    if int(d.generated)+int(d.stored_before)!=int(d.consumed)+int(d.stored_after)+int(d.spill):invalid+=1
   var prior:Dictionary=w.snapshot()
   B.power_hourly(w)
   if w.snapshot()!=prior:invalid+=1
  var valid:bool=S.restore_native(id,w.snapshot())!=null
  results.append({"reserve":enabled,"heal_hours":heal,"pc_hours":pc,"light_hours":lights,"energy":energy,"invalid":invalid,"restored":valid})
  w=null
 print("CITY_POWER_AB ",JSON.stringify(results))
 quit(0 if results[1].heal_hours>results[0].heal_hours and results.all(func(q):return q.invalid==0 and q.restored) else 1)
func run():
 if "--city-checkpoint" in OS.get_cmdline_user_args():city_case();return
 for id in ["6,1","3,5","5,7","6,4","0,0"]:
  var w=S.create(id,0,0)
  if w==null:failed+=1;continue
  var loads:Array=[];var batteries:Array=[]
  for r in w.resources.values():
   if B.power_role(r)=="load":loads.append(r)
   elif B.power_role(r)=="battery":batteries.append(r)
  var totals:Dictionary={"essential_requested":0,"essential_served":0,"street_requested":0,"street_served":0,"facade_requested":0,"facade_served":0,"fountain_requested":0,"fountain_served":0}
  var weather:Array=[];var bad:=0
  for hour in range(1,169):
   w.minute=hour*60
   if hour%24==1:weather.append(w.Climate.daily(w).weather)
   B.power_hourly(w)
   for battery in batteries:
    if battery.building.charge<0 or battery.building.charge>B.TYPES[B.type_of(battery)].charge_capacity:bad+=1
   for r in loads:
    var spec:Dictionary=B.TYPES[B.type_of(r)]
    var group:="essential"
    if spec.get("night_light",false):
     if not B.night_requested(w):continue
     group="facade" if spec.get("power_priority",1)>=2 else "street"
    elif spec.get("requires_water",false):
     if B.night_requested(w) or r.building.water<=0:continue
     group="fountain"
    totals[group+"_requested"]+=1
    if B.power_active(w,r):totals[group+"_served"]+=1
  var restored=S.restore_native(id,w.snapshot())
  if restored==null:bad+=1
  failed+=bad
  print("POWER_WEEK ",JSON.stringify({"region":id,"hours":168,"weather":weather,"totals":totals,"batteries":batteries.size(),"invalid":bad}))
  w=null;restored=null;await process_frame
 print("POWER_WEEK_RESULT ",JSON.stringify({"invalid":failed}))
 quit(0 if failed==0 else 1)
