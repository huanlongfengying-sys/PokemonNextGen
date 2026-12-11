extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	for mode in ["seen","heard"]:
		var w:=fixture();w.continuous_ground_enabled=true
		var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
		for actor in actors:
			var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");actor.merge(u.state,true)
		var p:=P.compile({"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"observe":mode,"payload":[{"kind":"perception","technique":"CAPABILITY_IMPRINT","share":100}]})
		check(not p.is_empty() and P.compile(P.graph_for(p))==p,"canonical sensory trigger "+mode)
		check(P.compile({"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"observe":mode,"payload":[{"kind":"damage","share":100}]}).is_empty(),"no remote physical damage")
		check(P.configure(w,a,p),"native configuration")
		check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"vm":[{"op":"anchor"}]}),"native opponent")
		var s:=start(w,a,b);check(not s.is_empty(),"actual bout")
		if s.is_empty():continue
		for i in range(350):
			if not w.duels.has(s.id) or b.has("sensory_imprint"):break
			w.advance_realtime(Motor.DT)
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.reason=="observe")
		check(not rows.is_empty() and b.has("sensory_imprint"),"actual received sensory emission")
		if rows.is_empty():continue
		var d:Dictionary=rows[0].data
		check(d.damage==0 and d.hp_before==d.hp_after and not d.rt.has("carrier") and Stamina.valid_cost(d,p.base),"paid noncontact effect")
		check(a.skill_research.hits>=1,"real research demonstration")
		var next:=P.adaptive_candidate(w,a,P.records(a))
		check(not next.is_empty() and next.has("observe") and next.observe!=mode and P.knows(w,a,next),"demonstration drives new reception experiment")
		check(clone(w)!=null,"active observation restore")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.reason=="observe":e.data.rt.emission.limit=0;break
		var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true
		check(not other.restore(bad),"forged observation rejected")
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
		check(clone(w)!=null,"postbattle observation restore")
	test_mark()
	test_adaptation()
	test_senses()
	await test_editor()
	print("OBSERVE_TRIGGER_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func reset_bout(w:Model,a:Dictionary,b:Dictionary)->void:
	w.minute=maxi(w.minute,maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0))))+5
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.sleep_pressure=0.0;actor.stress=0.0;actor.hp=RT.Vitals.maximum(actor);actor.hp_residual=0.0
		for k in ["rt_position","rt_walk","skill_clock","wound","bleeding"]:actor.erase(k)
	a.cell=w.xy(point(w));b.cell=w.xy(point(w)+Vector2i.RIGHT)
func cast(w:Model,a:Dictionary,b:Dictionary,raw:Dictionary)->Dictionary:
	var p:=P.compile(raw)
	check(not p.is_empty() and P.compile(P.graph_for(p))==p,"sensory policy roundtrip "+str(raw.observe))
	if p.is_empty():return {}
	check(P.configure(w,a,p),"policy configured")
	var s:=start(w,a,b)
	check(not s.is_empty(),"policy native bout")
	if s.is_empty():
		print("BOUT ",a.species_id," eligible=",Combat.eligible(w,a),"/",Combat.eligible(w,b)," native=",RT.native_ready(a),"/",RT.native_ready(b)," willingness=",Combat.Traits.willing(a,b,"social"),"/",Combat.Traits.willing(b,a,"social")," venue=",Combat.venue(w,a,b)," hp=",a.hp,"/",b.hp," positions=",a.cell,"/",b.cell," activities=",a.activity,"/",b.activity," duels=",w.duels)
		return {}
	var rows:Array=[]
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		rows=results(w).filter(func(e):return e.uid==a.uid and e.data.session==s.id and e.data.rt.reason=="observe")
		if not rows.is_empty():break
	check(not rows.is_empty(),"policy actual emission")
	if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
	return rows[0].data if not rows.is_empty() else {}
func test_mark()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");actor.merge(u.state,true)
	P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"vm":[{"op":"anchor"}]})
	var sense=w.Birds.Life.Perception
	var raw:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"observe":"seen","payload":[{"kind":"perception","technique":"CAPABILITY_IMPRINT","share":100}],"sensory":{"duration":0}}
	check(sense.emission(w,a,b,"marked").is_empty(),"unmarked target rejects remote invocation")
	var d:=cast(w,a,b,raw)
	if d.is_empty():return
	check(b.has("sensory_imprint") and sense.imprint(w,b).is_empty(),"dormant mark no effect")
	var expiry:int=b.sensory_imprint.mark_until
	check(expiry==w.minute+10000 and clone(w)!=null,"long mark persists in save")
	reset_bout(w,a,b)
	raw.observe="marked";raw.sensory={"duration":100,"offset":[64,0],"drift":[2,0],"channels":["vision","pain"],"form":"PIDGEY"}
	d=cast(w,a,b,raw)
	if d.is_empty():return
	var cue:Dictionary=sense.phantom(w,b,"vision")
	check(not cue.is_empty() and cue.species_id=="PIDGEY" and cue.uid=="" and sense.phantom(w,b,"hearing").is_empty(),"editable phantom identity and channel")
	check(not cue.is_empty() and absf(cue.point.x-float(b.sensory_imprint.anchor[0])-64.0)<0.001,"editable phantom location")
	check(b.sensory_imprint.mark_until==expiry and clone(w)!=null,"reactivation retains original expiry and saves")
	w.minute+=5
	var later:Dictionary=sense.phantom(w,b,"vision")
	check(not later.is_empty() and not cue.is_empty() and absf(later.point.x-cue.point.x-10.0)<0.001,"editable phantom motion")
	reset_bout(w,a,b)
	raw.sensory={"duration":0}
	d=cast(w,a,b,raw)
	if d.is_empty():return
	check(sense.imprint(w,b).is_empty() and b.sensory_imprint.mark_until==expiry and clone(w)!=null,"paid suspension retains mark")
	w.minute=expiry
	check(sense.emission(w,a,b,"marked").is_empty(),"expired mark cannot be invoked")
func test_adaptation()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	check(P.adaptive_candidate(w,a,P.records(a)).is_empty(),"no adaptation from invented exposure")
	for round in range(3):
		if round>0:reset_bout(w,a,b)
		var s:=start(w,a,b)
		if s.is_empty():break
		for i in range(500):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			if hits(w).filter(func(e):return e.uid==a.uid).size()>=2:break
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
		if hits(w).filter(func(e):return e.uid==a.uid).size()>=2:break
	var p:=P.next_candidate(w,a)
	check(hits(w).filter(func(e):return e.uid==a.uid).size()>=2,"actual incoming attacks")
	check(p.get("base")==P.Capability.MORPH and p.get("morph",{}).has("axes"),"real exposure drives geometry adaptation proposal")
	if p.get("base")!=P.Capability.MORPH:return
	reset_bout(w,a,b)
	check(P.configure(w,a,p,"grammar"),"configure adaptive native experiment")
	var s:=start(w,a,b)
	if s.is_empty():check(false,"adaptive bout");return
	for i in range(350):
		if not w.duels.has(s.id) or a.has("body_shape"):break
		w.advance_realtime(Motor.DT)
	check(a.has("body_shape") and a.body_shape.get("axes",[])==p.morph.axes,"paid adaptive body change")
	check(clone(w)!=null,"adaptive body and history restore")
func test_senses()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	check(w.individual.load_kanto(),"load existing Kanto species catalog")
	w.minute=1260
	var ordinary:=add_actor(w,point(w)+Vector2i(0,2),0.0)
	var first:=w.spawn("DROWZEE",point(w),"FEMALE",false,[],true)
	var id:=w.spawn("DROWZEE",point(w)+Vector2i(2,0),"FEMALE",false,[],true)
	check(w.animals.has(id) and w.animals.has(first),"native psychic observer and same-species spar partner")
	if not w.animals.has(id) or not w.animals.has(first):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[id]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0
		var u=w.individual.unit(actor);u.learn_move("TACKLE",0);u.learn_move("SHADOWBALL",1);actor.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var sense=w.Birds.Life.Perception
	b.cell=w.xy(point(w)+Vector2i(2,0));b.direction=6
	check(sense.emission(w,a,b,"seen").is_empty(),"back-facing observer rejects sight")
	check(not sense.emission(w,a,b,"heard").is_empty(),"hearing does not require facing")
	check(not sense.emission(w,a,b,"sensed").is_empty(),"native psychic sense receives emission")
	check(sense.emission(w,b,ordinary,"sensed").is_empty(),"species lacking psychic sense rejects")
	b.cell=w.xy(w.pos(a.cell)+Vector2i.RIGHT*Combat.spacing(a,b,Vector2i.RIGHT))
	P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"vm":[{"op":"anchor"}]})
	var raw:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"observe":"sensed","payload":[{"kind":"perception","technique":"CAPABILITY_IMPRINT","share":100}]}
	var d:=cast(w,a,b,raw)
	check(not d.is_empty() and d.rt.emission.mode=="sensed" and b.has("sensory_imprint") and Stamina.valid_cost(d,d.move),"actual paid psychic reception")
	var copy:=Model.new();copy.spatial_motion_enabled=true;copy.realtime_combat_enabled=true;copy.continuous_ground_enabled=true
	copy.individual.load_kanto()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"psychic reception save restores")
func test_editor()->void:
	var w:=fixture();var a:Dictionary=pair(w,0.0,0.0)[0]
	var u=w.individual.unit(a);u.learn_move("SHADOWBALL");a.merge(u.state,true)
	var ed=load("res://runtime/ecology/ecology_skill_editor.gd").new()
	root.add_child(ed);await process_frame
	ed.open_for(w,a)
	check(ed.observation_trigger.item_count==P.Operations.OBSERVATION_TRIGGERS.size()+1,"editor shares single trigger registry")
	for mode in P.Operations.OBSERVATION_TRIGGERS:
		var p:=P.compile({"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"observe":mode,"payload":[{"kind":"perception","technique":"CAPABILITY_IMPRINT","share":100}],"sensory":{"duration":100,"offset":[64,0],"channels":["vision"]}})
		ed.set_recipe(p);ed.refresh()
		check(ed.observation_trigger.get_selected_metadata()==mode and ed.draft()==p,"editor canonical roundtrip "+mode)
	ed.queue_free();await process_frame
