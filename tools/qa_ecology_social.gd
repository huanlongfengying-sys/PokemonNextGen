extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Social=preload("res://runtime/ecology/caterpie_social.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var w:=Model.new(); w.setup()
	var a:Dictionary=w.animals["wild:caterpie:000001"]; var b:Dictionary=w.animals["wild:caterpie:000002"]
	for id in w.animals:
		var v:Dictionary=w.animals[id]; v.activity="rest"; v.entertainment=100; v.social=100
	for v in [a,b]: v.entertainment=30; v.social=35
	a.cell=[10,15]; b.cell=[13,15]
	# Ensure controlled cells are clear, without changing terrain or simulating contact.
	check(w.walkable(w.pos(a.cell)) and w.walkable(w.pos(b.cell)),"fixture uses clear terrain")
	Social.tick(w)
	check(a.play_partner==b.uid and b.play_partner==a.uid,"mutual invitation persists")
	check(a.entertainment==30 and b.entertainment==30 and w.totals.play_minutes==0,"travel provides no fake entertainment")
	for i in range(8):
		for v in [a,b]: v.activity="rest"
		Social.tick(w)
		if w.totals.play_sessions>0: break
	check(w.totals.play_sessions==1 and w.totals.play_minutes==20 and w.distance(w.pos(a.cell),w.pos(b.cell))==1,"four actual contact ticks complete a session")
	check(a.relationships[b.uid].affinity==5 and b.relationships[a.uid].affinity==5 and a.relationships[b.uid].contact_minutes==20 and b.relationships[a.uid].trust==2 and a.entertainment==58 and b.entertainment==58 and not a.memories.is_empty() and not b.memories.is_empty(),"both actors gain leisure and reciprocal persistent contact memory")
	check(a.energy<90 and b.energy<90,"play costs physical energy")
	for v in [a,b]: v.activity="rest"; v.entertainment=30
	Social.tick(w); var before:int=w.totals.play_minutes
	a.activity="drink"; b.activity="rest"; Social.tick(w)
	check(a.play_partner=="" and b.play_partner=="" and w.totals.play_minutes==before,"urgent need interrupts without extra social credit")
	var pupa:Dictionary=w.animals["wild:caterpie:000006"]
	var old:float=pupa.entertainment; Social.decay(pupa)
	check(not Social.mobile(pupa) and pupa.entertainment==old,"pupae do not play or accumulate leisure deficit")
	var legacy:=w.snapshot(); legacy.schema=1
	var old_keys:Array=["uid","level","gender","personal_id","cell","direction","hunger","thirst","energy","health","age","stage_age","leaf_eaten","nectar_eaten","reserve","activity","target","attached","alive","parents","last_breed","last_flower","pollination_pollen"]
	for id in legacy.animals.keys():
		var v:Dictionary=legacy.animals[id]; var original:Dictionary={"species":v.species_id,"egg":v.is_egg}
		for k in old_keys:
			# Schema 1 had percentage health, schema 4 has canonical HP.
			original[k]=w.Vitals.percent(v) if k=="health" else v[k]
		legacy.animals[id]=original
	legacy.totals.erase("play_minutes"); legacy.totals.erase("play_sessions")
	var restored:=Model.new()
	check(restored.restore(legacy) and restored.animals.size()==w.animals.size() and restored.animals[a.uid].entertainment==75,"old trial save migration retains population")
	print("SOCIAL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
