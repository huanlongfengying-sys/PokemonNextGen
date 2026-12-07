extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var wars:Dictionary={}
var counts:Dictionary={}
var max_tribes:=0
var max_members:=0
var max_rivals:=0
var invalid:=0
var start_minute:=0
var start_ms:=0
var model_id:="3,3"
var budget:=90
var days:=7
func _initialize()->void:call_deferred("run")
func capture(e:Dictionary)->void:
	var k:String=e.kind
	if k.begins_with("tribe_") or k.begins_with("competition_") or k=="group_conflict_started":counts[k]=int(counts.get(k,0))+1
	var d:Dictionary=e.data
	if k in ["tribe_formed","tribe_leader_elected"] or k.begins_with("tribe_mission_") and d.get("kind")=="border_watch":print("NATURAL_SOCIAL ",JSON.stringify(e))
	if k=="tribe_conflict_intent":
		wars[d.session]={"intent":e.duplicate(true),"started":false,"paid":0,"hits":0,"damage":0,"friendly":0,"ended":false,"yielded":0}
		print("NATURAL_INTENT ",JSON.stringify(e))
	if k=="competition_yielded":
		for s in wars:
			if e.uid in wars[s].intent.data.sides[0]+wars[s].intent.data.sides[1]:wars[s].yielded+=1
	var id:String=d.get("session","")
	if not wars.has(id):return
	var row:Dictionary=wars[id]
	if k=="group_conflict_started":row.started=true
	if k=="rt_move_released":row.paid+=1
	if k=="hit":
		row.hits+=1;row.damage+=int(d.amount)
		var sides:Array=row.intent.data.sides
		if not ((e.uid in sides[0] and d.attacker in sides[1]) or (e.uid in sides[1] and d.attacker in sides[0])):row.friendly+=1
	if k=="tribe_conflict_ended":
		row.ended=true;row.result=e.duplicate(true)
		print("NATURAL_WAR_END ",JSON.stringify(row))
func inspect(w)->void:
	max_tribes=maxi(max_tribes,w.tribes.size())
	var candidates:Array=[]
	for g in w.tribes.values():
		max_members=maxi(max_members,g.members.size())
		if g.members.size()>=2:candidates.append(g)
	max_rivals=maxi(max_rivals,candidates.size())
	if not w.Tribes.valid(w.tribes,w.animals,w.minute,w.next_tribe,Vector2i(w.map_width,w.map_height)):invalid+=1
func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="):budget=clampi(int(arg.substr(8)),1,36000)
		if arg.begins_with("region="):model_id=arg.substr(7)
		if arg.begins_with("days="):days=clampi(int(arg.substr(5)),1,90)
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	# Read-only continuation of the player's actual existing ecology.
	# Apply the exact production household migration in memory only.
	var Store=load("res://runtime/realtime_save.gd")
	var candidates:Array=Store.new(Store.FORMAL_PATH).candidates()
	if candidates.is_empty():print("NO_VERIFIED_JOURNAL");quit(2);return
	var saved:Dictionary=candidates[0].state
	var meta:Dictionary=saved.regional_world
	model_id=meta.active
	var known:Dictionary=S.known_ids(saved.ecology,meta.dormant)
	var w=S.restore_native(model_id,saved.ecology,known)
	if w!=null and not w.totals.get("population_density_full",false) and int(w.totals.get("population_pair_version",0))<w.PopulationLimit.PAIR_VERSION:
		var migration:Dictionary=w.PopulationLimit.pair_migration(w)
		if not migration.ok:print("HOUSEHOLD_MIGRATION_FAILED ",migration);quit(2);return
	print("REAL_SAVED_HISTORY ",candidates[0].revision," ",model_id," minute=",w.minute if w!=null else -1)
	if w==null:print("NATURAL_SETUP_FAILED");quit(2);return
	var initial:int=w.animals.size()
	start_minute=w.minute;start_ms=Time.get_ticks_msec()
	w.ecology_receipt.connect(capture)
	print("NATURAL_START ",JSON.stringify({"region":model_id,"population":initial,"tribes":w.tribes.size(),"minute":w.minute,"family_limit":w.PopulationLimit.FAMILY_LIMIT,"limits":w.work_limits_enabled(),"full_density":w.totals.get("population_density_full",false),"fixed_steps_per_bio":w.realtime_clock_steps()}))
	var report:int=w.minute+60
	var elapsed_report:=start_ms+15000
	while w.minute-start_minute<days*1440 and Time.get_ticks_msec()-start_ms<budget*1000:
		# Use the exact production fixed-step and biology pipeline; no direct
		# tick jumps, no spawn/relationship/resource/target mutations.
		w.advance_realtime(maxf(w.Motor.DT,4.0-w.rt_fraction),0,240)
		if w.minute>=report:
			inspect(w);report+=60
		if Time.get_ticks_msec()>=elapsed_report:
			print("NATURAL_PROGRESS ",JSON.stringify({"minute":w.minute-start_minute,"population":w.animals.size(),"tribes":w.tribes.size(),"max_tribes":max_tribes,"warnings":counts.get("competition_warning",0),"wars":wars.size(),"counts":counts}))
			elapsed_report+=15000
		if wars.values().any(func(x):return x.ended and x.started and x.paid>0 and x.hits>0 and x.friendly==0):break
	inspect(w)
	var snap:Dictionary=w.snapshot()
	var clone=S.restore_native(model_id,JSON.parse_string(JSON.stringify(snap)),known)
	var exact:=false
	if clone!=null:
		# Compare one equal logical step; presentation time debt is not saved.
		w.advance_realtime(w.Motor.DT,0,1);clone.advance_realtime(w.Motor.DT,0,1)
		exact=S.clock(w)==S.clock(clone) and JSON.stringify(w.snapshot(),"",true)==JSON.stringify(clone.snapshot(),"",true)
		print("REPLAY_FIXED_CLOCK ",S.clock(clone)," ",S.clock(w)," original_debt=",w.rt_fraction)
	for g in w.tribes.values():
		print("NATURAL_GROUP ",JSON.stringify({"id":g.id,"family":g.family,"home":w.xy(w.Tribes.border_home(w,g)) if g.leader!="" else [],"members":g.members,"mission":g.get("mission",{})}))
	var completed:int=0
	for row in wars.values():
		if row.ended and row.started and row.paid>0 and row.hits>0 and row.friendly==0:completed+=1
	print("NATURAL_WAR_QA ",JSON.stringify({"region":model_id,"minutes":int(snap.minute)-start_minute,"initial":initial,"population":w.animals.size(),"max_tribes":max_tribes,"max_members":max_members,"max_groups_of_two":max_rivals,"counts":counts,"wars":wars,"completed":completed,"invalid":invalid,"restore":clone!=null,"exact":exact,"wall_ms":Time.get_ticks_msec()-start_ms}))
	root.remove_child(game);game.free()
	quit(0 if completed>0 and invalid==0 and clone!=null and exact else 1)
