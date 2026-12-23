extends "res://tools/qa_cave_tera_loop_dec14.gd"
## NEW focused acceptance: full native stack rejection and recovery, actual
## cave exit/re-entry and original regional transfer preserving Tera resources.
## Does not rerun the historical 35/35 Tera suite or touch user save files.
const Regions=preload("res://runtime/ecology/ecology_kanto_region_session.gd")

func spend_slot(w,id:String,amount:int)->bool:
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null or not bag.remove(id,amount):return false
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	return true

func fill_stack(w,id:String)->bool:
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null:return false
	var remaining:int=bag.capacity(id)-bag.quantity(id)
	if remaining<0 or remaining>0 and not bag.add(id,remaining):return false
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	return bag.quantity(id)==bag.capacity(id)

func original_cave(w)->Dictionary:
	for c in w.caves.values():
		if X.mode(c)=="tera" and not X.destinations(c).is_empty() and not X.short_branch(c,X.destinations(c)).is_empty():return c
	return {}

func go_to_edge(g,direction:int)->bool:
	var delta:Vector2i=g.STEPS[direction]
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var extent:int=w.map_height if delta.x!=0 else w.map_width
	var offset:int=extent/2
	# The live avatar occupies a multi-cell collision volume: atlas boundary
	# helpers can return a different cell from the native body-specific edge.
	# Only a genuinely walkable original edge is allowed by the motor.
	for radius in range(extent/2):
		for sign_ in ([1] if radius==0 else [-1,1]):
			var v:int=offset+int(sign_)*radius
			if v<5 or v>=extent-5:continue
			var edge:Vector2i=w.RegionalMigration.edge_cell(w,a,delta,v)
			var one_inside:Vector2i=edge-delta
			if not w.inside(edge) or not w.inside(one_inside) or not w.Entities.surface_passable(w,a,edge) or not w.Entities.surface_passable(w,a,one_inside):continue
			if not w.SpatialMotion.landing_clear(w,a,edge) or not w.SpatialMotion.landing_clear(w,a,one_inside):continue
			if not stand(g,one_inside):continue
			if finish_step(g,direction) and g.cell==edge:return true
	print("REGION_TERA_EDGE_DIAG no_native_walkable_boundary ",JSON.stringify({"region":g.region_active,"width":w.map_width,"height":w.map_height,"direction":direction}))
	return false

func cross(g,direction:int)->bool:
	if not go_to_edge(g,direction):return false
	var old_id:String=g.region_active
	if not g.request_step(direction,false):
		print("REGION_TERA_CROSS_DIAG cross_rejected ",JSON.stringify({"direction":direction,"active":old_id,"at":g.ecology.xy(g.cell),"actor":g.native_avatar.body(g).get("cell",[]),"quiet":g.ecology.Trainer.quiet(g.ecology,g.native_avatar.body(g)),"busy":g.busy,"biology":g.ecology.biology_pending(),"pending":g.region_pending}));return false
	for tick in range(1800):
		if g.region_pending.is_empty():break
		g.pump_region_travel()
		await process_frame
	if g.region_active==old_id:print("REGION_TERA_CROSS_DIAG unresolved ",JSON.stringify({"original":old_id,"active":g.region_active,"pending":g.region_pending,"notice":g.ecology_view.interaction_notice}))
	return g.region_pending.is_empty() and g.region_active!=old_id

func quit_scene(g)->void:
	print("TERA_CAPACITY_REGION_NEW ",count-failed,"/",count)
	root.remove_child(g);g.free();result()

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	g.region_async_enabled=false;g.region_travel_worker_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var hero:Dictionary=g.native_avatar.body(g)
	var c:Dictionary=original_cave(w)
	check(not hero.is_empty() and not c.is_empty(),"one actual production human and original Tera cave, player autosave OFF")
	if hero.is_empty() or c.is_empty():quit_scene(g);return
	var start:Dictionary=g.snapshot()
	var cave_id:String=c.id
	var anchor:String=g.region_active
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"real native cave entrance, original world actor and portal")
	var goals:Array=c.expedition.goals.duplicate(true)
	var first:Vector2i=w.pos(goals[0])
	check(physical_step_to(w,hero,c,first),"native cave locomotion reaches first actual unclaimed Tera crystal")
	if w.pos(hero.underground.cell)!=first:quit_scene(g);return
	var item:String=trace_item(w,c,first)
	check(w.Trainer.bag(w,w.Trainer.PLAYER).can_add(item,1),"original imported element-shard stack initially has genuine capacity")
	check(fill_stack(w,item),"use actual bag.add to reach canonical per-item stack_limit, not a fake full flag")
	var prior:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	var energy_before:float=hero.energy
	var issued_before:int=w.animals.size()
	var events_before:int=w.recent_events("cave_tera_trace_sample").size()
	var denied:String=X.visit(w,hero)
	check(denied.contains("背包已满") and c.expedition.stage==0 and c.expedition.branch=="","real full stack blocks sample without advancing original stage or falsely choosing direct route")
	check(w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==prior and hero.energy==energy_before and w.animals.size()==issued_before and w.recent_events("cave_tera_trace_sample").size()==events_before,"full-stack rejection changes no bag, stamina, UID or paid source event")
	check(X.valid(c) and g.apply_snapshot(g.snapshot()),"original formal journal accepts unclaimed full-bag stage without corruption")
	w=g.ecology;hero=g.native_avatar.body(g);c=w.caves[cave_id]
	check(c.expedition.stage==0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==w.Trainer.bag(w,w.Trainer.PLAYER).capacity(item),"native reload preserves full stack and still-unclaimed crystal")
	check(spend_slot(w,item,1),"existing original bag.remove frees exactly one real item slot")
	var admitted:String=X.visit(w,hero)
	check(admitted.contains("实地太晶地质采样") and c.expedition.stage==1 and c.expedition.branch=="direct" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==w.Trainer.bag(w,w.Trainer.PLAYER).capacity(item),"retried true player interaction receives exactly one paid shard without duplicating source")
	check(w.recent_events("cave_tera_trace_sample").size()==events_before+1 and X.valid(c),"native sample receipt and save-validity update once after full-bag recovery")
	# Physically retreat and re-enter the same cave with the original player.
	check(physical_step_to(w,hero,c,w.pos(c.portals[0].inside)),"native return route reaches the real cave portal, not a forced actor cell")
	g.native_avatar.sync_view(g)
	check(g.mountain_portal() and not hero.has("underground"),"actual original player exits Tera cave back to surface")
	var battle:String=w.duel_of(hero.uid)
	if battle!="":
		check(w.duels.has(battle) and c.expedition.guardian in w.duels[battle].ids,"surface cave guardian still uses genuine original hostile battle gate on exit")
		w.Combat.finish(w,battle,"interrupted")
		if w.biology_pending():w.advance_biology()
		g.native_avatar.sync_view(g)
	check(w.duel_of(hero.uid)=="" and not hero.has("underground"),"interrupted original surface battle leaves player safe for legal reentry")
	var mouth:Vector2i=w.pos(c.portals[0].surface)
	if g.cell!=mouth:check(stand(g,mouth),"isolation aligns native avatar to original portal after battle, no UID migration")
	check(g.mountain_portal() and hero.get("underground",{}).get("cave","")==cave_id,"same original cave reentry retains its physical route and original UID")
	check(c.expedition.stage==1 and X.tera_trace_sample(w,hero,c,0)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==w.Trainer.bag(w,w.Trainer.PLAYER).capacity(item),"reentry cannot pay the previously collected sample again")
	check(physical_step_to(w,hero,c,w.pos(c.portals[0].inside)),"player truly walks back to cave exit before regional departure")
	g.native_avatar.sync_view(g)
	check(g.mountain_portal() and not hero.has("underground"),"native second cave exit preserves unclaimed deeper crystal and player team")
	var second_battle:String=w.duel_of(hero.uid)
	if second_battle!="":
		w.Combat.finish(w,second_battle,"interrupted")
		if w.biology_pending():w.advance_biology()
		g.native_avatar.sync_view(g)
	var after_first:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	var resource_mark:Dictionary={"stage":int(c.expedition.stage),"rewarded":c.expedition.rewarded,"guardian":c.expedition.guardian,"mineral_generated":int(c.get("mineral_generated",0)),"mineral_consumed":int(c.get("mineral_consumed",0)),"water":int(c.get("seep_stock",0))}
	check(await cross(g,6),"native region boundary request moves player from original cave region into adjacent region")
	if g.region_active==anchor:quit_scene(g);return
	var migrated:Dictionary=g.ecology.trainers[g.ecology.Trainer.PLAYER].bag
	check(migrated==after_first and g.region_dormant.has(anchor),"canonical player bag migrates once; original cave region becomes dormant rather than duplicated")
	var dormant:Dictionary=Regions.decode(g.region_dormant[anchor])
	var old_c:Dictionary=dormant.get("caves",{}).get(cave_id,{})
	check(not old_c.is_empty() and int(old_c.expedition.stage)==int(resource_mark.stage) and old_c.expedition.guardian==resource_mark.guardian and int(old_c.get("mineral_generated",0))==resource_mark.mineral_generated and int(old_c.get("mineral_consumed",0))==resource_mark.mineral_consumed,"inactive source retains original cave UID and finite minerals, not rerolled on region departure")
	check(await cross(g,4),"native boundary return physically reactivates originally visited region")
	if g.region_active!=anchor:quit_scene(g);return
	w=g.ecology;hero=g.native_avatar.body(g);c=w.caves[cave_id]
	check(w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==after_first and int(c.expedition.stage)==int(resource_mark.stage) and c.expedition.guardian==resource_mark.guardian and c.expedition.rewarded==resource_mark.rewarded,"original player bag, chief UID, and unpaid stages persist after real two-way regional transfer")
	check(int(c.get("mineral_generated",0))==resource_mark.mineral_generated and int(c.get("mineral_consumed",0))==resource_mark.mineral_consumed and X.valid(c),"returning to old region preserves mine conservation and validates same cave")
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"after cross-region return, same physical cave mouth remains usable")
	check(c.expedition.stage==1 and X.tera_trace_sample(w,hero,c,0)=="","cross-region return cannot duplicate stage-one Tera shard")
	# At the last real floor, sample first with deliberately insufficient
	# remaining energy for the independent final crystal. Then genuinely fill
	# the required final-shard stack to test backpressure on core redemption.
	for i in range(1,goals.size()):
		var p:Vector2i=w.pos(goals[i])
		check(physical_step_to(w,hero,c,p),"after regional return, native movement reaches remaining real Tera stage %d"%(i+1))
		if w.pos(hero.underground.cell)!=p:quit_scene(g);return
		var sample_id:String=trace_item(w,c,p)
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		if not bag.can_add(sample_id,1):check(spend_slot(w,sample_id,1),"source stack makes one legitimate room for next finite sample")
		if i==goals.size()-1:
			var risk:Dictionary=X.route_risk(c,[hero.underground.cell])
			hero.energy=float(X.TERA_TRACE_ENERGY)+2.0*float(int(risk.unstable)+int(risk.water))+0.5
		var note:String=X.visit(w,hero)
		if not note.contains("实地太晶地质采样"):print("TERA_REGION_SAMPLE_DIAG ",JSON.stringify({"stage":i,"note":note,"expected_cell":goals[i],"actual_cell":hero.underground.get("cell",[]),"cave":hero.underground.get("cave",""),"goal":X.goal(c),"exp_stage":c.expedition.stage,"energy":hero.energy,"biology_pending":w.biology_pending(),"duel":w.duel_of(hero.uid),"selected_item":sample_id,"item_count":w.Trainer.bag(w,w.Trainer.PLAYER).quantity(sample_id),"item_cap":w.Trainer.bag(w,w.Trainer.PLAYER).capacity(sample_id),"player":hero.get("player_avatar",false),"motion":hero.underground.has("motion"),"local_point":hero.underground.has("local_point"),"point_goal":hero.underground.has("point_goal"),"width":w.Caves.required_width(hero),"tile":w.Caves.tile(c,p).get("width",0),"mode":c.expedition.mode}))
		check(note.contains("实地太晶地质采样") and int(c.expedition.stage)==i+1,"legitimate next Tera crystal still pays its single native sample")
	check(c.expedition.stage==goals.size() and not c.expedition.rewarded and X.valid(c),"final sampled stage remains valid and core remains unclaimed when player lacks harvest stamina")
	hero.energy=95.0
	check(fill_stack(w,"ROCKTERASHARD"),"native bag uses real max per-item capacity for the original independent final core reward")
	var full_core:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	var core_energy:float=hero.energy
	var blocked:String=X.visit(w,hero)
	check(blocked.contains("背包已满") and not c.expedition.rewarded and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==full_core and hero.energy==core_energy,"full original shard stack refuses entire final core atomically without charging stamina")
	check(spend_slot(w,"ROCKTERASHARD",4),"player can free actual original inventory headroom before core retry")
	var claimed:String=X.visit(w,hero)
	check(claimed.contains("采得晶核") and c.expedition.rewarded and X.valid(c),"re-entered, cross-region persistent original final core is truly claimable after full-stack recovery")
	var post:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	check(X.visit(w,hero)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==post,"repeated native core interaction cannot recreate paid resources")
	# Separate compact old-stage-zero record: a short-branch choice must not
	# get irrevocably recorded when the player cannot carry its first shard.
	check(g.apply_snapshot(start),"restore original isolated initial world for backpressure at natural side route")
	w=g.ecology;hero=g.native_avatar.body(g);c=original_cave(w)
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"natural shortcut case uses original physical cave entrance")
	var side:Vector2i=w.pos(c.expedition.short_branch)
	check(physical_step_to(w,hero,c,side),"native avatar physically chooses existing side chamber")
	var short_item:String=trace_item(w,c,side)
	check(fill_stack(w,short_item),"original shard stack is genuinely full at short-route source")
	var original_goals:Array=c.expedition.goals.duplicate(true)
	var rejected:String=X.visit(w,hero)
	check(rejected.contains("背包已满") and int(c.expedition.stage)==0 and c.expedition.branch=="" and c.expedition.goals==original_goals and X.valid(c),"production repair rolls back rejected short branch instead of saving invalid stage-zero short expedition")
	check(spend_slot(w,short_item,1),"original bag frees one crystal slot for short-route retry")
	var accepted:String=X.visit(w,hero)
	check(accepted.contains("实地太晶地质采样") and int(c.expedition.stage)==1 and c.expedition.branch=="short" and X.valid(c),"paid short-route stage commits exactly once after full-bag retry")
	check(g.apply_snapshot(g.snapshot()),"real formal scene accepts repaired branch after native save/reload")
	quit_scene(g)
