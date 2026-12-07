extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var c:=Save.new(Save.FORMAL_PATH).candidates()
 if c.is_empty():quit(1);return
 var value:Dictionary=c[0].state;var meta:Dictionary=value.regional_world
 print("MEMORY_INFO ",JSON.stringify(OS.get_memory_info()))
 var a:Dictionary={};var b:Dictionary={}
 var t:=Time.get_ticks_usec()
 if not S.validate_envelope(meta,value.ecology,a,false,0):print("OLD_FAIL");quit(1);return
 var old:=Time.get_ticks_usec()-t
 var snap:Dictionary=a.model.snapshot();var indexes:Dictionary=a.indexes
 a.clear()
 t=Time.get_ticks_usec()
 if not S.validate_envelope(meta,value.ecology,b,false,1):print("STREAM_FAIL");quit(1);return
 var elapsed:=Time.get_ticks_usec()-t
 if b.model.snapshot()!=snap or b.indexes!=indexes:print("STREAM_DIFF");quit(1);return
 b.clear()
 print("STREAM_EXACT regions=",meta.dormant.size()+1," old_ms=",old/1000.0," stream_ms=",elapsed/1000.0)
 # Compare the original and compact global identity proof; preserve
 # duplicate ownership, allocator and historical identity rejection.
 var states:Dictionary={meta.active:value.ecology};var compact:Dictionary={meta.active:S.compact_directory_state(value.ecology)}
 for id in meta.dormant:
  var raw:Dictionary=S.decode(meta.dormant[id])
  states[id]=raw;compact[id]=S.compact_directory_state(raw)
 var original:=S.identity_directory(states)
 if not original.get("ok",false) or original!=S.identity_directory(compact):print("DIRECTORY_DIFF");quit(1);return
 var target:String=meta.dormant.keys()[0]
 var actor_id:String=states[meta.active].animals.keys()[0]
 states[target].animals[actor_id]=states[meta.active].animals[actor_id]
 compact[target].animals[actor_id]=compact[meta.active].animals[actor_id]
 if S.identity_directory(states).get("ok",false) or S.identity_directory(compact).get("ok",false):print("DUPLICATE_ACCEPTED");quit(1);return
 states[target].animals.erase(actor_id);compact[target].animals.erase(actor_id)
 states[target].totals.residue_migrated_in=int(states[target].totals.get("residue_migrated_in",0))+1
 compact[target].totals.residue_migrated_in=int(compact[target].totals.get("residue_migrated_in",0))+1
 if S.identity_directory(states).get("ok",false) or S.identity_directory(compact).get("ok",false):print("RESIDUE_ACCEPTED");quit(1);return
 print("STREAM_DIRECTORY_EXACT duplicate_and_residue_rejected=true")
 quit(0)
