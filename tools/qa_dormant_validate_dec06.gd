extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var candidates:=Save.new(Save.FORMAL_PATH).candidates()
 if candidates.is_empty():print("NO_FORMAL_SAVE");quit(1);return
 var state:Dictionary=candidates[0].state
 var meta:Dictionary=state.regional_world
 var a:Dictionary={};var b:Dictionary={}
 var t:=Time.get_ticks_usec()
 if not S.validate_envelope(meta,state.ecology,a,true):print("FULL_VALIDATION_FAIL");quit(1);return
 var old:=Time.get_ticks_usec()-t
 t=Time.get_ticks_usec()
 if not S.validate_envelope(meta,state.ecology,b,false):print("LIGHT_VALIDATION_FAIL");quit(1);return
 var new:=Time.get_ticks_usec()-t
 if a.indexes!=b.indexes or a.model.snapshot()!=b.model.snapshot():print("VALIDATION_DIFF");quit(1);return
 var known:=S.known_ids(state.ecology,meta.dormant)
 var corrupt_id:String=meta.dormant.keys()[0]
 var src:Dictionary=S.decode(meta.dormant[corrupt_id])
 var raw:Dictionary=src.duplicate(true);var resource:String=raw.resources.keys()[0]
 raw.resources[resource].stock=-1
 if S.validate_native(corrupt_id,raw,known) or S.restore_native(corrupt_id,raw,known)!=null:print("CORRUPT_RESOURCE_ACCEPTED");quit(1);return
 raw=src.duplicate(true);raw.next_uid=0
 if S.validate_native(corrupt_id,raw,known) or S.restore_native(corrupt_id,raw,known)!=null:print("CORRUPT_UID_ACCEPTED");quit(1);return
 raw=src.duplicate(true);raw.totals.water_growth=int(raw.totals.get("water_growth",0))+1
 if S.validate_native(corrupt_id,raw,known) or S.restore_native(corrupt_id,raw,known)!=null:print("CORRUPT_WATER_ACCEPTED");quit(1);return
 var c:=S.model(corrupt_id);var d:=S.model(corrupt_id)
 if not c.individual.load_family(true) or not d.individual.load_family(true):quit(1);return
 var first:String=c.individual.catalog.tables.species.keys()[0]
 var prev:Dictionary=d.individual.catalog.tables.species[first].duplicate(true)
 c.individual.catalog.tables.species[first]["qa_mutation"]=true
 if d.individual.catalog.tables.species[first]!=prev:print("CATALOG_ALIAS");quit(1);return
 print("DORMANT_VALIDATION_EXACT revision=",candidates[0].revision," regions=",meta.dormant.size()+1," old_ms=",old/1000.0," new_ms=",new/1000.0," corruption_rejected=3 catalog_isolated=true")
 quit(0)
