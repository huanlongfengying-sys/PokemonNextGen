extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1
	print("MIGRATION_PASS " if ok else "MIGRATION_FAIL ",label)
	if not ok:failures.append(label)
	return ok
func advance(w,goal:int)->bool:
	for i in range(128):
		if S.advance_toward(w,goal,0):return true
	return false
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not ck(game.ecology!=null and game.ecology.animals.size()==296,"formal scene"):quit(1);return
	var source:=S.create_at_epoch("8,3",S.clock(game.ecology))
	if not ck(source!=null,"new region native model"):quit(1);return
	var original:Dictionary=G.capacity_report(source,"RATTATA")
	ck(original.room and original.load<original.capacity,"weighted founders leave viable capacity")
	var before_count:=source.animals.size()
	var stock:Dictionary={}
	for id in source.resources:
		var r:Dictionary=source.resources[id]
		if r.kind in ["tree","flower","seed","grass","shrub","aquatic","water"]:
			stock[id]=r.stock;r.stock=0
	var depleted:=G.capacity_report(source,"RATTATA")
	ck(depleted.capacity<original.capacity and not depleted.room and source.animals.size()==before_count,"capacity responds to resource loss without deletion")
	for id in stock:source.resources[id].stock=stock[id]
	ck(G.capacity_report(source,"RATTATA")==original,"capacity recovers with original resources")
	print("CAPACITY ",original," depleted=",depleted)
	var exit_cell:=A.boundary_entry(source,Vector2i.RIGHT,0.5)
	if not ck(exit_cell.x>=0,"physical west edge"):quit(1);return
	var uid:=source.spawn("RATTATA",exit_cell+Vector2i(4,0),"MALE",false,[],true)
	if not ck(uid!="" and A.uid_origin(uid)=="8,3","high namespace legal actor"):quit(1);return
	var actor:Dictionary=source.animals[uid];var old_cell:=source.pos(actor.cell)
	actor.hunger=80;source.staggered_ticklist_enabled=false
	for row in source.resources.values():
		if row.kind=="seed":row.stock=0
	if not ck(M.tick(source,actor) and actor.get("region_journey",{}).get("to")=="7,3","natural shortage selects old western neighbor"):quit(1);return
	for i in range(12):
		if M.ready(source,actor):break
		if not advance(source,S.clock(source)+480):quit(1);return
	if not ck(M.ready(source,actor) and source.pos(actor.cell)!=old_cell,"real native movement reaches boundary"):quit(1);return
	var goal:=S.clock(source)
	if not ck(advance(game.ecology,goal),"active shared clock"):quit(1);return
	game.region_dormant["8,3"]=S.encode(source.snapshot());game.region_clock_cache["8,3"]=goal
	if not ck(not game.region_dormant.has("7,3") and game.start_remote_transition("8,3","7,3",uid),"migration requests never-generated neighbor"):quit(1);return
	var start:=Time.get_ticks_usec();var frames:=0
	while not game.region_wild_pending.is_empty() and Time.get_ticks_usec()-start<130000000:
		game.pump_wild_transition();await process_frame;OS.delay_msec(5);frames+=1
	if not ck(game.region_remote_transfers==1 and game.region_background_failures==0 and game.region_dormant.has("7,3"),"real background discovery and transfer"):quit(1);return
	var old:Dictionary=S.decode(game.region_dormant["8,3"])
	var dest:Dictionary=S.decode(game.region_dormant["7,3"])
	ck(not old.animals.has(uid) and dest.animals.has(uid) and A.uid_origin(uid)=="8,3","one owner and unchanged identity")
	ck(A.owns_counter("7,3",int(dest.next_uid)) and int(dest.next_uid)<A.EXT_BASE,"legacy birth counter not consumed by high immigrant")
	ck(S.snapshot_clock(old)==goal and S.snapshot_clock(dest)==goal and game.region_dormant.size()==2,"discovery at shared real clock")
	var state:Dictionary=game.snapshot()
	ck(S.validate_envelope(state.regional_world,state.ecology),"full global history and identity validator")
	var forged:Dictionary=state.duplicate(true)
	var duplicate:Dictionary=old.duplicate(true);duplicate.animals[uid]=dest.animals[uid];forged.regional_world.dormant["8,3"]=S.encode(duplicate)
	ck(not S.validate_envelope(forged.regional_world,forged.ecology),"duplicate owner rejected")
	print("INFINITE_MIGRATION_RESULT checks=",checks," failures=",failures," frames=",frames," wall_ms=",(Time.get_ticks_usec()-start)/1000.0)
	root.remove_child(game);game.free();quit(0 if failures.is_empty() else 1)
