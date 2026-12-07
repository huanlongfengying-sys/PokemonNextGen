extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func fresh()->Model:
	var w:=Model.new(); w.environment_enabled=true; w.caves_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.setup()
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	return w
func copy_env(w:Model)->Model:
	var c:=Model.new(); c.environment_enabled=true; c.caves_enabled=true; c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func test_material(element:String,technique:String,kind:String)->void:
	var w:=fresh(); var actors:=pair(w,0.5,0.5)
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var unit=w.individual.unit(a); unit.learn_move("SHADOWBALL"); unit.learn_move(technique); a.merge(unit.state,true)
	var recipe={"base":"SHADOWBALL","carrier":"ball","mix":{element:100}}
	check(P.configure(w,a,recipe),kind+" known elemental recipe")
	var s:=start(w,a,b); check(not s.is_empty(),kind+" accepted real practice")
	if s.is_empty(): return
	# Controlled real venue: no mock carrier, payment, or hit. Place the
	# actors around an existing clear corridor with an actual material cell.
	var origin:=point(w); var dest:=origin+Vector2i(3,0)
	for actor in [a,b]:
		actor.erase("rt_position"); actor.cell=w.xy(origin if actor.uid==a.uid else dest)
		actor.direction=6 if actor.uid==a.uid else 4
	var material:=origin+Vector2i(1,0)
	# First adjacent cell is inside carrier reach but outside the caster body.
	var old_id:=w.resource_at(material)
	if old_id!="": w.resources.erase(old_id)
	w.soil.erase(w.key(material))
	var pond:Dictionary=w.resources["water:pond"]
	var source:Dictionary={}; var tree:Dictionary={}
	var before_stock:int=pond.stock
	if kind in ["quench","freeze_water","ground_charge","contaminate_water"]:
		w.water_cells[w.key(material)]=w.xy(material)
		pond.environment.area=w.water_cells.size(); pond.capacity=w.Entities.capacity(pond)
	elif kind=="scorch":
		w.add_resource("tree:skill_fixture","tree",material,160); tree=w.resources["tree:skill_fixture"]
		w.Entities.make(w,tree,true)
	elif kind=="scorch_meat":
		var uid:=w.spawn("CATERPIE",material,"FEMALE",false,[],true)
		source=w.animals[uid]; w.die(source,"fixture")
	w._rebuild_geometry()
	# For solid tree and corpse fixture we aim first, then put the paid
	# projectile through the real geometry; no damage calls are injected.
	var motor:Dictionary=s.rt.motors[a.uid]
	motor.phase="windup"; motor.heading=[1.0,0.0]; motor.age=17
	motor.intent_tick=int(s.rt.ticks)
	var hp:int=b.hp
	var stock_before:int=pond.stock
	var bank:=material+Vector2i.LEFT; var dry:=material+Vector2i.RIGHT
	w.Entities.soil_at(w,bank).moisture=85
	w.Entities.soil_at(w,dry).moisture=0
	var rock:=material+Vector2i.UP
	var cave:Dictionary=w.caves[w.Caves.MOUNTAIN_ID]
	var entrance:=bank
	if kind=="quench":
		cave.portals[0].surface=w.xy(entrance)
		w.add_resource("rock:transport_fixture","rock",rock,80)
		w.Entities.make(w,w.resources["rock:transport_fixture"],true)
		w._rebuild_geometry()
	var cave_node:=w.AmbientTransport.cave_key(w,cave.id,w.pos(cave.portals[0].inside))
	var air_node:=w.AmbientTransport.air_key(w,material)
	var before_health:float=tree.get("environment",{}).get("health",0.0)
	var before_meat:int=source.get("meat",{}).get("initial_g",0)
	for i in range(160):
		w.advance_realtime(Motor.DT)
		if w.events.any(func(e):return e.kind=="skill_material_contact" and e.uid==a.uid): break
	var found:=w.events.filter(func(e):return e.kind=="skill_material_contact" and e.uid==a.uid)
	check(not found.is_empty(),kind+" actual paid sweep contacts material")
	if found.is_empty(): return
	var d:Dictionary=found[0].data
	check(d.kind==kind and d.energy>0 and d.share==100 and d.after<d.before if kind not in ["freeze_water","contaminate_water"] else d.kind==kind and d.after>w.minute,kind+" finite reaction")
	check(releases(w).any(func(e):return e.uid==a.uid and e.data.move=="SHADOWBALL" and Stamina.valid_cost(e.data,"SHADOWBALL")),kind+" native SP debit")
	check(b.hp==hp,kind+" stops carrier before target")
	if kind=="scorch":
		check(tree.environment.health<before_health and tree.environment.health>0,"actual tree health changes")
	elif kind=="scorch_meat":
		check(source.meat.spoiled_g>0 and source.meat.initial_g==before_meat and source.meat.lots[0].g+source.meat.spoiled_g==before_meat,"existing source grams conserved")
	else:
		check(pond.stock==stock_before,"water mass unchanged by energy dissipation")
		if kind=="freeze_water":
			check(w.Entities.frozen_at(w,material) and not w.Entities.liquid_at(w,material),"actual frozen liquid contact gate")
			check(w.Entities.water_current(w,material)==Vector2.ZERO,"frozen surface no liquid flow")
		elif kind=="contaminate_water":
			check(w.Entities.liquid_at(w,material) and not w.Entities.potable_at(w,material),"contaminated water remains physical but unavailable for drinking")
	check(copy_env(w)!=null,kind+" whole world JSON restore")
	var channel:=w.AmbientTransport.channel(kind)
	if channel!="":
		check(w.AmbientTransport.amount(w,material,channel)==int(d.energy),"real paid contact transferred exact finite "+channel)
		check(w.soil.has(w.key(bank)) and w.soil.has(w.key(dry)),"physical wet and dry soil banks")
		Combat.finish(w,s.id,"interrupted")
		var copy:=copy_env(w); check(copy!=null,"initial residual restores")
		if copy==null: return
		if channel=="heat":
			# Fixture freezes the receiving cell only after an actual paid
			# deposit; the thermal residual itself is never injected.
			var phase:=copy_env(w)
			check(phase!=null,"phase fixture restores paid residual")
			if phase!=null:
				var k:=phase.key(material)
				phase.resources["water:pond"].environment.frozen={k:phase.minute+180}
				var sink:int=phase.totals.get("ambient_heat_sink",0)
				phase.AmbientTransport.react(phase)
				check(phase.Entities.liquid_at(phase,material) and int(phase.totals.ambient_heat_sink)-sink==phase.AmbientTransport.MELT_COST,"finite heat melts real ice and pays latent cost")
				check(copy_env(phase)!=null,"phase reaction restores")
		w.tick(); copy.tick()
		check(w.AmbientTransport.amount(w,bank,channel)>0,"actual five-minute cross-medium transfer "+channel)
		if channel!="heat": check(w.AmbientTransport.amount(w,dry,channel)==0,"dry bank blocks charge or solute")
		var remaining:=0
		for row in w.ambient_energy.values(): remaining+=int(row.get(channel,0))
		check(remaining+int(w.totals.get("ambient_"+channel+"_sink",0))==int(d.energy),"transport and dissipation conserve original paid residual")
		check(pond.stock==stock_before,"transport does not manufacture or consume pond water")
		check(norm(w.snapshot())==norm(copy.snapshot()) and copy_env(w)!=null,"real world tick replay after propagation")
		if channel=="heat":
			check(w.AmbientTransport.node_amount(w,air_node,"heat")>0,"paid heat transfers into air")
			check(w.AmbientTransport.amount(w,rock,"heat")>0,"paid heat transfers into actual solid rock")
			var observed_cave:=false
			for t in range(16):
				w.tick(); copy.tick()
				observed_cave=observed_cave or w.AmbientTransport.node_amount(w,cave_node,"heat")>0
			check(observed_cave,"paid residual travels via real cave entrance into underground air")
			check(norm(w.snapshot())==norm(copy.snapshot()) and copy_env(w)!=null,"cross-medium world replay and save")
			var all_heat:=0
			for row in w.ambient_energy.values(): all_heat+=int(row.get("heat",0))
			check(all_heat+int(w.totals.get("ambient_heat_sink",0))==int(d.energy),"all medium balances conserve paid heat")
		var bad:=w.snapshot()
		bad.ambient_energy.values()[0][channel]+=1
		check(not copy.restore(bad),"forged residual rejected")
		if channel=="heat":
			check(w.AmbientTransport.node_conductance(w,air_node,w.key(material),"charge")==0,"air does not conduct residual charge")
		for t in range(96):
			w.minute+=5; w.Entities.thaw(w)
		check(w.ambient_energy.is_empty() and int(w.totals["ambient_"+channel+"_sink"])==int(d.energy),"finite residual dissipates without multiplying")
	if kind=="freeze_water":
		w.minute=maxi(w.minute,int(d.after)); w.Entities.thaw(w)
		check(w.Entities.liquid_at(w,material),"finite natural thaw restores liquid")
	elif kind=="contaminate_water":
		w.minute=maxi(w.minute,int(d.after)); w.Entities.thaw(w)
		check(w.Entities.potable_at(w,material),"finite dilution restores availability")
func run()->void:
	test_material("FIRE","EMBER","quench")
	
	
	
	
	
	print("SCOPE234_MEDIA_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
