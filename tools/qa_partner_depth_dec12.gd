extends "res://tools/qa_ecology_realtime_tackle.gd"
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const Field=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func give(w,id:String,n:int)->bool:
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag==null or not bag.add(id,n):return false
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot();return true
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var at:=point(w)
	var owner:String=w.Trainer.PLAYER
	check(w.Trainer.register(w,owner,10),"real trainer and bag")
	var a:=add_actor(w,at+Vector2i.RIGHT*2,0.995)
	a.birth_aptitude={"learning":95,"energy":50,"reaction":90,"fertility":50}
	a.iv.ATTACK=31;a.iv.SPEED=31
	var rare:=Partner.appraisal(w,a)
	check("极大体型" in rare and "学习天赋 95" in rare and "2项满个体值" in rare,"appraisal reads native genes and IV")
	var f=Field.new()
	var leads:Array=f.scan(w,at)
	check(leads.any(func(row):return row.kind=="talented" and row.id==a.uid),"visible rare individual in real fieldwork")
	var old_size:float=a.size_value;a.size_value=0.5
	check(Partner.visible_clue(a)=="" and not f.scan(w,at).any(func(row):return row.kind=="talented" and row.id==a.uid),"hidden potential alone does not reveal position")
	a.size_value=old_size
	var uid:String=a.uid;var identity:Array=[a.personal_id,a.iv.duplicate(true),a.birth_aptitude.duplicate(true),a.size_value,a.ability]
	check(give(w,"MASTERBALL",1),"native master ball fixture")
	var token:Dictionary=w.Trainer.begin_throw(w,owner,at,uid,"MASTERBALL")
	var hit:Dictionary=w.Trainer.ball_contact(w,token,token.origin,token.aim) if token.ok else {}
	var caught:Dictionary=w.Trainer.settle_throw(w,token,hit.get("uid","")==uid,false) if token.ok else {}
	check(caught.get("caught",false) and w.Trainer.contained(a),"physical ball capture succeeds")
	if not caught.get("caught",false):print("CAPTURE_DEBUG ",token," ",hit);quit(1);return
	check(w.Trainer.bag(w,owner).quantity("MASTERBALL")==0 and identity==[a.personal_id,a.iv,a.birth_aptitude,a.size_value,a.ability],"paid capture preserves rare identity")
	check(Partner.count(a,owner,"joined")==1 and w.Trainer.relation(a,owner).trust==0,"capture records origin but does not buy trust")
	check(w.Trainer.release_actor(w,owner,at,uid),"native release")
	var here:=w.pos(a.cell)
	var p:=here+Vector2i.LEFT
	if not w.Trainer.physical_contact(w,p,a,3):p=at
	check(w.Trainer.greet(w,owner,p,uid),"actual companionship within contact")
	var trust:int=w.Trainer.relation(a,owner).trust
	check(not w.Trainer.greet(w,owner,p,uid) and w.Trainer.relation(a,owner).trust==trust,"repeat companionship cannot farm")
	check(not w.Trainer.greet(w,owner,Vector2i(-1,-1),uid),"remote companionship rejected")
	check(give(w,"POTION",2),"native medicine inventory")
	a.hp=maxi(1,Vitals.maximum(a)/2)
	var hp:int=a.hp
	check(w.Trainer.use_party_item(w,owner,uid,"POTION").ok and a.hp>hp and Partner.count(a,owner,"care")==1,"real medicine and bond receipt")
	var remaining:int=w.Trainer.bag(w,owner).quantity("POTION")
	a.hp=Vitals.maximum(a);a.hp_residual=0.0
	check(not w.Trainer.use_party_item(w,owner,uid,"POTION").ok and w.Trainer.bag(w,owner).quantity("POTION")==remaining and Partner.count(a,owner,"care")==1,"no-effect item neither pays nor bonds")
	check(give(w,"ORANBERRY",1),"native berry inventory")
	a.hunger=70.0;var hungry:float=a.hunger
	check(w.Entities.Berries.feed_from_bag(w,"ORANBERRY",uid,owner) and a.hunger<hungry and Partner.count(a,owner,"food")==1 and w.Trainer.bag(w,owner).quantity("ORANBERRY")==0,"actual food and conserved inventory")
	check(not w.Entities.Berries.feed_from_bag(w,"ORANBERRY",uid,owner) and Partner.count(a,owner,"food")==1,"missing food cannot bond")
	var history:Dictionary=a.partner_story.duplicate(true)
	for i in range(40):w.Relations.remember(a,{"kind":"ordinary_fixture","minute":w.minute,"data":{}})
	check(a.partner_story==history and a.memories.size()==w.Relations.MEMORY_LIMIT,"shared milestones survive bounded short-term memory")
	var restored:=w.individual.migrate(JSON.parse_string(JSON.stringify(a)),false)
	check(Partner.valid(a) and not restored.is_empty() and norm(restored.get("partner_story",{}))==norm(history),"individual canonical restore preserves story")
	var forged:=a.duplicate(true);forged.partner_story.company.count=-1
	check(w.individual.migrate(forged,false).is_empty(),"invalid story rejected")
	# Native engine combat. The weak opponent and trust are controlled
	# fixtures; the hit, payment, finish and bond receipt must be real.
	a.energy=98.0;a.hunger=5.0;a.thirst=5.0;a.stress=0.0;a.activity="rest"
	var b:=add_actor(w,here+Vector2i.RIGHT*2,0.1)
	b.hp=Vitals.maximum(b);b.hp_residual=0.0;b.activity="rest";b.energy=98.0;b.stress=0.0
	a.hp=Vitals.maximum(a);a.hp_residual=0.0
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var started:=Combat.start(w,uid,b.uid,false,owner)
	check(started,"native trainer battle admitted")
	if started:
		var sid:String=w.duel_of(uid)
		for i in range(600):
			if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
			w.advance_realtime(Motor.DT)
		b.hp=1;b.hp_residual=0.0
		for i in range(1800):
			if not w.duels.has(sid):break
			w.advance_realtime(Motor.DT)
		check(not w.duels.has(sid) and b.hp==0 and Partner.count(a,owner,"victory")==1,"actual battle victory grants one shared milestone")
		var victories:=Partner.count(a,owner,"victory")
		Combat.finish(w,sid,"knockout")
		check(Partner.count(a,owner,"victory")==victories,"same battle cannot reward twice")
	print("PARTNER_DEPTH ",checks," failures=",failures," history=",JSON.stringify(a.get("partner_story",{})))
	quit(0 if failures.is_empty() else 1)
