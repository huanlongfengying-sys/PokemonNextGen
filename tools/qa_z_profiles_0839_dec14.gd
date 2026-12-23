extends "res://tools/qa_special_elements_dec14.gd"
const V=preload("res://runtime/ecology/ecology_battle_vfx.gd")
func find_fx(view,kind:String,move:String)->Node2D:
	for n in view.visual_transients:
		if is_instance_valid(n) and not n.is_queued_for_deletion() and n.get_meta("special_receipt","")==kind and n.get_meta("exclusive_move","")==move and n.has_node("BattleVFX"):return n
	return null
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var owner:String=w.Trainer.PLAYER
	var atlas=g.ecology_view.animator.skill_atlas
	var seen:Dictionary={}
	var all_assets:=true
	for id in Special.ZData.CRYSTALS:
		var move:String=Special.ZData.CRYSTALS[id].move
		var profile:Array=V.Z_ART.get(move,[])
		if profile.size()!=7 or atlas.frame(profile[0],0)==null or atlas.frame(profile[2],8)==null or seen.has(str(profile)):all_assets=false;print("PROFILE_MISSING ",move);continue
		seen[str(profile)]=move
	check(all_assets and seen.size()==35,"35 distinct original-cell profiles decode; future species not admitted by visual data")
	var den:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax":den=c;break
	if den.is_empty():check(false,"legal native test region");result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	if not stand(g,mouth) or not g.mountain_portal() or not g.mountain_portal():check(false,"legal native portal");result();return
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	if cells.size()<2:check(false,"native field");result();return
	w.minute=720
	var baseline:Dictionary=g.snapshot()
	var cases:Array=[
		["NORMAL","RATTATA","TACKLE"],["FIGHTING","HITMONCHAN","VACUUMWAVE"],["FLYING","PIDGEY","GUST"],
		["POISON","WEEZING","SMOG"],["GROUND","CUBONE","MUDSLAP"],["ROCK","GEODUDE","ROCKTHROW"],
		["BUG","VENONAT","BUGBUZZ"],["GHOST","GASTLY","SHADOWBALL"],["STEEL","BLASTOISE","FLASHCANNON"],
		["FIRE","CHARMANDER","EMBER"],["WATER","SQUIRTLE","WATERGUN"],["GRASS","EXEGGUTOR","SEEDBOMB"],
		["ELECTRIC","PIKACHU","THUNDERSHOCK"],["PSYCHIC","DROWZEE","CONFUSION"],["ICE","VAPOREON","AURORABEAM"],
		["DRAGON","CHARMANDER","DRAGONBREATH"],["DARK","GASTLY","DARKPULSE"],["FAIRY","CLEFAIRY","MOONBLAST"]]
	var hits:=0
	for row in cases:
		if not OS.get_cmdline_user_args().is_empty() and row[0] not in OS.get_cmdline_user_args():continue
		if not g.apply_snapshot(baseline):check(false,"baseline restoration");break
		w=g.ecology
		var view=g.ecology_view
		var pair:=actors(w,cells,row[1],owner)
		if pair.size()!=2:check(false,"actor admission "+row[0]);continue
		var uid:String=pair[0];var foe:String=pair[1]
		var crystal:String="";var move:String=""
		for id in Special.ZData.CRYSTALS:
			var rule:Dictionary=Special.ZData.CRYSTALS[id]
			if rule.type==row[0] and not rule.has("users"):crystal=id;move=rule.move;break
		var bag=w.Trainer.bag(w,owner);bag.add("ZRING");bag.add(crystal);w.trainers[owner].bag=bag.snapshot()
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		if not w.Realtime.Group.start(w,[uid,foe],true,[edge]):check(false,"native field encounter "+row[0]);continue
		var sid:String=w.duel_of(uid)
		view.animator.visual_world=w;view.animator.particles_enabled=true;view.animator.sounds_enabled=true
		view.sync_actors();view.sync_vfx_events()
		var order:Dictionary=g.trainer_battle_action("z_move",row[2],foe,"always",uid)
		if not order.ok:check(false,"player order "+row[0]);print(order);continue
		var release_seen:=false;var receipt:Dictionary={}
		var profile:Array=V.Z_ART[move]
		for tick in range(900):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			if not release_seen and w.events.any(func(e):return e.kind=="z_power_released" and e.uid==uid and e.data.session==sid):
				view.sync_realtime_actors();view.sync_vfx_events()
				var anchor:=find_fx(view,"z_power_released",move)
				if anchor!=null:
					var fx=anchor.get_node("BattleVFX")
					var release_tick:int=int(w.events.filter(func(e):return e.kind=="z_power_released" and e.uid==uid and e.data.session==sid).back().data.tick)
					release_seen=fx.art.texture==view.animator.skill_atlas.frame(profile[0],release_tick) and fx.accent.texture==view.animator.skill_atlas.frame(profile[2],release_tick+8) and anchor.get_node("ActionSound").playing
			for e in w.events:
				if e.kind=="battle_action" and e.uid==uid and e.data.get("session")==sid and e.data.get("z_conversion",{}).get("move")==move and int(e.data.get("damage",0))>0:receipt=e.data;break
			if not receipt.is_empty():break
		check(release_seen,"real release core/accent/audio "+row[0])
		check(not receipt.is_empty(),"real paid attack contact "+row[0])
		if receipt.is_empty():continue
		view.sync_realtime_actors();view.sync_vfx_events();view.orbit_depth_actors()
		var anchor:=find_fx(view,"z_power_settled",move)
		var good:=false
		if anchor!=null:
			var fx=anchor.get_node("BattleVFX")
			var depth:Vector3=anchor.get_meta("depth_point")
			good=fx.art.texture==view.animator.skill_atlas.frame(profile[0],0) and fx.accent.texture==view.animator.skill_atlas.frame(profile[2],8) and anchor.get_node("ActionSound").playing and Vector2(depth.x,depth.y).is_equal_approx(w.Motor.unpack(receipt.rt.target))
			if good:hits+=1
			if row[0] in ["FIRE","WATER","ELECTRIC","GHOST","ROCK","DARK"]:
				await capture("z_profiles_"+row[0].to_lower()+"_0839_dec14")
		check(good,"actual new impact atlas, audio and native hit point "+row[0])
		print("Z_PROFILE_NATIVE ",row[0]," ",move," ",receipt.damage," ",good)
		if not good:print("VISUAL_DIAG ",anchor)
	print("Z_PROFILE_ACTUAL_HITS ",hits)
	root.remove_child(g);g.free();result()
