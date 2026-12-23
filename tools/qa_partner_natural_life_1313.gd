extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
func _initialize():call_deferred("run")
func sample(s:Dictionary)->Dictionary:
 var out:Dictionary={"live":0,"eggs":0,"born_variant":0,"escape":0,"recovery":0,"upset":0,"acclaim":0,"hunts":0}
 for a in s.animals.values():
  if not a.alive:continue
  out.live+=1;out.eggs+=int(a.is_egg)
  out.born_variant+=int(not a.get("birth_acclimation",{}).is_empty())
  out.escape+=Traits.lived(a,"escape");out.recovery+=Traits.lived(a,"resolve");out.upset+=Traits.lived(a,"upset");out.acclaim+=int(Traits.acclaim(a)!="")
 for e in s.events:
  if e.kind=="remote_cohort_hunt":out.hunts+=1
 return out
func option(name:String,fallback:String="")->String:
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with(name+"="):return arg.trim_prefix(name+"=")
 return fallback
func run():
 var mode:=option("--case","1313")
 var paths:Dictionary={"1248":"partner_regional_bounded_1131_dec13.json","1250":"partner_natural_life_branches_1248.json","1302":"partner_natural_life_branches_1250.json","1313":"partner_natural_life_branches_1302.json"}
 var minutes:Dictionary={"1248":60,"1250":360,"1302":720,"1313":1440}
 if not paths.has(mode):quit(2);return
 var source:String=option("--input","res://qa_reports/"+paths[mode])
 var duration:=option("--minutes",str(minutes[mode])).to_int()
 var output:=option("--output")
 if duration<=0 or duration%5!=0 or (output!="" and (not output.begins_with("res://qa_reports/") or output.contains("..") or not output.ends_with(".json") or FileAccess.file_exists(output))):quit(2);return
 if not FileAccess.file_exists(source):print("MISSING_INPUT ",source);quit(2);return
 var cp:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_regional_bounded_1131_dec13.json"))
 var directory:=S.identity_directory(cp.states)
 if not directory.get("ok",false):print("BAD_BASE");quit(2);return
 var doc:Variant=cp if source=="res://qa_reports/partner_regional_bounded_1131_dec13.json" else JSON.parse_string(FileAccess.get_file_as_string(source))
 if not doc is Dictionary:quit(2);return
 var selected:Dictionary={}
 if mode=="1248":
  if not doc.get("states") is Dictionary:quit(2);return
  for id in ["3,9","2,10","3,4","5,6"]:
   if not doc.states.has(id):quit(2);return
   selected[id]=doc.states[id]
 else:
  if not doc.get("branches") is Dictionary:quit(2);return
  selected=doc.branches.duplicate()
 var region:=option("--region")
 if region!="":
  if not selected.has(region):quit(2);return
  selected={region:selected[region]}
 cp.clear();var count:=0;var out:Dictionary={};var total:Dictionary={}
 for id in selected:
  var s:Dictionary=selected[id];var before:=sample(s);var w:=S.restore_native(id,s,directory.known)
  if w==null:print("BASE_RESTORE_FAILED ",id);quit(2);return
  S.configure_remote_habitat(w)
  var goal:=S.clock(w)+480*int(duration/5);var start:=Time.get_ticks_msec()
  while not S.advance_remote_toward(w,goal,0,2):pass
  var next:=w.snapshot();var after:=sample(next)
  var ok:=S.restore_native(id,next,directory.known)!=null
  print("NATURAL_LIFE ",id," ",before," -> ",after," restore=",ok," ms=",Time.get_ticks_msec()-start)
  if not ok:quit(1);return
  for k in after:total[k]=int(total.get(k,0))+int(after[k])-int(before[k])
  out[id]=next;count+=1;w=null
  await process_frame
 if output!="":
  var f:=FileAccess.open(output,FileAccess.WRITE)
  if f==null:quit(2);return
  f.store_string(JSON.stringify({"source":source.get_file(),"branches":out,"elapsed":duration,"delta":total}));f.close()
 print("NATURAL_LIFE_TOTAL ",count," ",total)
 quit(0)


