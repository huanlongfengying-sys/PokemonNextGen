extends RefCounted
## Formal scene presentation/controller adapter, not a combat executor.
## Canonical body lives in world.animals, all physical work stays native.
const Identity=preload("res://runtime/ecology/ecology_player_identity.gd")
const H=preload("res://runtime/ecology/ecology_human_skill.gd")
const CaveExpeditions=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
var uid:=""
var world_ref:WeakRef
var published:Dictionary={}
var queued:Dictionary={}
var moving:=false
var expedition_return_cave:String=""
func body(g)->Dictionary:
	return g.ecology.animals.get(uid,{}) if uid!="" and g.ecology!=null else {}
func active()->bool:
	return uid!="" and world_ref!=null and world_ref.get_ref()!=null
func fighting()->bool:
	if not active():return false
	var w=world_ref.get_ref()
	return w.duel_of(uid)!=""
func attach(g,id:String)->bool:
	var w=g.ecology
	if not w.animals.has(id):return false
	var a:Dictionary=w.animals[id]
	if a.species_id!="HUMAN" or a.get("player_avatar",false)!=true or not at_view(g,a,g.map_id,g.cell):return false
	uid=id;world_ref=weakref(w);published={};queued={};moving=false
	expedition_return_cave=str(a.get("underground",{}).get("cave",""))
	if expedition_return_cave=="" and w.caves_enabled:
		var nearby_portal:Dictionary=w.Caves.portal_at(w,w.pos(a.cell),true)
		if not nearby_portal.is_empty():expedition_return_cave=str(nearby_portal.cave)
	w.set_meta("native_player_uid",uid)
	w.set_meta("direct_control_uid",uid)
	g.sprite.hide()
	publish(g)
	return true
func at_view(g,a:Dictionary,id:int,at:Vector2i)->bool:
	if a.is_empty():return false
	if a.has("underground"):return g.is_cave_map(id) and g.ecology.Caves.map_cave(id)==a.underground.cave and g.ecology.pos(a.underground.cell)==at
	return g.is_ecology_map(id) and g.ecology.region_id(at)==id and g.ecology.pos(a.cell)==at
func activate(g)->bool:
	if active():return true
	if g.ecology==null or g.ecology.biology_pending() or g.busy or g.human_fight.active():return false
	var w=g.ecology
	if g.player_identity.is_empty():g.player_identity=Identity.fresh(w)
	var id:=import_legacy(w,g.cell,g.direction,w.Caves.map_cave(g.map_id) if g.is_cave_map(g.map_id) else "",g.player_identity,g.player_skills,g.player_survival,g.player_equipment,g.auto_player.mind)
	return id!="" and attach(g,id)
## Import into a detached validated world before changing the scene. A cave
## record preserves the original underground coordinates and surface anchor.
static func import_legacy(w,at:Vector2i,facing:int,cave:String,identity:Dictionary,skills:Dictionary,needs:Dictionary,equipment:Dictionary,mind:Dictionary)->String:
	if identity.is_empty() or w.biology_pending():return ""
	var P=w.Realtime.Program
	if not H.valid(P,skills):return ""
	var probe:Dictionary=Identity.actor(w,identity,skills,needs)
	probe.erase("human_skill_actor")
	probe.human_mind={"talents":skills.talents.duplicate(true)}
	for r in P.records(skills).values():
		if H.physical_recipe(r.recipe) and not P.knows(w,probe,r.recipe,false):return ""
	# Valid historical supernatural records are retained but cannot be selected,
	# equipped, or executed under the current policy.
	var surface:=at
	var entry:=-1
	if cave!="":
		var c:Dictionary=w.caves.get(cave,{})
		if c.is_empty() or w.Caves.occupied(w,cave,at,"",false):return ""
		for i in range(c.portals.size()):
			var portal:Dictionary=c.portals[i]
			if portal.get("aquatic",false):continue
			var p:Vector2i=w.pos(portal.surface)
			if w.walkable(p) and w.SpatialMotion.player_clear(w,p,p):surface=p;entry=i;break
		if entry<0:return ""
	var focus:Vector2i=w.player_obstacle
	w.player_obstacle=Vector2i(-1,-1)
	var id:String=w.spawn("HUMAN",surface,identity.gender,false,[],false)
	w.player_obstacle=focus
	if id=="":return ""
	var a:Dictionary=w.animals[id]
	if cave!="" and (not w.Caves.fits(w.caves[cave],at,w.Caves.required_width(a)) or not w.Caves.river_passable(w.caves[cave],a,at)):
		w.trainers.erase(w.HumanNPC.owner(a));w.animals.erase(id);w.motion_grid.clear();return ""
	# The spawned body's empty NPC inventory is not another player bag.
	w.trainers.erase(w.HumanNPC.owner(a))
	if not w.trainers.has(w.Trainer.PLAYER):w.Trainer.register(w,w.Trainer.PLAYER,w.Trainer.STARTER_BALLS)
	for k in Identity.IDENTITY_FIELDS:
		if k not in ["uid","hp","enjoyment"]:a[k]=identity[k]
	a.player_avatar=true
	a.human_equipment=equipment.duplicate(true)
	# The player brain is existing personal history, not a new NPC personality.
	a.human_mind=mind.duplicate(true)
	a.human_mind.talents=skills.talents.duplicate(true)
	a.human_mind.study_due=w.minute+int(skills.practice_wait)
	a.skill_clock=skills.skill_clock.duplicate(true)
	if skills.has("skill_research"):
		var base:int=w.totals.get("battle_serial",0)
		a.legacy_skill_import={"base":base,"state":skills.duplicate(true)}
		for k in ["skill_research","skill_library"]:
			if skills.has(k):a[k]=skills[k].duplicate(true)
		for r in P.records(a).values():
			if r.last_serial>0:r.last_serial=int(r.last_serial)+base
		w.totals.battle_serial=base+int(skills.serial)
	if skills.has("skill_chain"):
		a.skill_chain=skills.skill_chain.duplicate(true)
		a.skill_chain_since=int(w.totals.get("battle_serial",0))
	for k in ["energy","hunger","thirst","sleep_pressure"]:a[k]=needs[k]
	var exact:float=float(w.Vitals.maximum(a))*float(needs.hp)/100.0
	a.hp=ceili(exact);a.hp_residual=snappedf(exact-float(a.hp),0.000001)
	a.activity="rest" if needs.activity=="rest" else "sleep" if needs.activity=="sleep" else "idle"
	a.direction=facing
	if a.hp==0:a.activity="knockdown";a.ko_recover_at=w.minute+30
	if cave!="":a.underground={"cave":cave,"cell":w.xy(at),"entry":entry,"since":w.minute,"intent":"shelter"}
	w.motion_grid.clear();w.motion_index_cache={}
	w.set_meta("native_player_uid",id)
	return id
func publish(g)->void:
	var a:=body(g)
	if a.is_empty():return
	g.player_survival.hp=g.ecology.Vitals.percent(a)
	for k in ["energy","hunger","thirst","sleep_pressure"]:g.player_survival[k]=a[k]
	g.player_survival.activity="sleep" if a.activity=="sleep" else "rest" if a.activity=="rest" and not fighting() else "awake"
	published=g.player_survival.duplicate(true)
	# These dictionaries are views of the canonical actor, not copied ledgers.
	g.player_equipment=a.human_equipment
	g.auto_player.mind=a.human_mind
	if not a.human_mind.has("talents"):a.human_mind.talents={}
	g.player_skills.talents=a.human_mind.talents
	g.player_skills.skill_clock=a.get("skill_clock",H.Stamina.create()).duplicate(true)
	g.player_skills.practice_wait=maxi(0,int(a.human_mind.get("study_due",0))-g.ecology.minute)
func push_ui(g)->void:
	# Legacy inventory UI is an input adapter. Only explicitly modified
	# fields are committed; stale HUD values cannot overwrite native hits.
	var a:=body(g)
	if a.is_empty() or published.is_empty():return
	if a.alive and a.hp>0:
		for k in ["energy","hunger","thirst","sleep_pressure"]:
			# Compose an actual UI transaction with any intervening native change.
			var delta:float=float(g.player_survival[k])-float(published[k])
			if delta!=0.0:a[k]=clampf(float(a[k])+delta,0.0,100.0)
		var hp_delta:float=float(g.player_survival.hp)-float(published.hp)
		if hp_delta<0:g.ecology.Vitals.harm(g.ecology,a,-hp_delta)
		elif hp_delta>0:g.ecology.Vitals.change(a,hp_delta)
		if a.hp>0 and g.player_survival.activity!=published.activity and not fighting():a.activity="idle" if g.player_survival.activity=="awake" else g.player_survival.activity
	# Equipment, mind and training deadlines have no separate UI writeback.
	publish(g)
func step_input(g,d:Vector2i,explicit_climb:bool=false)->bool:
	var a:=body(g)
	if a.is_empty() or g.busy or g.dialog_open:return false
	if not a.has("underground") and not g.ecology.inside(g.cell+d):return false
	push_ui(g)
	var w=g.ecology
	var target:Dictionary=w.Entities.Buildings.elevated_at(g.cell+d,w.resources)
	var deck:bool=not a.has("underground") and (w.Entities.Buildings.deck_supported(w,a) or w.Entities.Buildings.access_mode(w,a,target)!="")
	if a.has("rt_position") and (deck or explicit_climb and not a.has("underground") and not w.Entities.Heightfield.edge_allowed(w,g.cell,g.cell+d)):
		return g.orbit_center_for_grid("step",{"d":d,"climb":explicit_climb})
	if deck:
		if not w.Motor.queue_deck(w,a,g.cell+d):return false
	elif not a.has("underground") and not w.Entities.Heightfield.edge_allowed(w,g.cell,g.cell+d):
		# A movement key is walking, not a free climbing or falling order.
		# Explicit elevated construction access above retains its own motor.
		if not explicit_climb or not w.Entities.Heightfield.can_climb(w,a) or not w.Motor.queue_surface(w,a,g.cell+d,false):return false
	elif not w.Realtime.Command.direct_step(w,uid,d):return false
	g.cancel_craft("移动中断制作，未扣除材料")
	moving=true;g.busy=true
	g.live_save_dirty=true
	return true
func heading_input(g,heading:Vector2)->bool:
	var a:=body(g)
	if a.is_empty() or g.busy or g.dialog_open:return false
	push_ui(g)
	if not g.ecology.Realtime.Command.direct_heading(g.ecology,uid,heading):return false
	g.cancel_craft();moving=true;g.busy=true;g.live_save_dirty=true
	return true
func target_valid(g,b:Dictionary)->bool:
	var w=g.ecology
	var a:=body(g)
	if a.is_empty() or b.is_empty() or a.uid==b.uid or not b.alive or b.hp<=0 or not w.Realtime.Group.live_member(w,b):return false
	var sid:String=w.duel_of(uid);var other:String=w.duel_of(b.uid)
	return (sid=="" and other=="") or (sid!="" and sid==other and w.Realtime.Group.opposing(w.duels[sid],uid,b.uid)) or w.Realtime.Group.bridge_possible(w,a,b)
func attack(g,target:String,kind:String)->bool:
	var w=g.ecology;var C=w.Realtime.Command
	var a:=body(g);var b:Dictionary=w.animals.get(target,{})
	if a.is_empty() or w.biology_pending():return false
	if target=="" and kind=="recipe":
		push_ui(g)
		var p:Dictionary=a.get("skill_research",{}).get("recipe",{})
		if p.get("carrier")!="self_heal" or not w.Realtime.Recovery.selfcare(w,a,p):return false
		publish(g);g.live_save_dirty=true;return true
	if not target_valid(g,b) or w.biology_pending():return false
	push_ui(g)
	var order:=""
	match kind:
		"punch":order="innate:hand:FIGHTING"
		"kick":order="innate:foot:FIGHTING"
		"weapon":order="weapon"
		"chain":
			if not w.Realtime.Program.plan_allowed(w,a,a.get("skill_chain",{})):return false
			order="chain"
		"recipe":
			var p:Dictionary=a.get("skill_research",{}).get("recipe",H.basic(w.Realtime.Program))
			if w.Realtime.Program.innate_strike(p):order="innate:"+w.Realtime.Program.Capability.part_for(p.base)+":"+str(p.mix.keys()[0])
			elif not p.is_empty():order="recipe:"+w.Realtime.Program.recipe_key(p)
		_:return false
	if order=="" or (order!="chain" and C.recipe_for(w,a,order).is_empty()):return false
	if not C.start_direct(w,uid,target):return false
	g.cancel_craft("战斗中断制作，未扣除材料")
	var q:Dictionary=C.issue_direct(w,uid,"chain" if order=="chain" else "move",order,target)
	if not q.ok:
		if q.reason not in ["committed","invalid_target"]:return false
		queued={"target":target,"order":order}
	g.live_save_dirty=true
	return true
func sync_control(g)->void:
	var a:=body(g)
	if a.is_empty() or g.ecology.biology_pending():return
	var w=g.ecology;var C=w.Realtime.Command
	var manual:bool=not g.auto_player.enabled
	if not manual:
		if C.directly_controlled(w,a):C.bind_direct(w,"")
		queued={}
	elif not C.directly_controlled(w,a) and a.hp>0:
		C.bind_direct(w,uid)
		if not a.get("human_job",{}).is_empty():
			w.HumanNPC.cancel_job(w,a,false)
# E at a solid adjacent mountain wall uses the existing paid cave dig job.
func mine_wall(g)->bool:
	var a:=body(g)
	if a.is_empty() or not a.has("underground") or g.busy or fighting():return false
	var w=g.ecology;var u:Dictionary=a.underground
	var c:Dictionary=w.caves.get(u.cave,{})
	if c.get("kind","")!="mountain" or not c.get("mountain_expansion_v2",false):return false
	var here:Vector2i=w.pos(u.cell)
	if c.portals.any(func(e):return w.pos(e.inside)==here):return false
	var d:Vector2i={2:Vector2i.DOWN,4:Vector2i.LEFT,6:Vector2i.RIGHT,8:Vector2i.UP}.get(int(a.direction),Vector2i.ZERO)
	var target:=here+d
	if d==Vector2i.ZERO or not w.Caves.inside(c,target) or not w.Caves.tile(c,target).is_empty():return false
	var tool:Dictionary=w.Caves.mining_tool(w,a)
	if tool.is_empty():return false
	if u.has("motion") or u.has("point_goal"):return true
	if u.has("local_point"):
		w.Caves.request_point(w,a,Vector2(here)*32.0)
		g.message_label.text="先站稳，再按E开采岩壁";return true
	push_ui(g)
	if w.Caves.excavate(w,a,c.id,target):
		g.message_label.text="岩壁开采完成，前方已露出真实矿料" if not w.Caves.tile(c,target).is_empty() else "开采岩壁 %d/30（每5生态分钟可继续按E）"%int(c.dig.work)
		g.live_save_dirty=true
		publish(g)
	else:g.message_label.text="岩壁暂不能开采：等待5生态分钟、恢复体力或让正在开采的个体离开"
	return true

func sync_view(g)->void:
	var a:=body(g)
	if a.is_empty():return
	var w=g.ecology;var old:Vector2i=g.cell
	g.cell=w.pos(a.underground.cell) if a.has("underground") else w.pos(a.cell);g.direction=int(a.direction)
	if a.has("underground"):
		expedition_return_cave=str(a.underground.cave)
		if old!=g.cell or not w.caves.get(a.underground.cave,{}).has("expedition") or CaveExpeditions.goal(w.caves[a.underground.cave])==g.cell or CaveExpeditions.reward_pending(w.caves[a.underground.cave],a):
			var expedition_news:String=CaveExpeditions.visit(w,a)
			if expedition_news!="":g.message_label.text=expedition_news;g.live_save_dirty=true
			elif old!=g.cell:
				var expedition_hint:String=CaveExpeditions.description(w.caves[a.underground.cave],g.cell)
				if expedition_hint!="":g.message_label.text=expedition_hint
	else:
		if expedition_return_cave=="" and w.caves_enabled and old!=g.cell:
			var nearby_portal:Dictionary=w.Caves.portal_at(w,g.cell,true)
			if not nearby_portal.is_empty():expedition_return_cave=str(nearby_portal.cave)
		var return_cave:Dictionary=w.caves.get(expedition_return_cave,{})
		if not return_cave.is_empty():
			var at_mouth:bool=return_cave.portals.any(func(e):return not e.get("aquatic",false) and w.pos(e.surface)==g.cell)
			var boss_notice:String=CaveExpeditions.surface(w,a,return_cave) if at_mouth else CaveExpeditions.settle(w,a,return_cave)
			if boss_notice!="" and g.message_label.text!=boss_notice:g.message_label.text=boss_notice;g.live_save_dirty=true
			var loot_nearby:bool=return_cave.portals.any(func(e):return not e.get("aquatic",false) and w.distance(w.pos(e.surface),g.cell)<=2) and return_cave.get("expedition",{}).get("boss_result","")!="" and not return_cave.get("expedition",{}).get("boss_rewarded",false)
			# Retain the exact originating cave while the real battle can move
			# its contestants away from the portal. Settle from the native combat
			# receipt once; on distant idle travel drop the transient view cache.
			if not at_mouth and not loot_nearby and not return_cave.get("expedition",{}).get("boss_started",false):expedition_return_cave=""
		else:expedition_return_cave=""
	var target_map:int=w.Caves.cave_map(a.underground.cave) if a.has("underground") else w.region_id(g.cell)
	if g.map_id!=target_map:g.load_map(target_map,g.cell,g.direction)
	g.player.position=w.Entities.Heightfield.cave_project(w,w.Caves.render_point(a)) if a.has("underground") else w.Entities.Heightfield.project(w,w.Motor.point3(w,a))
	w.player_obstacle=Vector2i(-1,-1) if a.has("underground") else g.cell
	w.player_previous=Vector2i(-1,-1)
	if a.has("underground"):w.cave_player={"cave":a.underground.cave,"cell":a.underground.cell.duplicate()}
	var sid:String=w.duel_of(uid);var m:Dictionary=w.duels.get(sid,{}).get("rt",{}).get("motors",{}).get(uid,{})
	if moving and not a.has("rt_walk") and not a.has("rt_space") and not a.get("underground",{}).has("motion") and not a.get("underground",{}).has("point_goal") and not m.has("direct_motion"):
		moving=false;g.busy=false
	if not queued.is_empty() and not w.biology_pending():
		if not w.animals.has(queued.target) or not w.Realtime.Group.live_member(w,w.animals[queued.target]):queued={}
		elif w.duel_of(uid)!="" and w.Realtime.Command.issue_direct(w,uid,"chain" if queued.order=="chain" else "move",queued.order,queued.target).ok:queued={}
	if old!=g.cell:
		g.location_changed.emit(g.map_id,g.cell);g.live_save_dirty=true
		if is_instance_valid(g.ecology_view):g.ecology_view.refresh_roof_visibility(g.cell)
	publish(g)
