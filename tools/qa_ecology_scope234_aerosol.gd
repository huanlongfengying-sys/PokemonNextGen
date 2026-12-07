extends "res://tools/qa_ecology_scope234_media.gd"
func run()->void:
	var w:=fresh(); var ab:=pair(w,0.5,0.5); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	for row in [[a,"EMBER","FIRE"],[b,"POISONSTING","POISON"]]:
		var unit=w.individual.unit(row[0]); unit.learn_move("SHADOWBALL"); unit.learn_move(row[1]); row[0].merge(unit.state,true)
		check(P.configure(w,row[0],{"base":"SHADOWBALL","carrier":"ball","mix":{row[2]:100}}),"known paid source "+row[2])
	var s:=start(w,a,b); check(not s.is_empty(),"real spar")
	if s.is_empty(): quit(1); return
	var origin:=point(w); var material:=origin+Vector2i.RIGHT
	for actor in ab:
		actor.erase("rt_position"); actor.cell=w.xy(origin if actor.uid==a.uid else origin+Vector2i(3,0))
		actor.direction=6 if actor.uid==a.uid else 4
	var old:=w.resource_at(material)
	if old!="": w.resources.erase(old)
	w.soil.erase(w.key(material)); w.water_cells[w.key(material)]=w.xy(material)
	var pond:Dictionary=w.resources["water:pond"]; pond.environment.area=w.water_cells.size(); pond.capacity=w.Entities.capacity(pond)
	var stock_before:int=pond.stock
	var water_net:int=int(w.totals.get("water_growth",0))-int(w.totals.get("water_drunk",0))-int(w.totals.get("soil_water_draw",0))
	var cave:Dictionary=w.caves[w.Caves.MOUNTAIN_ID]
	var bank:=material+Vector2i.UP
	cave.portals[0].surface=w.xy(bank)
	w.Entities.soil_at(w,bank).moisture=85
	for q in [material+Vector2i.DOWN,material+Vector2i.RIGHT,material+Vector2i.LEFT]: w.Entities.soil_at(w,q).moisture=0
	w._rebuild_geometry()
	for actor in ab:
		var m:Dictionary=s.rt.motors[actor.uid]
		m.phase="windup"; m.age=17; m.heading=[1.0,0.0] if actor.uid==a.uid else [-1.0,0.0]; m.intent_tick=int(s.rt.ticks)
	for i in range(150):
		w.advance_realtime(Motor.DT)
		if w.events.filter(func(e):return e.kind=="skill_material_contact" and e.data.kind in ["quench","contaminate_water"]).size()>=2: break
	var contacts:=w.events.filter(func(e):return e.kind=="skill_material_contact" and e.data.kind in ["quench","contaminate_water"])
	check(contacts.size()==2 and contacts.all(func(e):return e.data.cell==w.xy(material)),"fire and poison paid contacts share actual water cell")
	if contacts.size()!=2: print("CONTACTS ",contacts); quit(1); return
	check(releases(w).filter(func(e):return e.uid in [a.uid,b.uid]).size()==2,"exactly two native payments")
	Combat.finish(w,s.id,"interrupted")
	var clone_world:=copy_env(w); check(clone_world!=null,"combined residual restores")
	if clone_world==null: quit(1); return
	var A=w.AmbientTransport
	var k:=w.key(material); var air:=A.air_key(w,material); var underground:=A.cave_key(w,cave.id,w.pos(cave.portals[0].inside))
	var airborne:=false; var cave_seen:=false; var dry_clear:=true; var conserved:=true
	for i in range(20):
		w.tick(); clone_world.tick()
		airborne=airborne or A.node_amount(w,air,"solute")>0
		cave_seen=cave_seen or A.node_amount(w,underground,"solute")>0
		dry_clear=dry_clear and A.amount(w,material+Vector2i.DOWN,"solute")==0
		for channel in ["heat","solute"]:
			var sum:=0
			for row in w.ambient_energy.values(): sum+=int(row.get(channel,0))
			conserved=conserved and sum+int(w.totals.get("ambient_"+channel+"_sink",0))==int(w.totals.get("ambient_"+channel+"_input",0))
	check(airborne and w.events.any(func(e):return e.kind=="ambient_aerosol" and e.data.heat==e.data.units),"paid heat drives finite aerosol formation")
	check(cave_seen,"aerosol enters actual underground air through open portal")
	check(dry_clear,"dry soil refuses dissolved transfer")
	check(conserved,"both heat and solute conserved across all media")
	var water_after:int=int(w.totals.get("water_growth",0))-int(w.totals.get("water_drunk",0))-int(w.totals.get("soil_water_draw",0))
	check(pond.stock==stock_before+water_after-water_net,"water stock equals original plus native growth minus actual drinking and soil draw")
	check(norm(w.snapshot())==norm(clone_world.snapshot()) and copy_env(w)!=null,"exact multi-channel replay")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="ambient_aerosol": e.data.heat+=1; break
	check(not clone_world.restore(bad),"forged phase cost rejected")
	print("SCOPE234_AEROSOL ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
