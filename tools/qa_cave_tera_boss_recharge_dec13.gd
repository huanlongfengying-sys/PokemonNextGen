extends "res://tools/qa_cave_expeditions_dec13.gd"
## Single in-memory formal scene, original Caves motor, original Trainer bag,
## original SpecialBattle wild form and cave-crystal charging contracts.
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g);var c:Dictionary={}
	check(w!=null and w.initialized and not a.is_empty(),"formal world native actor owns cave and Tera charge")
	if a.is_empty():root.remove_child(g);g.free();result();return
	for site in w.caves.values():
		if X.mode(site)=="tera":c=site;break
	check(not c.is_empty(),"actual Kanto Tera mountain cave available")
	if c.is_empty():root.remove_child(g);g.free();result();return
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"real portal entry and original cave actor")
	var explored:bool=true
	for target in c.expedition.goals:
		if not travel(g,c,w.pos(target)):explored=false;break
	check(explored and c.expedition.get("rewarded",false) and Special.has_orb(w,w.Trainer.PLAYER),"physically reached real claimed crystal with real Orb in trainer bag")
	if not explored or not c.expedition.get("rewarded",false):root.remove_child(g);g.free();result();return
	var crystal:Vector2i=w.pos(c.expedition.goals.back())
	var retreat:Array=w.Caves.path(c,crystal,w.pos(c.portals[0].inside),w.Caves.required_width(a))
	check(retreat.size()>1 and travel(g,c,w.pos(retreat[1])),"walk one genuine paid step away from Tera crystal")
	a.tera_orb_spent=true
	var spent_energy:float=a.energy
	var forbidden:Dictionary=Special.recharge(w,w.Trainer.PLAYER)
	check(not forbidden.get("ok",false) and not Special.charged(w,w.Trainer.PLAYER) and is_equal_approx(a.energy,spent_energy),"off-crystal recharge rejected without charging or stamina payment")
	check(travel(g,c,crystal),"return through native cave motor onto the actual consumed crystal")
	var before:float=a.energy
	var recharge:Dictionary=Special.recharge(w,w.Trainer.PLAYER)
	check(recharge.get("ok",false) and Special.charged(w,w.Trainer.PLAYER) and not a.has("tera_orb_spent") and is_equal_approx(before-a.energy,5.0),"SpecialBattle.recharge pays exactly five energy and clears real avatar spent flag")
	check(w.recent_events("tera_orb_recharged").any(func(e):return e.uid==a.uid and e.data.get("source","")==c.id),"recharge receipt identifies the actual original cave source")
	check(g.apply_snapshot(g.snapshot()),"native crystal recharge and canonical cave restore")
	w=g.ecology;a=g.native_avatar.body(g);c=w.caves[c.id]
	check(Special.charged(w,w.Trainer.PLAYER) and not a.get("tera_orb_spent",false),"recharged Orb state persists after actual formal snapshot")
	check(travel(g,c,w.pos(c.portals[0].inside)) and g.mountain_portal(),"return from crystal enters original surface guardian confrontation")
	var sid:String=w.duel_of(a.uid);var guardian_id:String=c.expedition.get("guardian","")
	check(sid!="" and w.duels.has(sid) and guardian_id in w.duels[sid].ids,"real native hostile session owns its wild guardian")
	if sid=="":root.remove_child(g);g.free();result();return
	var guardian:Dictionary=w.animals[guardian_id]
	var active:Dictionary=Special.state(w,guardian)
	var actual_type:String=str(active.get("type",""))
	check(active.get("kind","")=="tera" and actual_type in Special.TERA_TYPES and c.expedition.get("boss_tera_type","")==actual_type,"real guardian activates wild Tera inside original realtime duel")
	check(w.recent_events("cave_expedition_boss_tera").any(func(e):return e.uid==guardian_id and e.data.get("session","")==sid and e.data.get("type","")==actual_type),"successful wild activation has original session and actual type receipt")
	check(g.apply_snapshot(g.snapshot()),"native wild crystallized battle restores without losing session")
	w=g.ecology;a=g.native_avatar.body(g);c=w.caves[c.id];guardian=w.animals[guardian_id]
	check(w.duel_of(a.uid)==sid and Special.state(w,guardian).get("type","")==actual_type and c.expedition.get("boss_tera_type","")==actual_type,"restored live wild guardian retains original Tera form and type")
	var b=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(b.add("MASTERBALL"),"test stocks one legitimate catalog Master Ball")
	w.trainers[w.Trainer.PLAYER].bag=b.snapshot()
	var caught:Dictionary=w.Trainer.throw_ball(w,w.Trainer.PLAYER,w.pos(a.cell),guardian_id,"MASTERBALL")
	check(caught.get("ok",false) and caught.get("caught",false) and w.Trainer.owned(guardian,w.Trainer.PLAYER),"native capture succeeds while guardian was crystallized")
	g.native_avatar.sync_view(g)
	var shard:String=actual_type+"TERASHARD"
	var matching:int=2+(3 if actual_type=="ROCK" else 0)
	check(c.expedition.get("boss_result","")=="caught" and c.expedition.get("boss_rewarded",false),"native captured guardian settles exact cave encounter")
	check(Special.shard_type(w,shard)==actual_type and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(shard)==matching,"boss pays two real matching Tera-type shards, preserving original rock crystal stock")
	var paid:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	for i in range(3):g.native_avatar.sync_view(g)
	check(w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==paid and X.valid(c),"Tera guardian capture never repeats its shard payout")
	check(g.apply_snapshot(g.snapshot()),"captured guardian, Tera type and paid reward restore in canonical journal")
	w=g.ecology;c=w.caves[c.id]
	check(c.expedition.get("boss_tera_type","")==actual_type and c.expedition.get("boss_rewarded",false) and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==paid,"actual Tera outcome survives reloading player and guardian identity")
	print("CAVE_TERA_WILD_RECHARGE ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
