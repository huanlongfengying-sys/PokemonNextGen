extends SceneTree

const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var checks:=0
var failures:Array=[]

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("COHORT_PARTITION ","PASS " if ok else "FAIL ",label)

func _initialize()->void:call_deferred("run")

func run()->void:
	var w=S.create("8,3",720,0)
	check(w!=null,"native regional model")
	if w==null:quit(1);return
	var cave_uid:=""
	for cave in w.caves.values():
		if not cave.get("mountain_expansion_v2",false) or cave.portals.is_empty():continue
		var at:Vector2i=w.Caves.pos(cave.portals[0].surface)
		var candidate:String=w.spawn("GEODUDE",at,"MALE",false,[],true)
		if candidate!="" and w.Caves.enter(w,w.animals[candidate],cave.id,0):
			cave_uid=candidate;break
	check(cave_uid!="","native cave resident")
	if cave_uid=="":quit(1);return
	var original:Dictionary=w.snapshot()
	var ids:Array=original.animals.keys()
	ids.sort()
	var protected:Dictionary={ids[0]:true}
	var frozen:Dictionary=C.freeze(original,protected)
	check(not frozen.is_empty(),"single authority partition")
	if frozen.is_empty():quit(1);return
	check(frozen.base.animals.has(ids[0]) and not frozen.records.has(ids[0]),"known identity stays explicit")
	var population:int=frozen.records.size()+frozen.base.animals.size()
	check(population==original.animals.size(),"every identity accounted once")
	var grouped:=true
	for uid in frozen.index.members:
		var key:String=frozen.index.members[uid]
		var group:Dictionary=frozen.index.groups.get(key,{})
		if group.is_empty() or not str(group.get("habitat","")).begins_with("surface:") and not str(group.get("habitat","")).begins_with("cave:"):
			grouped=false;break
	check(grouped,"domain and habitat keys retained")
	var cave_group:String=str(frozen.index.members.get(cave_uid,""))
	check(cave_group!="" and str(frozen.index.groups[cave_group].habitat).begins_with("cave:"),"cave ownership is separate from surface")
	var restored:Dictionary=C.thaw(frozen)
	check(not restored.is_empty() and JSON.stringify(restored)==JSON.stringify(original),"lossless ordered roundtrip")
	var damaged:Dictionary=frozen.duplicate(true)
	if not damaged.index.groups.is_empty():
		var key:Variant=damaged.index.groups.keys()[0]
		damaged.index.groups[key].count+=1
	check(C.thaw(damaged).is_empty(),"tampered aggregate rejected")
	var reload:Variant=JSON.parse_string(JSON.stringify(frozen))
	check(reload is Dictionary and not C.thaw(reload).is_empty(),"JSON reload roundtrip")
	print("COHORT_PARTITION_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"population":population,"groups":frozen.index.groups.size()}))
	quit(0 if failures.is_empty() else 1)
