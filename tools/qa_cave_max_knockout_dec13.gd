extends "res://tools/qa_cave_max_wild_dec13.gd"
## One real Adventure chief: trained player's native TACKLE, exact hit proof,
## original finite inventory and real formal snapshot. No fabricated damage.
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	var cave:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="adventure":cave=c;break
	check(not cave.is_empty() and not player.is_empty(),"original Adventure and live human found")
	if cave.is_empty() or player.is_empty():root.remove_child(game);game.free();result();return
	# A trained-player starting condition, using the real individual-level and
	# HP owners. All later skills, energy and damage use original gameplay.
	w.individual.update_level(player,65);player.hp=w.Vitals.maximum(player);player.hp_residual=0.0;player.energy=100.0
	check(stand(game,w.pos(cave.portals[0].surface)) and game.mountain_portal(),"train before entering original mountain Adventure")
	var visited:bool=true
	for goal in cave.expedition.goals:
		if not travel(game,cave,w.pos(goal)):visited=false;break
	check(visited and cave.expedition.get("rewarded",false),"four paid Adventure nodes and first finite crystal reward")
	if not visited:root.remove_child(game);game.free();result();return
	check(travel(game,cave,w.pos(cave.portals[0].inside)) and game.mountain_portal(),"original cave exit confronts its original wild guardian")
	var sid:String=real_guardian_engage(game,cave)
	check(sid!="" and w.duels.has(sid),"original owner creates native hostile wild dynamax session")
	if sid=="":root.remove_child(game);game.free();result();return
	var guard:String=str(cave.expedition.guardian)
	var b:Dictionary=w.animals[guard]
	var form:Dictionary=Special.state(w,b)
	check(form.get("kind","")=="dynamax" and float(form.get("scale",0.0)) in Special.SCALE_OPTIONS,"native geometry approved real Max chief before attack")
	var ordered:Dictionary=w.Realtime.Command.issue_direct(w,player.uid,"move","TACKLE",guard)
	check(ordered.get("ok",false),"trained human starts one legal physical Tackle")
	var accepted:int=int(ordered.get("ok",false))
	for t in range(5000):
		if not w.duels.has(sid):break
		if t>0 and t%70==0:
			var command:Dictionary=w.Realtime.Command.issue_direct(w,player.uid,"move","TACKLE",guard)
			if command.get("ok",false):accepted+=1
		w.Realtime.fixed_step(w)
	var hits:Array=w.events.filter(func(e):return e.kind=="hit" and e.uid==guard and e.data.get("session","")==sid and e.data.get("attacker","")==player.uid)
	var decisive:Array=hits.filter(func(e):return int(e.data.get("hp_after",-1))==0)
	var endings:Array=w.events.filter(func(e):return e.kind=="group_conflict_ended" and e.data.get("session","")==sid and e.data.get("result","")=="knockout")
	if b.hp>0 or endings.is_empty():print("MAX_KNOCKOUT_DIAG ",JSON.stringify({"hero_hp":player.hp,"guard_hp":b.hp,"accepted":accepted,"hits":hits.size(),"last_hit":hits.back() if not hits.is_empty() else {},"endings":endings.slice(-1),"still_fighting":w.duels.has(sid)}))
	check(b.hp<=0 and player.hp>0 and not w.duels.has(sid) and not endings.is_empty() and not decisive.is_empty(),"real Max chief defeated by actual native hits and true knockout receipt")
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	var owned_before:int=bag.quantity("DYNAMAXCANDYXL")
	check(bag.add("DYNAMAXCANDYXL",999-owned_before),"fill the actual finite XL item stack before victory claim")
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	game.native_avatar.sync_view(game)
	check(cave.expedition.get("boss_result","")=="won" and not cave.expedition.get("boss_rewarded",false),"native knockout settles but full original bag defers finite reward")
	var cleared=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(cleared.remove("DYNAMAXCANDYXL",999-owned_before),"original bag removes real space filler")
	w.trainers[w.Trainer.PLAYER].bag=cleared.snapshot()
	game.native_avatar.sync_view(game)
	check(cave.expedition.get("boss_rewarded",false) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("DYNAMAXCANDYXL")==owned_before+1,"one original Adventure boss payout after capacity freed")
	var stock:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	check(game.apply_snapshot(game.snapshot()),"real Max victory, enemy knockout and original inventory survive canonical reload")
	w=game.ecology;cave=w.caves[cave.id]
	check(cave.expedition.get("boss_result","")=="won" and cave.expedition.get("boss_rewarded",false) and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==stock,"saved boss victory remains one-time and stock exact")
	print("CAVE_MAX_KNOCKOUT ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
