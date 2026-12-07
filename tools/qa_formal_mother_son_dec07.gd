extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const P=preload("res://runtime/ecology/ecology_population_limit.gd")
var fails:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
 checks+=1
 if not ok:fails+=1
 print("PASS " if ok else "FAIL ",msg)
func audit(w)->Dictionary:
 var groups:Dictionary={}
 for a in w.animals.values():
  if not P.wild(a):continue
  var k:=P.family(w,a)
  if not groups.has(k):groups[k]=[]
  groups[k].append(a)
 var paired:=0;var linked:=0;var exceptions:=0;var singles:=0;var bad:=0
 for k in groups:
  var rows:Array=groups[k]
  if rows.size()>2:bad+=1;continue
  if rows.size()==1:singles+=1;continue
  var f:Array=rows.filter(func(a):return a.gender=="FEMALE")
  var m:Array=rows.filter(func(a):return a.gender=="MALE")
  if f.size()==1 and m.size()==1:
   paired+=1
   if f[0].uid in m[0].parents or P.guardian_pair(f[0],m[0]):
    linked+=1
    if not w.Courtship.related(f[0],m[0]) or not w.Competition.allies(w,f[0],m[0]) or w.Realtime.Program.mentor_rank(w,m[0],f[0])!=2:bad+=1
   else:bad+=1
  else:exceptions+=1
 return {"families":groups.size(),"paired":paired,"linked":linked,"exceptions":exceptions,"singles":singles,"bad":bad}
func run()->void:
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
 var w=game.ecology
 var result:=audit(w)
 print("FRESH_PAIR ",result," pop=",w.animals.size())
 check(result.bad==0 and result.singles==0 and result.paired>0 and result.linked==result.paired,"fresh complete households with no incest and kin-aware teaching")
 check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"fresh exact founder roster")
 var original:Dictionary=game.snapshot()
 check(game.apply_snapshot(original) and game.snapshot()==original,"fresh pair save reload is unchanged")
 var candidates:=Store.new(Store.FORMAL_PATH).candidates()
 if not candidates.is_empty():
  var state:Dictionary=candidates[0].state
  var meta:Dictionary=state.regional_world
  var old:Dictionary={meta.active:state.ecology}
  for id in meta.dormant:old[id]=S.decode(meta.dormant[id])
  var migration:=S.pair_population(state)
  check(migration.ok,"existing saved regional envelope migration in memory")
  if migration.ok:
   var next:Dictionary=migration.state
   var next_meta:Dictionary=next.regional_world
   var known:=S.known_ids(next.ecology,next_meta.dormant)
   var count:=0;var restored:=0;var retained:=0;var archive:=0;var bad:=0;var singles:=0
   for id in old:
    var raw:Dictionary=next.ecology if id==next_meta.active else S.decode(next_meta.dormant[id])
    var model:=S.restore_native(id,raw,known)
    if model==null:bad+=1;continue
    var row:=audit(model)
    print("SAVED_PAIR ",id," ",row," pop=",model.animals.size()," archive=",model.population_retired.size())
    bad+=int(row.bad);singles+=int(row.singles)
    for source in [old[id].animals,old[id].get("population_retired",{})]:
     for uid in source:
      var a:Dictionary=model.animals.get(uid,model.population_retired.get(uid,{}))
      if a.is_empty():bad+=1;continue
      for field in ["uid","personal_id","species_id","level","age","gender","iv","ev","parents","skill_research","skill_library"]:
       if source[uid].get(field)!=a.get(field):bad+=1;print("IDENTITY_FIELD_FAIL ",id," ",uid," ",field)
      retained+=1
    count+=model.animals.size();archive+=model.population_retired.size();restored+=1
   check(bad==0 and singles==0,"every existing UID and pedigree preserved and all household shapes valid")
   check(S.validate_envelope(next_meta,next.ecology),"migrated all-region envelope valid")
   var again:=S.pair_population(next)
   check(again.ok and again.state==next,"migration idempotent, no duplicate creation")
   check(game.apply_snapshot(state),"actual formal save loader automatically applies migration")
   print("SAVED_PAIR_TOTAL regions=",restored," population=",count," archive=",archive," old_identity_retained=",retained," bad=",bad," singles=",singles)
 else:print("NO_EXISTING_SAVE")
 print("PAIR_QA ",checks-fails,"/",checks)
 root.remove_child(game);game.free();quit(0 if fails==0 else 1)
