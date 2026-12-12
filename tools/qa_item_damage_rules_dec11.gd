extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
const Items=preload("res://runtime/ecology/ecology_skill_items.gd")
const Use=preload("res://runtime/pokemon_item_use.gd")
func make(x:String,y:String,move:String,source_item:String,target_item:String)->Array:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var p:=point(w);var uid:=w.spawn(x,p,"FEMALE",false,[],true);var vid:=w.spawn(y,p+Vector2i(1,0),"FEMALE",false,[],true)
	if uid=="" or vid=="":return []
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[vid]
	for v in [a,b]:
		v.activity="rest";v.energy=99.0;v.hunger=5.0;v.thirst=5.0;v.entertainment=45.0;v.social=25.0;v.stress=0.0;v.size_value=0.0
		var lv:=20 if v.uid==uid else 65
		if int(v.level)<lv:w.individual.add_experience(v,w.individual.Individual.exp_at(lv,str(w.individual.species(v).growth_rate))-int(v.exp))
		v.hp=Vitals.maximum(v);v.hp_residual=0.0
	if not a.moves.any(func(m):return m.id==move):
		var u=w.individual.unit(a);u.learn_move(move);a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	a.held_item=source_item;b.held_item=target_item
	check(P.knows(w,a,P.native_recipe(w,move)),"native learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct control")
	var s:Dictionary={}
	if x==y:s=start(w,a,b)
	else:
		w.Trainer.register(w,w.Trainer.PLAYER,1);w.Trainer.bind(w,a,w.Trainer.PLAYER,"POKEBALL",false)
		if Combat.start(w,a.uid,b.uid,false,w.Trainer.PLAYER):
			var sid:=w.duel_of(a.uid)
			for i in range(20):
				w.advance_realtime(0.8)
				if not w.duels.has(sid):break
				if w.duels[sid].phase=="realtime":s=w.duels[sid];break
	if s.is_empty():return []
	b.status="SLEEP";b.status_turns=3
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var k:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(k):Stamina.ensure(b).cooldowns[k]=Stamina.COOLDOWNS[k]
	return [w,a,b,s]
func restore_kanto(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	return o if o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func release_case(x:String,y:String,move:String,source_item:String,target_item:String,expected:int):
	var f:=make(x,y,move,source_item,target_item);check(not f.is_empty(),"real battle "+move+" "+source_item+" "+target_item)
	if f.is_empty():return
	var w:Model=f[0];var a:Dictionary=f[1];var b:Dictionary=f[2];var s:Dictionary=f[3]
	var prior:=norm(w.snapshot());var old_rng:int=w.rng.state
	RT.damage(w,a,b,P.native_recipe(w,move));w.rng.state=old_rng
	check(norm(w.snapshot())==prior,"damage prediction does not consume or lock items")
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"real move order "+move)
	if not order.ok:return
	var hit:Dictionary={}
	var restore_mid:=false
	for i in range(650):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		if not restore_mid and w.recent_events("rt_move_released").any(func(e):return e.uid==a.uid and e.data.move==move):
			restore_mid=true
			check(a.held_item==source_item and b.held_item==target_item and restore_kanto(w)!=null,"release alone no charge; pending cast restores")
		for e in w.recent_events("hit"):
			if e.data.attacker==a.uid and e.data.move==move:hit=e;break
		if not hit.is_empty():break
	check(not hit.is_empty(),"real swept hit "+move)
	if hit.is_empty():return
	var rows:Array=hit.data.rt.get("item_damage",[])
	var events:=w.recent_events("skill_item_damage")
	check(rows.size()==expected and events.size()==expected,"exact eligible charge count "+str(expected))
	if expected>0:
		for row in rows:
			var v:Dictionary=a if row.role=="source" else b
			check(v.held_item=="" and Items.valid_charge(row),"actual consumed slot "+row.item)
		var bad:=w.events.duplicate(true)
		for e in bad:
			if e.kind=="skill_item_damage":e.data.rule.factor+=0.1;break
		check(not Items.valid_history(w,w.animals,bad),"forged charge rejected")
	else:check(a.held_item==source_item and b.held_item==target_item,"nonmatching items retained")
	check(restore_kanto(w)!=null,"actual post-hit save restore")
	print("CHARGE_CASE ",move," ",JSON.stringify(rows)," ",hit.data.amount)
func choice_case():
	var f:=make("PIKACHU","PIKACHU","QUICKATTACK","CHOICEBAND","")
	check(not f.is_empty(),"real choice battle")
	if f.is_empty():return
	var w:Model=f[0];var a:Dictionary=f[1];var b:Dictionary=f[2];var s:Dictionary=f[3]
	check(Items.damage_factor(a,0,{},w,"power")==1.5 and Items.damage_factor(a,1,{},w,"power")==1.0 and Items.damage_factor(a,0,{},w)==1.0,"physical category multiplier")
	check(RT.Command.issue_direct(w,a.uid,"move","QUICKATTACK",b.uid).ok,"first choice move permitted")
	for i in range(300):
		w.advance_realtime(Motor.DT)
		if s.rt.motors[a.uid].has("item_choice"):break
	var m:Dictionary=s.rt.motors[a.uid]
	check(m.has("item_choice") and m.item_choice.move=="QUICKATTACK" and not RT.native_action_allowed(w,s,a,"THUNDERSHOCK") and RT.native_action_allowed(w,s,a,"QUICKATTACK"),"actual paid release locks subsequent moves")
	check(restore_kanto(w)!=null,"choice lock midcast native save restore")
	var forged:=w.snapshot();forged.duels[s.id].rt.motors[a.uid].item_choice.move="THUNDERSHOCK"
	check(not Items.valid_active(w,forged.duels,forged.events),"forged choice move cannot match paid release")
	var wrong:=RT.Command.issue_direct(w,a.uid,"move","THUNDERSHOCK",b.uid)
	check(not wrong.ok and wrong.reason=="held_item_restricted","command refuses incompatible choice before queue")
	Items.swap(a,b,w)
	check(a.held_item=="" and not m.has("item_choice") and RT.native_action_allowed(w,s,a,"THUNDERSHOCK"),"real ownership swap clears prior lock")
func multi_case():
	var f:=make("MACHOP","MACHOP","DUALCHOP","DRAGONGEM","")
	check(not f.is_empty(),"actual multi-hit gem battle")
	if f.is_empty():return
	var w:Model=f[0];var a:Dictionary=f[1];var b:Dictionary=f[2];var s:Dictionary=f[3]
	check(RT.Command.issue_direct(w,a.uid,"move","DUALCHOP",b.uid).ok,"multi-hit order")
	var rows:Array=[]
	for i in range(650):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		rows=w.recent_events("hit").filter(func(e):return e.data.attacker==a.uid and e.data.move=="DUALCHOP")
		if rows.size()>=2:break
	check(rows.size()==2,"two actual strikes of the same paid cast")
	if rows.size()!=2:return
	var first:Array=rows[0].data.rt.get("item_damage",[]);var second:Array=rows[1].data.rt.get("item_damage",[])
	check(first.size()==1 and second.size()==1 and not first[0].reused and second[0].reused and first[0].factor==second[0].factor and rows[0].data.rt.attack==rows[1].data.rt.attack and a.held_item=="" and w.recent_events("skill_item_damage").size()==1,"same paid cast retains bonus without repeated debit")
	check(Items.recycle_offer(w,s,a).get("item")=="DRAGONGEM","recycle uses actual consumed gem receipt")
	check(restore_kanto(w)!=null,"multi-hit gem state restore")
func mixed_case():
	var f:=make("CHARMANDER","BULBASAUR","EMBER","FIREGEM","OCCABERRY")
	check(not f.is_empty(),"real mixed damage fixture")
	if f.is_empty():return
	var w:Model=f[0];var a:Dictionary=f[1];var b:Dictionary=f[2]
	var p:=P.native_recipe(w,"EMBER");p.mix={"FIRE":50,"WATER":50}
	var before:=norm(w.snapshot())
	var offers:=Items.damage_offer(w,a,b,p,w.individual.catalog.get_record("moves","EMBER"),{})
	check(offers.size()==2 and offers.all(func(row):return row.share==50.0 and row.type=="FIRE" and Items.valid_charge(row)),"mixed energy offer only matching component")
	var fire:=P.weighted_multiplier(w,a,b,p,{"WATER":0.0})
	var water:=P.weighted_multiplier(w,a,b,p,{"FIRE":0.0})
	var combined:=P.weighted_multiplier(w,a,b,p,{"FIRE":0.65})
	check(fire>water and is_equal_approx(combined,fire*0.65+water) and norm(w.snapshot())==before,"actual type contribution weighting leaves unrelated component unchanged")
func run():
	var src:=0;var dst:=0
	for id in Use.held_rules:
		var r:Dictionary=Use.held_rule(id).get("damage_charge",{})
		if r.get("role")=="source":src+=1
		if r.get("role")=="target":dst+=1
	check(src==18 and dst==18,"all source-defined charge types")
	var w:=fixture();w.individual.load_kanto()
	check(Use.held_rules.keys().all(func(id):return w.individual.catalog.has_record("items",id)),"all configured held items have real catalog records")
	release_case("CHARMANDER","BULBASAUR","EMBER","FIREGEM","OCCABERRY",2)
	release_case("CHARMANDER","SQUIRTLE","EMBER","WATERGEM","OCCABERRY",0)
	release_case("PIKACHU","PIKACHU","QUICKATTACK","NORMALGEM","CHILANBERRY",2)
	choice_case()
	multi_case()
	mixed_case()
	print("ITEM_DAMAGE_RULE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"held_rules":Use.held_rules.size()}))
	quit(0 if failures.is_empty() else 1)

