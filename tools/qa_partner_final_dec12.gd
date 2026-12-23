extends "res://tools/qa_ecology_realtime_tackle.gd"
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const Ability=preload("res://runtime/ecology/ecology_ability_effects.gd")
func make(w,p:Vector2i,sp:String,id:String,move:String)->Dictionary:
	var uid:String=w.spawn(sp,p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	a.ability=id;a.size_value=0.25;a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.stress=0.0;a.sleep_pressure=0.0;a.social=25.0;a.entertainment=45.0;a.nature="JOLLY"
	var u=w.individual.unit(a);u.learn_move(move,0);a.merge(u.state,true)
	var slot:Dictionary=RT.pp_entry(a,move)
	if not slot.is_empty():a.moves=[slot.duplicate(true)]
	return a
func run()->void:
	var w:=fixture();w.individual.load_kanto();w.continuous_ground_enabled=true
	var p:=point(w)
	var a:=add_actor(w,p,0.25)
	var owner:String=w.Trainer.PLAYER;var other:="trainer:qa_second"
	w.Trainer.register(w,owner,10);w.Trainer.register(w,other,10)
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	for i in range(5):
		w.minute+=60;Partner.note(w,a,owner,"victory","first")
	check(w.Trainer.release_to_wild(w,owner,p,a.uid),"physical release first trainer")
	w.Trainer.bind(w,a,other,"POKEBALL",false)
	Partner.note(w,a,other,"victory","second")
	check(Partner.count(a,owner,"victory")==5 and Partner.count(a,other,"victory")==1,"distinct trainer experience ledger")
	check(w.Trainer.release_to_wild(w,other,p,a.uid),"physical release second trainer")
	w.Trainer.bind(w,a,owner,"POKEBALL",false)
	Partner.note(w,a,owner,"victory","reunion")
	check(Partner.count(a,owner,"victory")==6 and Partner.count(a,other,"victory")==1 and Partner.count(a,owner,"joined")==1,"reunion retains first owner history")
	var restored:Dictionary=w.individual.migrate(JSON.parse_string(JSON.stringify(a)),false)
	check(not restored.is_empty() and Partner.count(restored,owner,"victory")==6 and Partner.count(restored,other,"victory")==1,"multi-owner canonical serialization")
	var berry:=make(w,p+Vector2i.RIGHT*2,"EXEGGCUTE","HARVEST","TACKLE")
	if not berry.is_empty():
		berry.held_item="CHERIBERRY";berry.status="PARALYSIS";berry.status_turns=6
		w.minute=720
		RT.Items.consume(w,berry,berry,"CHERIBERRY","status",0,"")
		check(berry.held_item=="" and berry.status=="NONE","actual original berry consumed")
		var recovered:=false
		for i in range(20):
			w.minute+=15
			if RT.Items.harvest(w,berry):recovered=true;break
		check(recovered and berry.held_item=="CHERIBERRY","Harvest restores consumed berry")
		if recovered:
			berry.held_item=""
			check(not RT.Items.harvest(w,berry),"Harvest cannot reuse same consumption receipt")
	else:check(false,"Exeggcute spawn")
	var n:=make(w,p+Vector2i(2,2),"NIDOKING","SHEERFORCE","POISONJAB")
	if not n.is_empty():
		check(Ability.sheer_force_move(w,"POISONJAB") and is_equal_approx(Ability.power(w,n,80,"POISONJAB"),104),"Sheer Force qualifying power and same secondary gate")
		check(not Ability.sheer_force_move(w,"TACKLE"),"plain Tackle does not gain power")
	else:check(false,"Nidoking spawn")
	var rod:=make(w,p+Vector2i(3,2),"PIKACHU","LIGHTNINGROD","THUNDERSHOCK")
	if not rod.is_empty():
		check(Combat.effectiveness(w,a,rod,"ELECTRIC")==0 and Combat.effectiveness(w,a,rod,"NORMAL")>0,"Lightning Rod only absorbs matching element")
	else:check(false,"Pikachu spawn")
	test_imposter()
	print("PARTNER_FINAL ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_imposter()->void:
	var w:=fixture();w.individual.load_kanto();w.continuous_ground_enabled=true
	w.minute=60
	var p:=point(w)
	var a:=make(w,p,"DITTO","IMPOSTER","TRANSFORM")
	var b:=make(w,p+Vector2i.RIGHT,"RATTATA","GUTS","QUICKATTACK")
	check(not a.is_empty() and not b.is_empty(),"real Ditto and grounded opponent")
	if a.is_empty() or b.is_empty():return
	var owner:String=w.Trainer.PLAYER
	w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var original:=norm([a.uid,a.species_id,a.ability,a.iv,a.ev,a.moves])
	var started:=Combat.start(w,a.uid,b.uid,false,owner)
	if not started:print("IMPOSTER_ADMISSION ",Combat.trainer_challenge_ready(w,a),"/",Combat.trainer_challenge_ready(w,b)," active=",w.Climate.active(w,a),"/",w.Climate.active(w,b))
	check(started,"physical Ditto duel admitted")
	if not started:return
	var sid:String=w.duel_of(a.uid)
	for i in range(600):
		if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
		w.advance_realtime(Motor.DT)
	check(a.has("battle_transform") and a.battle_transform.attack==0 and a.battle_transform.species=="RATTATA","Imposter uses native battle entry projection without SP")
	check(norm([a.uid,a.species_id,a.ability,a.iv,a.ev,a.moves])==original,"Imposter does not overwrite identity")
	if w.duels.has(sid):Combat.finish(w,sid,"interrupted")
	check(not a.has("battle_transform"),"projection removed on finish")
