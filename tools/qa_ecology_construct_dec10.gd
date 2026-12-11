extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_construct.gd")
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func clone(w:Model)->Model:
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func recipe(mode:String)->Dictionary:
	var spec:Dictionary={"mode":mode,"sense":128,"width":6}
	if mode=="tether":spec.merge({"length":96,"segments":6,"bend":35})
	return {"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"wait","ticks":7},{"op":"velocity","percent":25}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":8,"count":4,"detach":true,"world":true,"drift":true,"seek":8,"construct":spec},"multi":true}
func wait_field(w:Model,a:Dictionary,s:Dictionary)->String:
	for i in range(800):
		for k in w.world_fields:
			if w.world_fields[k].field.owner==a.uid:return k
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
	return ""
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var a:Dictionary=pair(w,0.0,0.0)[0]
	var spec:Dictionary=recipe("tether").delivery.construct
	var points:=C.points(Vector3.ZERO,Vector3(300,0,0),spec)
	check(points.size()==7 and points[0]==Vector3.ZERO and C.length(points)<=96.0001,"bounded curved six-section tether")
	check(points[3].y>5.0 and points.back().x<96.0,"curvature consumes actual reach")
	check(C.compile(spec.merged({"length":10000},true)).is_empty(),"unbounded reach rejected")
	check(C.compile(spec.merged({"extra":1})).is_empty(),"unknown shape data rejected")
	var foot:=Vector3(1000,1000,0);var line:=C.points(foot,foot+Vector3(70,0,0),spec)
	check(C.contact(w,a,line[3],line,C.width_shape(recipe("tether"),"ball")),"actual segment footprint contacts middle")
	check(not C.contact(w,a,foot+Vector3(0,200,0),line,C.width_shape(recipe("tether"),"ball")),"unrelated point cannot be hit")
	check(Stamina.price("SHADOWBALL",0,recipe("tether"))>Stamina.cost("SHADOWBALL"),"geometry pays canonical SP surcharge")
	if "--geometry-only" in OS.get_cmdline_user_args():
		print("CONSTRUCT_GEOMETRY ",checks," failures=",failures);quit(0 if failures.is_empty() else 1);return
	for mode in ["free","tether"]:
		var world:=fixture();world.continuous_ground_enabled=true;var actors:=pair(world,0.0,0.0);var source:Dictionary=actors[0];var target:Dictionary=actors[1]
		for p in actors:
			var u=world.individual.unit(p);u.learn_move("SHADOWBALL");u.learn_move("GUST");p.merge(u.state,true)
		var raw:=recipe(mode);var p:=P.compile(raw)
		check(not p.is_empty() and P.compile(p)==p and P.compile(P.graph_for(p))==p,"compiled graph roundtrip "+mode)
		if p.is_empty():continue
		check(P.recipe_key(p)!=P.recipe_key(raw.duplicate().merged({"delivery":raw.delivery.merged({"construct":{"mode":"free","sense":64,"width":4}},true)},true)),"identity includes construct geometry "+mode)
		check(P.configure(world,source,p),"native recipe accepted "+mode)
		check(P.configure(world,target,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"opponent native recipe "+mode)
		var session:=start(world,source,target)
		check(not session.is_empty(),"actual spar "+mode)
		if session.is_empty():continue
		var id:=wait_field(world,source,session)
		check(id!="","paid construct promoted "+mode)
		if id=="":continue
		var desc:Dictionary=world.world_fields[id].field
		check(desc.paid.program.delivery.construct==p.delivery.construct and Stamina.valid_cost(desc.paid,desc.paid.move),"canonical debit owns construct "+mode)
		var copy:=clone(world);check(copy!=null,"active construct save restore "+mode)
		if copy==null:
			var ds:Dictionary=JSON.parse_string(JSON.stringify(world.snapshot()));var aa:Dictionary=ds.animals;var ee:Array=ds.events;var dd:Dictionary=ds.duels
			print("VALIDATORS ",Combat.valid(world,dd,aa,int(ds.minute),int(ds.next_duel))," receipts=",Combat.valid_receipts(world,ee,aa,ds.totals,int(ds.minute))," research=",P.valid_research_receipts(aa,ee)," morph=",RT.Morph.valid_history(aa,ee,int(ds.minute))," energy=",P.Energy.valid_history(world,aa,ee)," wisdom=",P.Wisdom.valid_history(world,aa,ee)," actor=",aa.values().all(func(x):return P.valid_actor(x,int(ds.totals.get("battle_serial",0)))))
		if copy==null:
			var snap:=world.snapshot()
			var round:Dictionary=JSON.parse_string(JSON.stringify(snap))
			print("DIAG ",mode," field=",F.valid_field(world,desc,world.animals)," serialized_field=",F.valid_field(world,round.world_fields[id].field,round.animals)," history=",F.valid_history(world,round,round.animals)," program=",P.valid_program(round.world_fields[id].field.paid.program)," cost=",Stamina.valid_cost(round.world_fields[id].field.paid,desc.paid.move)," frame=",F.frame(world)," row=",world.world_fields[id])
		if copy==null:continue
		var bad:=world.snapshot();bad.world_fields[id].field.paid.program.delivery.construct.width=10000
		check(not copy.restore(bad),"forged construct rejected "+mode)
		var old:Vector3=F.visible_state(world.world_fields[id]).point
		for i in range(8):world.advance_realtime(Motor.DT);copy.advance_realtime(Motor.DT)
		check(norm(world.snapshot())==norm(copy.snapshot()),"deterministic native continuation "+mode)
		if world.world_fields.has(id):
			var st:=F.visible_state(world.world_fields[id]);check(st.point.distance_to(old)>0.1,"paid construct moves "+mode)
			if mode=="tether":check(st.construct_points.size()==7 and C.length(st.construct_points)<=96.001,"runtime native tether length")
		for i in range(300):
			if not world.world_fields.has(id):break
			world.advance_realtime(Motor.DT)
		check(not world.world_fields.has(id),"finite paid lifetime "+mode)
	print("CONSTRUCT_DEC10 ",checks," failures=",failures);quit(0 if failures.is_empty() else 1)
