extends "res://tools/qa_building_components_dec10.gd"
const RS=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const X=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func remote_site(w)->Vector2i:
	for y in range(5,60):
		for x in range(5,60):
			var p:=Vector2i(x,y)
			if [p,p+Vector2i.RIGHT,p+Vector2i(2,0),p+Vector2i.DOWN,p+Vector2i(1,1),p+Vector2i(2,1)].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<2)):return p
	return Vector2i(-1,-1)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	if not g.native_avatar.active():g.native_avatar.activate(g)
	check(g.native_avatar.active(),"native player")
	if not g.native_avatar.active():result();return
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_BUILD_GENERATOR","ECO_BUILD_TELEPORTER","ECO_BUILD_RADIO","ECO_BUILD_BALL_PRESS"]:bag.add(id,1)
	for id in ["ECO_CHARCOAL","REDAPRICORN","BLUEAPRICORN","YELLOWAPRICORN","GREENAPRICORN","PINKAPRICORN","WHITEAPRICORN","BLACKAPRICORN","ECO_REFINED_METAL"]:bag.add(id,15)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var p:=site(g)
	check(p.x>=0,"clear active site")
	if p.x<0:result();return
	var gen:=install(g,"GENERATOR",p,p+Vector2i.DOWN)
	var tp:=install(g,"TELEPORTER",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var radio:=install(g,"RADIO",p+Vector2i(2,0),p+Vector2i(2,1))
	var press:=install(g,"BALL_PRESS",p+Vector2i(3,0),p+Vector2i(3,1))
	check(not gen.is_empty() and not tp.is_empty() and not radio.is_empty() and not press.is_empty(),"actual active devices")
	if gen.is_empty() or tp.is_empty() or radio.is_empty() or press.is_empty():result();return
	check(stand(g,p+Vector2i.DOWN) and g.building_action(gen,"fuel"),"finite generator fuel")
	check(stand(g,p+Vector2i(3,1)),"press access")
	for id in ["REDAPRICORN","BLUEAPRICORN","YELLOWAPRICORN","GREENAPRICORN","PINKAPRICORN","WHITEAPRICORN","BLACKAPRICORN","ECO_REFINED_METAL"]:check(B.transfer(w,press,g.cell,id,9,true),"finite stock "+id)
	for i in range(3,10):
		if i in [6,9]:
			check(stand(g,p+Vector2i.DOWN) and g.building_action(gen,"fuel"),"renew finite fuel")
			check(stand(g,p+Vector2i(3,1)),"press access")
		check(g.building_action(press,"configure:"+str(i)),"select actual special recipe "+str(i))
		var rec:Dictionary=E.RECIPES[B.setting(press).recipe];var before:Dictionary=press.building.storage.duplicate()
		w.minute+=60;B.facility_hourly(w)
		check(int(press.building.storage.get(rec.out,0))==int(before.get(rec.out,0))+1 and rec["in"].keys().all(func(k):return int(press.building.storage.get(k,0))==int(before.get(k,0))-int(rec["in"][k])),"exact special ball "+rec.out)
	check(stand(g,p+Vector2i(3,1)),"animation witness site")
	if DisplayServer.get_name()!="headless":
		g.ecology_view.play_facility_fx(press.id,"ball_press","HEAVYBALL")
		check(g.ecology_view.visual_transients.any(func(n):return is_instance_valid(n) and n.name.begins_with("TechnologyReceiptFX") and n.has_node("MachineOperation")),"actual animated operation node")
		for kind in ["teleport","heal","incubator","pc","tm_writer"]:
			var frames:=B.technology_animation(kind)
			check(frames.get_frame_count("default")==4 and frames.get_frame_texture("default",0)!=frames.get_frame_texture("default",2),"real donor animation "+kind)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/network_tech_animation_dec13.png")
	var target:="5,3"
	var remote=RS.create(target,w.minute-60,w.rt_subtick)
	check(remote!=null,"nonadjacent actual region")
	if remote==null:result();return
	var q:=remote_site(remote)
	check(q.x>=0,"remote clear site")
	if q.x<0:result();return
	T.register(remote,T.PLAYER,0)
	var rb=T.bag(remote,T.PLAYER)
	for id in ["ECO_BUILD_GENERATOR","ECO_BUILD_TELEPORTER","ECO_BUILD_RADIO"]:rb.add(id,1)
	rb.add("ECO_CHARCOAL",4);remote.trainers[T.PLAYER].bag=rb.snapshot()
	var needs:Dictionary=S.fresh()
	for row in [["ECO_BUILD_GENERATOR",q,q+Vector2i.DOWN],["ECO_BUILD_TELEPORTER",q+Vector2i.RIGHT,q+Vector2i(1,1)],["ECO_BUILD_RADIO",q+Vector2i(2,0),q+Vector2i(2,1)]]:
		needs.energy=100.0;check(B.place(remote,needs,row[0],row[1],row[2]),"remote paid building "+row[0])
	var rg:=B.layer_at(remote,q,2);var rt:=B.layer_at(remote,q+Vector2i.RIGHT,2)
	if rg.is_empty() or rt.is_empty():result();return
	needs.energy=100.0;check(B.operate(remote,needs,rg,q+Vector2i.DOWN,"fuel"),"remote finite fuel")
	remote.trainers.erase(T.PLAYER)
	remote.minute+=60;B.power_hourly(remote)
	check(B.portal_ready(remote,rt,T.PLAYER),"remote powered portal")
	var snap:Dictionary=remote.snapshot()
	check(RS.restore_native(target,snap)!=null,"remote preflight restore")
	g.region_dormant[target]=RS.encode(snap);g.region_visited[target]=true
	check(stand(g,p+Vector2i(2,1)) and g.building_action(radio,"remote_radio:"+target),"formal checkpoint communication")
	check(stand(g,p+Vector2i(1,1)),"near portal")
	var a:Dictionary=g.native_avatar.body(g);a.energy=100.0;g.native_avatar.publish(g)
	var uid:String=a.uid;var identity:int=a.personal_id
	var partners:Array=[]
	for offset in [Vector2i(4,2),Vector2i(4,3),Vector2i(3,4),Vector2i(2,4),Vector2i(1,4)]:
		var loc:Vector2i=p+offset
		if not w.walkable(loc):continue
		var id:String=w.spawn("PIKACHU",loc,"FEMALE",false,[],true)
		if id=="":continue
		T.bind(w,w.animals[id],T.PLAYER,"POKEBALL",true,false);partners.append(id)
		if partners.size()==2:break
	check(partners.size()==2,"native partner and boxed partner")
	if partners.size()==2:check(T.pc_move(w,T.PLAYER,partners[1],true),"canonical boxed fixture")

	var before:Dictionary=w.snapshot();var before_bag:Dictionary=w.trainers[T.PLAYER].bag.duplicate()
	var probe:Dictionary=a.duplicate(true)
	var entry:=B.portal_entry(remote,rt,probe)
	print("PORTAL_ENTRY ",entry," ACTUAL ",g.cell," SOURCE ",B.portal_ready(w,tp,T.PLAYER)," DEST ",B.portal_ready(remote,rt,T.PLAYER))
	var tx:=X.prepare(w,remote,g.region_active,target,"trainer",uid,entry,g.cell,g.region_known_ids(),false,{"source":tp.id,"destination":rt.id})
	print("DIRECT_TX ",tx.get("ok",false)," ",tx.get("reason",""))
	check(tx.get("ok",false),"direct detached portal transaction")
	check(g.building_action(tp,"remote_portal:"+target),"formal remote portal admission")
	if g.region_pending.is_empty():result();return
	for i in range(3600):
		if g.region_pending.is_empty():break
		await process_frame
	print("PORTAL_RESULT ",g.region_active," ",g.region_pending.get("phase","empty")," ",g.ecology_view.interaction_notice)
	check(g.region_active==target and g.ecology!=w and g.native_avatar.uid==uid,"actual nonadjacent scene publication")
	if g.region_active!=target:result();return
	var hero:Dictionary=g.native_avatar.body(g)
	check(hero.personal_id==identity and hero.energy<100.0 and g.ecology.trainers[T.PLAYER].bag==before_bag,"single identity and conserved inventory")
	check(hero.regional_arrival.get("route","")=="portal","explicit portal history")
	if partners.size()==2:
		check(partners[0] in T.team(g.ecology,T.PLAYER) and partners[1] in T.boxed(g.ecology,T.PLAYER),"team and boxed partner transfer without duplicate")
	var old:Dictionary=RS.decode(g.region_dormant["3,3"])
	check(partners.all(func(id):return not old.animals.has(id) and g.ecology.animals.has(id)),"single original partner records")
	check(not old.animals.has(uid) and not old.get("trainers",{}).has(T.PLAYER) and old.resources[tp.id].building.work_at==old.minute,"source identity removed and power cycle spent")
	check(g.ecology.resources[rt.id].building.work_at==g.ecology.minute,"destination cycle spent")
	check(RS.restore_native(target,g.ecology.snapshot(),g.region_known_ids())!=null and RS.restore_native("3,3",old,g.region_known_ids())!=null,"both regional snapshots fully reload")
	check(not g.building_action(g.ecology.resources[rt.id],"remote_portal:3,3"),"same-cycle return denied")
	result()
