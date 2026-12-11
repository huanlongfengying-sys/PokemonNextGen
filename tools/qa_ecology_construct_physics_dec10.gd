extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var spec:Dictionary=recipe("tether").delivery.construct
	spec.mechanics={"stiffness":75,"elasticity":20,"strength":30}
	check(C.compile(spec)==spec,"mechanical policy compiles")
	var state:=C.mechanical_state(Vector3.ZERO,Vector3(105,0,0),spec)
	check(state.extension>96 and state.extension<=115.201 and state.tension>0 and not state.broken,"elastic stretch and tension")
	var far:=C.mechanical_state(Vector3.ZERO,Vector3(200,0,0),spec)
	check(far.broken and far.tension>30,"overload breaks tether")
	check(C.compile(spec.merged({"mechanics":{"stiffness":1000,"elasticity":20,"strength":30}},true)).is_empty(),"reject invalid stiffness")
	var soft:=spec.duplicate(true);soft.mechanics.stiffness=10
	check(C.mechanical_state(Vector3.ZERO,Vector3(150,0,0),soft).tension<C.mechanical_state(Vector3.ZERO,Vector3(150,0,0),spec).tension,"different stiffness changes response")
	for mode in ["seek","orbit","guard","return"]:
		var raw:=recipe("free");raw.delivery.construct.behavior={"mode":mode,"radius":32}
		var p:=P.compile(raw)
		check(not p.is_empty() and P.compile(P.graph_for(p))==p,"behavior graph roundtrip "+mode)
		check(Stamina.price(raw.base,0,raw)>Stamina.price(raw.base,0,recipe("free")),"behavior paid "+mode)
		var c:Dictionary=raw.delivery.construct
		var goal:=C.steering_goal(Vector3.ZERO,[100,0,0],c,0)
		var absent:=C.steering_goal(Vector3.ZERO,[],c,0)
		check(goal==([132.0,0.0,0.0] if mode=="orbit" else [0.0,0.0,0.0] if mode=="guard" else [100,0,0]),"observed goal "+mode)
		check(absent==([] if mode=="seek" else [0.0,0.0,0.0]),"lost target policy "+mode)
	var raw:=recipe("tether");raw.delivery.construct=spec
	check(not P.compile(raw).is_empty(),"physical tether recipe compiles")
	for mode in ["seek","orbit","guard","return","tension"]:
		var world:=fixture();world.continuous_ground_enabled=true
		var actors:=pair(world,0.0,0.0);var source:Dictionary=actors[0];var target:Dictionary=actors[1]
		for a in actors:
			var u=world.individual.unit(a);u.learn_move("SHADOWBALL");u.learn_move("GUST");a.merge(u.state,true)
		var design:=recipe("tether" if mode=="tension" else "free")
		if mode=="tension":
			design.delivery.construct.length=32
			design.delivery.construct.bend=0
			design.delivery.construct.mechanics={"stiffness":100,"elasticity":5,"strength":5}
			design.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":100}]
		else:design.delivery.construct.behavior={"mode":mode,"radius":32}
		check(P.configure(world,source,design),"native configure "+mode)
		check(P.configure(world,target,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"native opponent "+mode)
		var session:=start(world,source,target)
		check(not session.is_empty(),"native spar "+mode)
		if session.is_empty():continue
		var id:=wait_field(world,source,session)
		check(id!="","paid field promotion "+mode)
		if id=="":continue
		var field:Dictionary=world.world_fields[id].field
		check(Stamina.valid_cost(field.paid,field.paid.move),"paid receipt "+mode)
		var copy:=clone(world);check(copy!=null,"active snapshot restore "+mode)
		if copy==null:continue
		var origin:Vector3=F.visible_state(world.world_fields[id]).point
		for i in range(4):
			world.advance_realtime(Motor.DT);copy.advance_realtime(Motor.DT)
		check(norm(world.snapshot())==norm(copy.snapshot()),"native replay "+mode)
		if world.world_fields.has(id):
			var st:=F.visible_state(world.world_fields[id])
			check(st.point.distance_to(origin)>0.01,"actual movement "+mode)
		else:check(mode=="tension","early closure only allowed by tension")
		Combat.finish(world,session.id,"interrupted")
		for i in range(240):
			if not world.world_fields.has(id):break
			world.advance_realtime(Motor.DT)
		check(not world.world_fields.has(id),"finite termination "+mode)
		check(clone(world)!=null,"terminal snapshot restore "+mode)
		if mode=="tension":
			var broken:=world.events.filter(func(e):return e.kind=="world_field_ended" and e.data.id==id and e.data.get("reason")=="tension")
			check(broken.size()==1,"native overload closes once")
			if broken.size()==1:
				var bad:=world.snapshot()
				for e in bad.events:
					if e.kind=="world_field_ended" and e.data.id==id:e.data.frame-=1
				check(not Model.new().restore(bad),"forged break time rejected")
	print("PHYSICS_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
