extends "res://tools/qa_cave_expeditions_dec13.gd"
## Only new Tera waypoint geology sampling, backpressure and natural
## branch comparison. Production cave motor + original player bag, autosave OFF.

func physical_step_to(w,a:Dictionary,c:Dictionary,target:Vector2i)->bool:
	var from:Vector2i=w.pos(a.underground.cell)
	if from==target:return true
	var route:Array=w.Caves.actor_path(w,c,a,from,target)
	if route.is_empty():return false
	for n in range(1,route.size()):
		var at:Vector2i=w.pos(route[n])
		w.Caves.request_move(w,a,at)
		for tick in range(1000):
			if not a.underground.has("motion"):break
			w.Caves.advance(w,a)
		if a.underground.has("motion") or w.pos(a.underground.cell)!=at:return false
	return w.pos(a.underground.cell)==target

func trace_item(w,c:Dictionary,p:Vector2i)->String:
	var material:String=w.SpecialFood.mineral_type(w.Caves.key(p),c.id)
	return str(X.VEIN_TYPES.get(material,""))+"TERASHARD"

func test_path(g,c:Dictionary,short:bool)->Dictionary:
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var side:Array=c.expedition.short_branch.duplicate(true)
	var start:Vector2i=w.pos(c.portals[0].inside)
	var used:Array=[];var paid:Dictionary={};var unique:int=0
	if short:
		check(not side.is_empty(),"original Terra cave has an actual short fork")
		if side.is_empty():return {}
		check(physical_step_to(w,a,c,w.pos(side)),"native physical steps reach the existing optional short branch")
		var first_item:String=trace_item(w,c,w.pos(side))
		var first_count:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity(first_item)
		var first_energy:float=a.energy
		var branch_note:String=X.visit(w,a)
		check(c.expedition.branch=="short" and c.expedition.goals.size()==X.GOAL_COUNT.tera-1,"walking genuine side-room commits the short route without remapping floor")
		check(c.expedition.stage==1 and branch_note.contains("实地太晶地质采样") and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(first_item)==first_count+1 and a.energy<first_energy,"real short-branch arrival pays its FIRST geological sample on that same physical interaction")
		used.append(first_item);paid[first_item]=1;unique=1
	else:check(c.expedition.stage==0 and c.expedition.branch=="","original direct route begins with no materials credited")
	var goals:Array=c.expedition.goals.duplicate(true)
	for i in range(int(c.expedition.stage),goals.size()):
		var p:Vector2i=w.pos(goals[i])
		check(physical_step_to(w,a,c,p),"native player actually walks to original Terra stage %d"%(i+1))
		if w.pos(a.underground.cell)!=p:return {}
		var item:String=trace_item(w,c,p)
		var original:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)
		var stage_before:int=int(c.expedition.stage)
		var risk:Dictionary=X.route_risk(c,[a.underground.cell])
		var cost:float=X.TERA_TRACE_ENERGY+float(2*int(risk.unstable)+2*int(risk.water))
		if not short and i==0:
			a.energy=cost-0.25
			var declined:String=X.visit(w,a)
			check(declined.contains("太晶地质采样需要") and c.expedition.stage==stage_before and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==original,"insufficient native stamina refuses source without advancing the cave stage")
			a.energy=95.0
		var before_energy:float=a.energy
		var note:String=X.visit(w,a)
		var after:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)
		var separate_core:int=int(X.reward_offer(w,c).get(item,0)) if i==goals.size()-1 and c.expedition.get("rewarded",false) else 0
		if not note.contains("实地太晶地质采样"):print("TERA_NATIVE_TRACE_DIAG ",JSON.stringify({"stage":i,"note":note,"position":a.underground.cell,"item":item,"energy":a.energy,"rewarded":c.expedition.rewarded}))
		check(note.contains("实地太晶地质采样") and after==original+1+separate_core and c.expedition.stage==stage_before+1,"one finite native crystal sample plus any separately paid original final core reward")
		check(before_energy-a.energy>=cost and w.recent_events("cave_tera_trace_sample").any(func(e):return e.uid==a.uid and e.data.get("stage",0)==i+1 and e.data.get("item","")==item and e.data.get("cell",[])==goals[i]),"source receipt includes exact real geology, stage and paid native stamina")
		used.append(item)
		paid[item]=int(paid.get(item,0))+1
		unique+=1
		# Another visit at the same stage can't grant the already gathered
		# crystal again. The final node also owns separate one-time core reward.
		var double:String=X.tera_trace_sample(w,a,c,i)
		check(double=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==after,"direct retry cannot duplicate the previous crystal sample")
	check(int(c.expedition.stage)==goals.size() and X.valid(c),"original expedition stage is the one and only finite sample provenance ledger")
	check(g.apply_snapshot(g.snapshot()),"formal native journal persists paid samples, original geology and stage without a second inventory")
	return {"count":unique,"items":used,"paid":paid}

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	check(w.initialized and not a.is_empty(),"actual single official Godot world and native avatar, autosave disabled")
	if a.is_empty():root.remove_child(g);g.free();result();return
	var c:Dictionary={}
	for site in w.caves.values():
		if X.mode(site)!="tera":continue
		var goals:Array=X.destinations(site)
		if not goals.is_empty() and not X.short_branch(site,goals).is_empty():c=site;break
	check(not c.is_empty(),"one original connected Terra cave contains actual direct and short natural routes")
	if c.is_empty():root.remove_child(g);g.free();result();return
	var first:Dictionary=g.snapshot()
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"real player enters original Terra cave by native portal")
	var before_bag:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	var message:String=X.visit(w,a)
	check(message.contains("太晶出发检查") and message.contains("队伍适战") and message.contains("恢复药剂") and message.contains("太晶珠") and message.contains("碎块"),"real cave-entrance interaction previews canonical team readiness and original bag tools")
	check(w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==before_bag and int(c.expedition.stage)==0,"departure check changes no item, team, reward stage or battle ownership")
	var direct:Dictionary=test_path(g,c,false)
	check(int(direct.get("count",-1))==X.GOAL_COUNT.tera,"full route makes exactly three distinct finite geological sampling opportunities")
	check(g.apply_snapshot(first),"isolation returns to untouched original scene before comparing optional shortcut")
	w=g.ecology;a=g.native_avatar.body(g)
	c=w.caves[c.id]
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"separate short route begins at actual same physical cave entrance")
	var skipped:Dictionary=test_path(g,c,true)
	check(int(skipped.get("count",-1))==X.GOAL_COUNT.tera-1,"short route forgoes one genuine sampled crystal and preserves finite tradeoff")
	print("CAVE_TERA_LOOP_NATIVE ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
