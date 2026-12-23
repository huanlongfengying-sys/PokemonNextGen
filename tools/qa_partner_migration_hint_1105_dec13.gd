extends "res://runtime/ecology/ecology_region_worker_main.gd"
func run()->void:
 var count:=0;var fixed_count:=0;var restored:=0;var failed:=0
 for name in ["partner_natural_battle_1034_dec13.json","partner_natural_battle_1039_dec13.json","partner_natural_field_1046_dec13.json"]:
  var d:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/"+name)).state
  var r:Dictionary=d.regional_world;var states:Dictionary={r.active:d.ecology}
  for id in r.dormant:states[id]=S.decode(r.dormant[id])
  var dir:=S.identity_directory(states)
  if not dir.get("ok",false):print("DIRECTORY_FAIL ",name);failed+=1;continue
  for id in r.dormant:
   var snap:Dictionary=states[id]
   var candidates:Array=[]
   for uid in snap.animals:
    var a:Dictionary=snap.animals[uid];var j:Dictionary=a.get("region_journey",{})
    if not j.is_empty() and a.cell==j.goal and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air"):candidates.append(uid)
   if candidates.is_empty():continue
   var w:=S.restore_native(id,snap,dir.known)
   if w==null:print("NATIVE_FAIL ",name," ",id);failed+=1;continue
   restored+=1
   for uid in candidates:
    count+=1
    if Transfer.M.ready(w,w.animals[uid]):continue
    var dest:String=w.animals[uid].region_journey.to
    var p:String=r.dormant[id]
    var job:Dictionary={"from":id,"id":dest,"uid":uid,"goal":S.clock(w),"epoch":r.epoch,"source_prior":p,"prior":r.dormant.get(dest,""),"known":dir.known}
    var result:=execute_transfer(job)
    var ok:bool=result.get("ok",false) and result.get("reason","")=="departure_not_ready" and result.source.snapshot==p and result.source.departure.get("uid","")!=uid
    print("HISTORICAL_STALE ",name," ",id," ",uid," ",ok," next=",result.get("source",{}).get("departure",{}))
    if ok:fixed_count+=1
    else:failed+=1
   w=null
 print("MIGRATION_HINT_RESULT ",JSON.stringify({"candidates":count,"restored":restored,"fixed":fixed_count,"failed":failed}))
 quit(0 if fixed_count>0 and failed==0 else 1)
