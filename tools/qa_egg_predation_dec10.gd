extends "res://tools/qa_habitat_migration_dec09.gd"
func run():
	var w:=S.create_at_epoch("7,5",720*96)
	if w==null:quit(2);return
	var start:=Vector2i(-1,-1)
	for y in range(8,w.map_height-8):
		for x in range(8,w.map_width-8):
			var p:=Vector2i(x,y)
			if [p,p+Vector2i.RIGHT,p+Vector2i(2,0),p+Vector2i(4,0)].all(func(q):return w.walkable(q) and w.SpatialMotion.player_clear(w,q,q)):
				start=p;break
		if start.x>=0:break
	ck(start.x>=0,"real legal terrain")
	if start.x<0:quit(1);return
	var aid:String=w.spawn("PIDGEY",start,"MALE",false,[],true)
	var bid:String=w.spawn("CATERPIE",start+Vector2i(2,0),"FEMALE",false,[],true)
	var cid:String=w.spawn("CATERPIE",start+Vector2i(4,0),"MALE",false,[],true)
	var eid:String=w.spawn("CATERPIE",start+Vector2i.RIGHT,"FEMALE",true,[bid,cid],true)
	ck(aid!="" and bid!="" and cid!="" and eid!="","real native hunter parents and fertilized egg")
	if aid=="" or bid=="" or cid=="" or eid=="":quit(1);return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid];var c:Dictionary=w.animals[cid];var e:Dictionary=w.animals[eid]
	a.hunger=85.0;a.energy=100.0;a.thirst=0.0;a.bird_hunt_retry=0
	b.energy=95.0;b.hunger=0.0;b.hp=w.Vitals.maximum(b)
	c.energy=95.0;c.hunger=0.0
	var before_risk:Dictionary=w.Birds.hunt_value(w,a,b,2.0)
	w.Reproduction.finish(w,b,c,3)
	var after_risk:Dictionary=w.Birds.hunt_value(w,a,b,2.0)
	ck(b.energy<95.0 and b.hunger>0.0 and after_risk.injury<before_risk.injury,"paid postpartum fatigue reduces prey counterattack estimate")
	ck(w.Profiles.egg_food(a,e) and not w.Profiles.egg_food(b,e),"egg prey respects actual diet, not family protection")
	var large:Dictionary={"uid":"test:large","species_id":"AERODACTYL","size_value":1.0}
	var small:Dictionary={"uid":"test:small","species_id":"AERODACTYL","size_value":0.0}
	ck(w.Profiles.prey_for(large,small) and w.Meat.edible(large,small),"same-species size-compatible carnivore target and carcass admitted")
	ck(not w.Profiles.prey_for(large,large),"self predation rejected")
	ck(w.Profiles.prey_for(large,{"uid":"test:pupa","species_id":"METAPOD","size_value":0.5}),"immobile organic pupa no longer excluded by diet policy")
	var base:Dictionary=w.snapshot()
	var s:Dictionary=base.duplicate(true);var ledger:=C.Ledger.new(s,"7,5")
	var idx:=C.index(s);idx.members_by_sector={C.key(C.sector(ledger.pos(e.cell))):[eid]}
	var hunter:Dictionary=s.animals[aid];var egg:Dictionary=s.animals[eid]
	var ok:=C.hunt(s,ledger,hunter,{},idx)
	ck(ok and not egg.alive and hunter.hunger<85.0 and int(s.totals.get("egg_eaten",0))==1,"remote hunt consumes original egg once")
	ck(not w.Meat.consume_egg(ledger,hunter,egg) and int(s.totals.get("egg_eaten",0))==1,"duplicate egg intake rejected")
	ck(not egg.has("meat") and egg.get("predation_consumed",false),"no duplicate adult meat")
	ck(S.restore_native("7,5",JSON.parse_string(JSON.stringify(s)))!=null,"remote consumed egg restores")
	ck(w.Meat.egg_contact(w,a,e),"native physical contact")
	ck(w.Meat.forage_egg(w,a) and not e.alive and a.hunger<85.0 and int(w.totals.get("egg_eaten",0))==1,"native autonomous food decision consumes egg")
	ck(S.restore_native("7,5",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native consumed egg restores")
	print("EGG_PREDATION_QA ",JSON.stringify({"checks":checks,"failures":failures,"remote_hunger":hunter.hunger,"native_hunger":a.hunger,"egg_grams":w.totals.get("egg_eaten_g",0),"mother_energy":b.energy}))
	quit(0 if failures.is_empty() else 1)
