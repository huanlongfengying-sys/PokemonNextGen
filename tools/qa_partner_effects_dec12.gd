extends "res://tools/qa_ecology_realtime_tackle.gd"
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const Ability=preload("res://runtime/ecology/ecology_ability_effects.gd")
func specimen(w,p:Vector2i,species:String,ability:String)->Dictionary:
	var uid:String=w.spawn(species,p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	a.ability=ability;a.size_value=0.25;a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.stress=0.0
	return a
func count_damage(w,a:Dictionary,b:Dictionary,recipe:Dictionary,ability:String)->int:
	a.ability=ability
	var seed:int=w.rng.state
	var amount:=RT.damage(w,a,b,recipe)
	w.rng.state=seed
	return amount
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var p:=point(w)
	var a:=specimen(w,p,"MRMIME","FILTER")
	var b:=specimen(w,p+Vector2i.RIGHT*2,"CATERPIE","SHIELDDUST")
	check(not a.is_empty() and not b.is_empty(),"real species with legal hidden ability")
	if a.is_empty() or b.is_empty():quit(1);return
	var recipe:Dictionary=RT.Program.native_recipe(w,"TACKLE")
	var ordinary:=count_damage(w,a,b,recipe,"FILTER")
	var boosted:=count_damage(w,a,b,recipe,"TECHNICIAN")
	check(boosted>ordinary,"native damage formula actually uses hidden Technician")
	a.ability="TECHNICIAN"
	var d:=specimen(w,p+Vector2i.DOWN*2,"DRAGONITE","MULTISCALE")
	if not d.is_empty():
		d.hp=Vitals.maximum(d);d.hp_residual=0.0
		var seed:int=w.rng.state;var protected:=RT.damage(w,a,d,recipe);w.rng.state=seed
		d.ability="INNERFOCUS";var unprotected:=RT.damage(w,a,d,recipe);w.rng.state=seed
		check(protected<unprotected and abs(protected*2-unprotected)<=2,"hidden Multiscale modifies actual final damage")
		d.ability="MULTISCALE";d.hp-=1
		check(RT.damage(w,a,d,recipe)==unprotected,"Multiscale ends immediately when wounded")
	var c:=specimen(w,p+Vector2i.RIGHT*3,"DRATINI","MARVELSCALE")
	if not c.is_empty():
		var def:=RT.effective_stat(w,c,"DEFENSE")
		c.status="POISON";c.status_turns=12
		check(is_equal_approx(RT.effective_stat(w,c,"DEFENSE"),def*1.5),"hidden Marvel Scale changes native defense")
	var e:=specimen(w,p+Vector2i(3,2),"ABRA","MAGICGUARD")
	if not e.is_empty():
		e.status="POISON";e.status_turns=12;var hp:int=e.hp
		RT.StatusSkill.tick(w,e)
		check(e.hp==hp and e.status_turns==11,"Magic Guard prevents actual poison damage but status remains")
	check(Ability.weather_delta("RAINDISH","rain",0)==6.25 and Ability.weather_delta("ICEBODY","hail",-6.25)==6.25 and Ability.weather_delta("SOLARPOWER","sun",0)==-12.5,"weather pulse rules")
	# Use actual original UID and party transaction, not a copied actor.
	var owner:String=w.Trainer.PLAYER
	check(w.Trainer.register(w,owner,10),"register trainer")
	w.Trainer.bind(w,b,owner,"POKEBALL",false)
	for i in range(80):
		w.minute+=180
		Partner.note(w,b,owner,"food")
	check(w.Trainer.relation(b,owner).trust==36 and Partner.specialties(b,owner).is_empty(),"food alone cannot unlock advanced bond")
	# Controlled completed-receipt history, used to test behavior projection.
	for i in range(5):
		w.minute+=60;Partner.note(w,b,owner,"victory")
	for i in range(3):
		Partner.note(w,b,owner,"resolve")
	check(Partner.order_factor(b,owner,"move")==0.85 and is_equal_approx(Partner.order_factor(b,owner,"guard"),0.7225),"earned specialties affect order judgment")
	for i in range(10):Partner.note(w,b,owner,"training")
	if not b.has("birth_aptitude"):b.birth_aptitude={"learning":50,"energy":50,"reaction":50,"fertility":50}
	b.birth_aptitude.learning=90
	check(Partner.training_gain(b,owner)==3,"high talent and experienced training compound within native EV cap")
	var here:=w.pos(b.cell)
	var identity:Array=[b.uid,b.personal_id,b.iv.duplicate(true),b.birth_aptitude.duplicate(true),b.partner_story.duplicate(true)]
	check(not w.Trainer.release_to_wild(w,owner,Vector2i(-1,-1),b.uid),"remote release refused")
	check(w.Trainer.release_to_wild(w,owner,here,b.uid),"real permanent release")
	check(b.custody=="wild" and w.Trainer.team(w,owner).is_empty() and identity==[b.uid,b.personal_id,b.iv,b.birth_aptitude,b.partner_story],"release preserves body, genes, and memories")
	check(not w.individual.migrate(b,false).is_empty(),"released actor canonical schema")
	w.Trainer.bind(w,b,owner,"POKEBALL",false)
	check(Partner.count(b,owner,"victory")==5 and Partner.count(b,owner,"joined")==1,"reunion retains prior growth instead of rerolling")
	test_contact_ability()
	print("PARTNER_EFFECTS ",checks," failures=",failures," damage=",ordinary,"/",boosted)
	quit(0 if failures.is_empty() else 1)
func test_contact_ability()->void:
	var triggered:=false
	for attempt in range(6):
		var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto();w.rng.seed=9000+attempt
		var p:=point(w)
		var a:=add_actor(w,p,0.25)
		var b:=specimen(w,p+Vector2i.RIGHT,"PIKACHU","STATIC")
		if a.is_empty() or b.is_empty():continue
		for actor in [a,b]:
			var unit=w.individual.unit(actor);unit.learn_move("TACKLE",0);actor.merge(unit.state,true)
			actor.moves=[{"id":"TACKLE","pp":35,"pp_ups":0}]
			actor.entertainment=45.0;actor.social=25.0;actor.sleep_pressure=0.0;actor.nature="JOLLY"
		a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
		var owner:String=w.Trainer.PLAYER
		w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
		if not Combat.start(w,a.uid,b.uid,false,owner):
			print("CONTACT_ADMISSION ",Combat.trainer_challenge_ready(w,a),"/",Combat.trainer_challenge_ready(w,b));continue
		var sid:String=w.duel_of(a.uid)
		for i in range(1600):
			if not w.duels.has(sid):break
			w.advance_realtime(Motor.DT)
			var receipts:Array=w.events.filter(func(e):return e.kind=="ability_contact_status" and e.uid==a.uid)
			if receipts.is_empty():continue
			var receipt:Dictionary=receipts.back()
			var prior:Array=w.events.filter(func(e):return e.kind=="hit" and e.data.get("serial",-1)==receipt.data.hit)
			triggered=not prior.is_empty() and a.status=="PARALYSIS"
			check(triggered,"native actual contact triggers Static against a non-electric target")
			check(Ability.valid_contact_receipt(w,w.animals,receipt,prior[0] if not prior.is_empty() else {}),"actual hit witness validates ability receipt")
			break
		if triggered:break
		print("CONTACT_ATTEMPT ",attempt," hits=",hits(w).size())
	check(triggered,"contact ability exercised in real engine")
