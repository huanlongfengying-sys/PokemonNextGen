extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const V=preload("res://runtime/ecology/ecology_vitals.gd")
const S=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const T=preload("res://runtime/ecology/ecology_social_traits.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func norm(data:Variant)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(data)),"",true)
func fixture()->Model:
	var w:=Model.new()
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true
	w.setup()
	w.animals.clear(); w.tribes.clear(); w.activities.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	return w
func actor(w:Model,cell:Vector2i)->Dictionary:
	var uid:=w.spawn("CATERPIE",cell,"FEMALE",false,[],true)
	var a:Dictionary=w.animals[uid]
	a.activity="rest"; a.hunger=0.0; a.thirst=0.0; a.sleep_pressure=0.0; a.cleanliness=95.0
	return a
func run()->void:
	var w:=fixture()
	var a:=actor(w,Vector2i(16,16))
	var b:=actor(w,Vector2i(17,16))
	var id:String=a.uid
	var maximum:int=w.individual.stats(a).HP
	check(V.maximum(a)==maximum and a.hp==maximum and V.percent(a)==100.0,"same native max HP authority")
	check(not a.has("health") and not a.has("battle_stamina") and not a.has("enjoyment") and not a.has("interest") and not a.has("curiosity") and not a.has("boredom"),"fresh actor has no duplicate attribute ledgers")
	var old_hp:int=a.hp
	var old_percent:=V.percent(a)
	for i in range(20): V.harm(w,a,0.4)
	check(absf(V.percent(a)-(old_percent-8.0))<0.001 and a.hp<old_hp,"small ecological losses accumulate on native HP")
	var precise:=V.percent(a)
	w.individual.damage(a,1)
	check(absf(V.percent(a)-(precise-100.0/maximum))<0.001,"battle and survival subtract the same balance")
	var damaged:=V.percent(a)
	V.recover(w,a)
	check(V.percent(a)>damaged and V.percent(a)<=100.0,"rest restores only shared HP")
	a.energy=75.0
	var payment:=S.spend(a,"TACKLE")
	check(not payment.is_empty() and a.energy==60.0 and S.units(a)==3600 and S.valid_cost(payment,"TACKLE") and not a.skill_clock.has("value"),"move release debits actual living SP exactly once")
	var state:=S.state(a); state.value=S.MAX
	check(a.energy==60.0 and S.units(a)==3600,"read projection cannot refill actor")
	check(S.spend(a,"TACKLE").is_empty() and a.energy==60.0,"cooldown refuses repeat spend")
	for i in range(S.REGEN_DELAY+20): S.step(a)
	check(a.energy==60.0 and S.cooldown(a,"TACKLE")==0,"cooldown independent; fixed seconds never refill living SP")
	a.activity="rest"; a.hunger=0; a.thirst=0; a.sleep_pressure=0
	w.tick_animal(a)
	check(a.energy>60.0 and S.units(a)==floori(a.energy*60.0+0.0001),"actual ecological rest restores the same SP used in combat")
	a.energy=14.99
	check(not S.available(a,"TACKLE") and S.spend(a,"TACKLE").is_empty(),"insufficient living SP blocks move release")
	a.energy=50.0; a.sleep_pressure=95.0
	var tired_start:float=a.energy
	V.restore_energy(a,4.0)
	var tired_gain:float=a.energy-tired_start
	a.energy=50.0; a.sleep_pressure=0.0
	V.restore_energy(a,4.0)
	check(a.energy-50.0>tired_gain,"fatigue constrains SP recovery without another SP account")
	a.entertainment=20.0
	var curious:=T.curiosity(a)
	a.entertainment=90.0
	check(T.curiosity(a)<curious,"novelty drive derives from entertainment")
	a.practice_minutes.observe=120
	a.contest.smart=0
	var learned:=T.skill(a,"observe")
	a.contest.smart=255
	check(T.skill(a,"observe")>learned and a.practice_minutes.observe==120,"smart changes learning yield, not actual practice minutes")
	var native=w.individual.unit(a)
	a.entertainment=0.0; a.happiness=0
	native.change_happiness("levelup")
	var first:int=a.happiness
	a.entertainment=100.0; a.happiness=0
	native.change_happiness("levelup")
	check(a.happiness>first and not a.has("enjoyment"),"native happiness gains use the single entertainment balance")
	var snapshot:=w.snapshot()
	var copy:=fixture()
	check(snapshot.schema==4 and copy.restore(JSON.parse_string(JSON.stringify(snapshot))) and norm(copy.snapshot())==norm(snapshot),"v4 exact serialized restore")
	var before:=norm(copy.snapshot())
	var corrupt:=snapshot.duplicate(true); corrupt.animals[id].health=99
	check(not copy.restore(corrupt) and norm(copy.snapshot())==before,"new saves reject duplicate health transactionally")
	corrupt=snapshot.duplicate(true); corrupt.animals[id].skill_clock.value=6000
	check(not copy.restore(corrupt) and norm(copy.snapshot())==before,"new saves reject duplicate combat SP transactionally")
	corrupt=snapshot.duplicate(true); corrupt.animals[id].hp_residual=-1.5
	check(not copy.restore(corrupt),"invalid sub-HP residual rejected")
	var legacy:=snapshot.duplicate(true); legacy.schema=3
	for p in legacy.animals.values():
		p.health=40.0; p.energy=60.0; p.enjoyment=0
		p.boredom=p.activity_saturation.duplicate(true); p.erase("activity_saturation")
		p.interest={}
		for c in w.Leisure.CATEGORIES: p.interest[c]=T.interest(p,c)
		p.curiosity=45.0; p.erase("last_discovery_age"); p.erase("hp_residual")
		if p.has("skill_clock"):
			p.battle_stamina={"value":1200,"delay":30,"cooldowns":{"TACKLE":20}}
			p.erase("skill_clock")
	var migrated:=fixture()
	check(migrated.restore(legacy),"old schema 3 migration loads")
	if migrated.animals.has(id):
		var m:Dictionary=migrated.animals[id]
		check(m.uid==id and V.percent(m)<=40.001 and m.energy==20.0 and S.cooldown(m,"TACKLE")==20 and not m.has("health") and not m.has("battle_stamina"),"old lower HP and SP capacities retained; cooldown and UID preserved")
		var canonical:=migrated.snapshot()
		check(migrated.restore(JSON.parse_string(JSON.stringify(canonical))) and norm(migrated.snapshot())==norm(canonical),"migration is one-time and idempotent")
	var source_hp:int=b.hp
	w.individual.damage(b,source_hp)
	b.ko_recover_at=w.minute+V.KO_REST_MINUTES
	b.activity="rest"
	V.recover(w,b)
	check(b.alive and b.hp==0,"KO is not death or immediate refill")
	w.minute+=V.KO_REST_MINUTES
	V.ko_tick(w,b); V.recover(w,b)
	check(b.alive and b.hp==1,"rested and nourished KO revives same actor")
	w.individual.damage(b,1)
	b.hunger=100.0
	V.ko_tick(w,b)
	check(b.alive and b.hp==0,"initial serious hazard is not instant death")
	for i in range(5):
		w.minute+=5; V.ko_tick(w,b)
	check(b.alive,"persistent hazard must reach actual time threshold")
	w.minute+=5; V.ko_tick(w,b)
	check(not b.alive and b.hp==0 and w.visible_body(b),"sustained KO hazard uses actual death/corpse path")
	var c:=actor(w,Vector2i(18,16))
	c.hunger=70.0; c.thirst=65.0; c.energy=20.0
	w.individual.damage(c,int(c.hp)); c.ko_recover_at=w.minute+V.KO_REST_MINUTES
	V.recover(w,c)
	check(c.hp==0,"moderately hungry KO still waits actual recovery interval")
	w.minute+=V.KO_REST_MINUTES
	V.ko_tick(w,c); V.recover(w,c)
	check(c.hp==1 and c.hunger==70.0 and c.thirst==65.0 and c.energy==20.0,"moderate deprivation wakes to self-care without free nutrients or SP")
	V.recover(w,c)
	check(c.hp==1,"ordinary regeneration still requires nutrition")
	w.individual.damage(c,1); c.thirst=95.0; c.ko_recover_at=w.minute
	V.recover(w,c)
	check(c.hp==0 and c.alive,"critical thirst blocks revival even before hazard clock starts")
	print("UNIFIED_VITALS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
