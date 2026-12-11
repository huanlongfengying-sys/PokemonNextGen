extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const WATCH=["wild:caterpie:000234","wild:caterpie:000137","wild:caterpie:000066","wild:caterpie:000217","wild:caterpie:000098"]
var w:Variant
var ends:Dictionary={}
var counts:Dictionary={}
func _initialize()->void:call_deferred("run")
func event(e:Dictionary)->void:
	var k:String=e.kind
	if k in ["hunt_started","hunt_contact_started","hunt_ended","hunt_kill","meat_eaten","forage_search_started","aquatic_grazed","death"]:
		counts[k]=int(counts.get(k,0))+1
	if k=="hunt_ended":
		var reason:String=e.data.get("reason","unknown");ends[reason]=int(ends.get(reason,0))+1
		var a:Dictionary=w.animals.get(e.uid,{})
		print("HUNT_TRACE ",JSON.stringify({"species":a.get("species_id"),"uid":e.uid,"minute":e.minute,"reason":reason,"hunger":a.get("hunger"),"energy":a.get("energy"),"hp":a.get("hp")}))
func sample()->void:
	for uid in WATCH:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty():continue
		print("ACTOR_TRACE ",JSON.stringify({"minute":w.minute,"uid":uid,"species":a.species_id,"cell":a.cell,"hunger":a.hunger,"hp":a.hp,"energy":a.energy,"activity":a.activity,"search":a.get("forage_search",{}).get("goal",[]),"hunt":a.get("bird_hunt",{}),"target":a.target,"retry":a.get("bird_hunt_retry",0)}))
func run()->void:
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty() or rows[0].revision!=918:print("TRACE expected revision 918");quit(2);return
	var s:Dictionary=rows[0].state
	w=S.restore_native(s.regional_world.active,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
	if w==null:quit(2);return
	w.ecology_receipt.connect(event)
	var end:int=w.minute+75;var last:int=w.minute
	sample()
	while w.minute<end:
		var n:int=mini(240,w.realtime_clock_steps()-w.rt_subtick)
		w.advance_realtime(maxf(w.Motor.DT,float(n)*w.Motor.DT-w.rt_fraction),0,n)
		if w.minute>last and not w.biology_pending():
			last=w.minute
			if last%15==0:sample()
			await process_frame
	print("TRACE_RESULT ",JSON.stringify({"minute":w.minute,"ends":ends,"counts":counts}))
	quit(0)
