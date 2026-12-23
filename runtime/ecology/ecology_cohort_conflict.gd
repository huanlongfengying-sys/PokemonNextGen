extends RefCounted
## A coarse ecological conflict is a committed resource/HP event, not a
## short fake realtime duel. Only ordinary wild bouts in a remote habitat
## are admitted. Skill research, trainers, fields and unusual moves retain
## their native owner. Use the same catalog, recipe and stamina owners.
const Cohorts=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")

static func eligible(w,a:Dictionary,b:Dictionary,medium:String="ground")->bool:
	if not w.get_meta("cohort_conflicts_enabled",false) or not w.get_meta("local_cohort_policy",false) or not w.realtime_combat_enabled or a.uid==b.uid:return false
	if not w.world_fields.is_empty() or not w.field_runners.is_empty() or not w.rampage_ids.is_empty():return false
	for p in [a,b]:
		if not Cohorts.local_far(w,p) or not p.alive or p.is_egg or p.hp<=0 or p.custody!="wild" or p.status!="NONE" or p.held_item!="" or p.has("trainer_id") or p.has("quest_id") or str(p.get("nickname",""))!="":return false
		if p.has("body_shape") or p.has("bird_hunt") or p.has("bird_carry") or p.has("underground") or w.Tribes.on_duty(w,p.uid) or w.duel_of(p.uid)!="" or w.Birds.dependent(p) or w.Rodents.dependent(p):return false
		if not stationary(w,p,medium):return false
		if p.has("region_journey") or p.has("material_carry") or p.has("meat_carry") or p.has("cave_food") or p.has("containment") or p.has("space_destination") or p.has("defense") or p.leisure_id!="" or p.play_partner!="" or not p.courtship.is_empty():return false
		if not w.Combat.can_continue(p,false,true) or w.Vitals.percent(p)<75 or int(p.get("spar_retry",0))>w.minute:return false
	var from:Vector3=w.Motor.point3(w,a);var to:Vector3=w.Motor.point3(w,b)
	return from.distance_to(to)>0.01 and from.distance_to(to)<=(96.0 if medium=="ground" else 192.0 if medium=="air" else 128.0) and w.region_id(w.pos(a.cell))==w.region_id(w.pos(b.cell)) and clear_medium(w,from,to,medium)

static func stationary(w,p:Dictionary,medium:String)->bool:
	if medium=="water":return w.Realtime.AirSkill.Water.ready(p) and not p.has("rt_air") and not p.has("rt_walk") and p.attached==""
	if medium=="air":return not p.has("rt_walk") and not p.has("rt_space") and not p.has("rt_air") and p.attached==""
	return w.Defense.grounded(p)

static func clear_medium(w,f:Vector3,t:Vector3,medium:String)->bool:
	if medium=="water":return w.Realtime.AirSkill.Water.segment(w,f,t)
	return w.Habitat.sight_clear(w,f+Vector3(0,0,8),t+Vector3(0,0,8))

static func choice(w,a:Dictionary,b:Dictionary)->Dictionary:
	var best:Dictionary={};var score:=0.0
	for slot in a.moves:
		var p:Dictionary=w.Realtime.Program.native_recipe(w,str(slot.id))
		if p.is_empty() or p.carrier not in ["body_contact","part_contact","line","ball","net","cloud","area"] or w.Realtime.Counter.RULES.has(p.base) or w.Realtime.Program.Registry.ACTION_RULES.has(p.base):continue
		if w.Realtime.Program.melee(p.base) and not w.Realtime.BodySkill.permits(a,p.base):continue
		if not w.Realtime.Stamina.available(a,p.base,0,p):continue
		var row:Dictionary=w.individual.catalog.get_record("moves",p.base);var power:float=row.get("base_damage",0)
		if power<=0 or int(row.get("category",2)) not in [0,1]:continue
		var mult:float=w.Combat.effectiveness(w,a,b,str(row.type));var value:=power*mult*float(row.get("accuracy",100) if row.get("accuracy",0)>0 else 100)/maxf(1.0,float(w.Realtime.Stamina.price(p.base,0,p)))
		if value>score:score=value;best=p
	# A cohort never runs a body program or the skill tree. Only an already
	# demonstrated, simple paid phase is considered at the actual encounter.
	if a.has("skill_research") or a.has("skill_library"):
		for rec in w.Realtime.Program.records(a).values():
			var p:Dictionary=rec.recipe
			if not rec.equipped or int(rec.hits)<w.Realtime.Program.MASTERY_HITS or not w.Realtime.Program.Stamina.advanced_stage(p) or not statistical_stage(w,a,p):continue
			var row:Dictionary=w.Realtime.Program.Capability.damage_record(p)
			var value:float=float(row.base_damage)*w.Realtime.Program.weighted_multiplier(w,a,b,p)*float(w.Realtime.Stamina.output_percent(p))*damage_share(p)/maxf(1.0,float(w.Realtime.Stamina.price(p.base,0,p)))
			if value>score:score=value;best=p
	if not best.is_empty():return best
	# Some species have no learned direct attack at their current age,
	# but the existing anatomy/innate energy owner can authorize one.
	# Reuse its real candidate and damage record, never invent Tackle.
	for p in w.Realtime.Program.Capability.candidates(a,w):
		if p.carrier not in ["part_contact","line","ball","net","cloud"] or not w.Realtime.Program.knows(w,a,p) or not w.Realtime.Stamina.available(a,p.base,0,p):continue
		var row:Dictionary=w.Realtime.Program.Capability.damage_record(p)
		var value:float=float(row.base_damage)*w.Combat.effectiveness(w,a,b,str(row.type))/maxf(1.0,float(w.Realtime.Stamina.price(p.base,0,p)))
		if value>score:score=value;best=p
	return best

# Statistical damage has no carrier, animation, continuous dodge or
# recipe solver. Only catalog power, stats, speed, type and a random roll.
static func hit_chance(accuracy:float,speed_a:float,speed_b:float)->float:
	return clampf((1.0 if accuracy<=0 else accuracy/100.0)*clampf(1.10-0.20*speed_b/maxf(1.0,speed_a),0.45,1.0),0.05,1.0)

static func statistical_stage(w,a:Dictionary,p:Dictionary)->bool:
	return w.Realtime.Program.Stamina.brace_allowed(p) and not p.has("condition") and not p.has("vm") and p.get("payload",[]).all(func(r):return r.kind in ["damage","status"] and not r.has("when")) and w.Realtime.Program.knows(w,a,p) and w.Realtime.Program.stage_ready(w,a,p) and w.Realtime.Stamina.available(a,p.base,0,p)

static func damage_share(p:Dictionary)->float:
	var rows:Array=p.get("payload",[{"kind":"damage","share":100}]);var total:=0
	for row in rows:
		if row.kind=="damage":total+=int(row.share)
	return float(total)/100.0

static func simple_damage(w,a:Dictionary,b:Dictionary,row:Dictionary,aa:Dictionary,bb:Dictionary)->int:
	var special:bool=int(row.get("category",0))==1
	var offense:float=aa.get("SPECIAL_ATTACK" if special else "ATTACK",1)
	var defense:float=bb.get("SPECIAL_DEFENSE" if special else "DEFENSE",1)
	var mult:float=w.Combat.effectiveness(w,a,b,str(row.type))
	if mult<=0:return 0
	var stab:float=1.5 if row.type in w.Realtime.TransformSkill.types(w,a) else 1.0
	var base:float=(floorf(2.0*float(a.level)/5.0)+2.0)*float(row.base_damage)*offense/maxf(1.0,defense)/50.0+2.0
	return maxi(1,floori(base*mult*stab*float(w.rng.randi_range(85,100))/100.0))

static func attack(w,a:Dictionary,b:Dictionary,p:Dictionary,event_id:String,hostile:bool=false)->int:
	if p.is_empty() or a.hp<=0 or b.hp<=0 or (not Profiles.mobile(a) if hostile else not w.Combat.can_continue(a,false,true)):return -1
	if w.Realtime.Stamina.advanced_stage(p) and not statistical_stage(w,a,p):return -1
	var receipt:Dictionary=w.Realtime.Stamina.spend(a,p.base,0,p)
	if receipt.is_empty():return -1
	var row:Dictionary=w.Realtime.Program.Capability.damage_record(p) if w.Realtime.Program.Capability.internal(p.base) else w.individual.catalog.get_record("moves",p.base)
	var aa:Dictionary=w.individual.stats(a);var bb:Dictionary=w.individual.stats(b)
	var chance:=hit_chance(float(row.get("accuracy",100)),float(aa.SPEED),float(bb.SPEED))
	var advanced:bool=w.Realtime.Stamina.advanced_stage(p)
	if advanced:chance*=clampf(0.85+0.003*(w.Realtime.Program.stage_capacity(w,a,p)-w.Realtime.Stamina.stage_difficulty(p)),0.60,1.0)
	var before:int=b.hp;var roll:float=w.rng.randf();var predicted:=0
	if roll<chance:
		if advanced:predicted=floori(float(w.Realtime.damage(w,a,b,p))*damage_share(p))
		else:predicted=simple_damage(w,a,b,row,aa,bb)
		if predicted>0:w.Vitals.harm(w,b,float(predicted)*100.0/maxi(1,w.Vitals.maximum(b)))
	var amount:=before-int(b.hp)
	# Statistical contact pays the same persistent tissue consequences as
	# a native hit. No new damage, no invented contact serial or free wound.
	if amount>0:
		preload("res://runtime/ecology/ecology_injury.gd").receive(w,b,amount,{"session":event_id,"move":p.base,"program":p})
	var d:Dictionary={"event":event_id,"target":b.uid,"move":p.base,"program":p,"chance":chance,"roll":roll,"hp_before":before,"hp_after":b.hp,"damage":amount,"model":"statistical_exchange","power":row.base_damage,"speed":[aa.SPEED,bb.SPEED]}
	if advanced:
		d["stage_difficulty"]=w.Realtime.Stamina.stage_difficulty(p)
		# The same status resolver owns the existing status clock. No fake
		# swept-contact evidence, no per-frame program and no mastery award.
		if roll<chance and b.hp>0:
			var status_rows:Array=p.get("payload",[]).filter(func(r):return r.kind=="status")
			if not status_rows.is_empty():
				var x:Dictionary={"w":w,"a":a,"b":b,"p":p,"proof":{},"share":100,"effect":"immune"}
				if status_rows.size()==1:
					x.row=status_rows[0];w.Realtime.Program.Payload.effect_status(x)
				else:w.Realtime.Program.Payload.execute_status_group(x,status_rows)
				d["statistical_effects"]=x.proof
				d["target_species"]=b.species_id
	d.merge(receipt);w.event("cohort_bout_action",a.uid,d)
	return amount

# Only an already-authorized hostile encounter can use this path. The
# native caller verifies danger/prey, contact spacing and readiness first.
# Never turn a named, owned, visible or complex participant into statistics.
static func hostile_eligible(w,a:Dictionary,b:Dictionary,kind:String,medium:String="ground")->bool:
	if not w.get_meta("cohort_conflicts_enabled",false) or not w.get_meta("local_cohort_policy",false) or not w.realtime_combat_enabled or not w.world_fields.is_empty() or not w.field_runners.is_empty() or not w.rampage_ids.is_empty():return false
	if kind not in ["predation","defense"] or a.uid==b.uid:return false
	for p in [a,b]:
		var peer:Dictionary=b if p.uid==a.uid else a
		if not Cohorts.local_far(w,p) or not Profiles.mobile(p) or p.custody!="wild" or p.status!="NONE" or p.held_item!="" or p.has("trainer_id") or p.has("quest_id") or str(p.get("nickname",""))!="":return false
		if not stationary(w,p,medium) or w.Defense.concealed(w,p) or w.duel_of(p.uid)!="" or w.Tribes.on_duty(w,p.uid) or w.Birds.dependent(p) or w.Rodents.dependent(p):return false
		for k in ["body_shape","bird_carry","meat_carry","material_job","material_carry","underground","region_journey","containment","caught_by","battle_transform","cave_food","space_destination"]:
			if p.has(k):return false
		# A native hostile contact already interrupts these voluntary
		# activities. Their cancellation is committed below, after admission.
		if p.has("bird_hunt") and p.bird_hunt.get("prey")!=peer.uid:return false
		if p.has("defense") and (p.defense.get("source")!=peer.uid or p.defense.get("kind") not in ["enemy","predator","hit"]):return false
	var f:Vector3=w.Motor.point3(w,a);var t:Vector3=w.Motor.point3(w,b)
	return f.distance_to(t)>0.01 and f.distance_to(t)<=(192.0 if medium=="air" else 128.0) and clear_medium(w,f,t,medium)

static func credit_hostile(w,a:Dictionary,b:Dictionary,amount:int,level:int,own_level:int,cap:int,id:String,won:bool)->void:
	if amount<=0 or not w.Experience.eligible(a):return
	var species:Dictionary=w.individual.species(b)
	var base:float=float(species.base_exp)*level/5.0
	if not won:base*=0.35*minf(1.0,float(amount)/maxi(1,cap))
	w.Experience.grant(w,a,level,base,"battle_victory" if won else "battle_practice",false,{"cohort_event":id,"enemy":b.uid,"damage":amount})
	if won:
		if level>=own_level+5:w.Experience.overcome(w,a,b.uid,"upset")
		var unit=w.individual.unit(a)
		for stat in species.get("evs",{}):unit.add_ev(str(stat),floori(float(species.evs[stat])*w.Experience.gap_factor(own_level,level)))

static func resolve_hostile(w,a:Dictionary,b:Dictionary,kind:String,medium:String="ground")->bool:
	if not hostile_eligible(w,a,b,kind,medium):return false
	if kind=="predation" and (not w.Birds.formal_hunts(w) or not Profiles.prey_for(a,b) or a.get("bird_hunt",{}).get("prey")!=b.uid or not w.Birds.contact_ready(w,a) or w.Birds.unsafe_contact(w,a,b)):return false
	if kind=="defense" and (a.get("defense",{}).get("source")!=b.uid or a.defense.get("kind") not in ["enemy","predator"] or a.defense.get("countered",true)):return false
	var pa:=choice(w,a,b);var pb:=choice(w,b,a)
	if pa.is_empty():return false
	for p in [a,b]:
		w.Social.cancel(w,p);w.Leisure.remove(w,p,"danger");w.Courtship.cancel(w,p)
	# An actual paid exchange at the already-reached contact. A surviving
	# hunter retains the same pursuit; no artificial guaranteed kill or food.
	var id:String="cohort:%08d"%w.next_duel;w.next_duel+=1
	var la:int=a.level;var lb:int=b.level;var ca:int=w.Vitals.maximum(a);var cb:int=w.Vitals.maximum(b)
	var da:=0;var db:=0;var count:=0
	var first_a:bool=kind=="defense" or float(w.individual.stats(a).SPEED)>=float(w.individual.stats(b).SPEED) or pb.is_empty()
	if first_a:
		var n:=attack(w,a,b,pa,id,true);da=maxi(0,n);count+=int(n>=0)
		if b.hp>0 and (kind!="defense" or da==0):
			n=attack(w,b,a,pb,id,true);db=maxi(0,n);count+=int(n>=0)
	else:
		var n:=attack(w,b,a,pb,id,true);db=maxi(0,n);count+=int(n>=0)
		if a.hp>0:
			n=attack(w,a,b,pa,id,true);da=maxi(0,n);count+=int(n>=0)
	if count==0:return false
	var result:="knockout" if a.hp==0 or b.hp==0 else "exchange"
	credit_hostile(w,a,b,da,lb,la,cb,id,b.hp==0 and da>0)
	credit_hostile(w,b,a,db,la,lb,ca,id,a.hp==0 and db>0)
	if kind=="predation":
		w.Birds.learn_damage(w,a,b,float(db),float(da))
		if b.hp==0 and a.hp>0 and da>0:
			b.caught_by=a.uid;b.predation_consumed=true;w.die(b,"predation",a.uid)
			w.event("cohort_hunt_kill",a.uid,{"prey":b.uid,"event":id})
			var fed:bool=w.Meat.eat_ground(w,a,b)
			w.Birds.end_hunt(w,a,"fed" if fed else "meat_left")
			if not fed and b.has("meat") and not b.meat.lots.is_empty():a.target=b.uid
		elif a.hp==0 or w.Birds.unsafe_contact(w,a,b):w.Birds.end_hunt(w,a,"knockout" if a.hp==0 else "unsafe_contact")
	else:
		if a.has("defense"):a.defense.countered=true;a.defense.phase="counter";a.defense.refuge=""
		if da>0:
			w.Birds.end_hunt(w,b,"driven_off")
			if b.hp>0:w.Defense.alert(w,b,a.uid,w.pos(a.cell),"hit")
			w.event("enemy_driven_off",a.uid,{"source":b.uid,"cohort_event":id})
	w.event("cohort_hostile_finished",a.uid,{"event":id,"partner":b.uid,"kind":kind,"actions":count,"damage":{a.uid:da,b.uid:db},"result":result})
	w.set_meta("cohort_hostile_bouts",int(w.get_meta("cohort_hostile_bouts",0))+1)
	return true

static func resolve(w,a:Dictionary,b:Dictionary,claim:Dictionary={},medium:String="ground")->bool:
	if not eligible(w,a,b,medium):return false
	if claim.is_empty() and (not Traits.willing(a,b,"social") or not Traits.willing(b,a,"social")):return false
	if not claim.is_empty() and (not w.Competition.same_claim(w.Competition.recent(a,"competition_warning",b.uid,w.minute,30).get("data",{}),claim) or claim!=w.Competition.contested(w,a,b)):return false
	var pa:=choice(w,a,b);var pb:=choice(w,b,a)
	if pa.is_empty() or pb.is_empty():return false
	# Exactly one finite exchange in this ecological event. No fabricated
	# projectile, collision or on-hit skill mastery proof is produced.
	var id:String="cohort:%08d"%w.next_duel;w.next_duel+=1
	var first:Dictionary=a if w.individual.stats(a).SPEED>=w.individual.stats(b).SPEED else b
	var second:Dictionary=b if first.uid==a.uid else a
	var damage:Dictionary={a.uid:0,b.uid:0};var count:=0
	var n:=attack(w,first,second,pa if first.uid==a.uid else pb,id)
	if n>=0:damage[first.uid]=n;count+=1
	if second.hp>0:
		n=attack(w,second,first,pb if second.uid==b.uid else pa,id)
		if n>=0:damage[second.uid]=n;count+=1
	if count==0:return false
	var levels:Dictionary={a.uid:int(a.level),b.uid:int(b.level)}
	for p in [a,b]:
		var foe:Dictionary=b if p.uid==a.uid else a
		p.spar_retry=w.minute+(w.Combat.COOLDOWN if claim.is_empty() else w.Competition.COOLDOWN)
		if p.hp>0:
			if medium=="ground":p.activity="rest"
			p.target=""
		if claim.is_empty():
			p.entertainment=minf(100.0,float(p.entertainment)+3.0*count);p.social=minf(100.0,float(p.social)+2.0*count)
			Relations.contact(p,foe.uid,5,w.minute,true)
		if int(damage[p.uid])>0:
			var base:float=float(w.individual.species(foe).base_exp)*float(levels[foe.uid])/5.0*0.35*minf(1.0,float(damage[p.uid])/float(w.Vitals.maximum(foe)))*0.65*w.Experience.repetition(w,p,"spar")
			w.Experience.grant(w,p,levels[foe.uid],base,"battle_practice",false,{"cohort_event":id,"enemy":foe.uid,"damage":damage[p.uid]})
	if not claim.is_empty():
		var loser:Dictionary={};var winner:Dictionary={}
		if a.hp==0 or (b.hp>0 and w.Vitals.percent(a)<w.Vitals.percent(b)-15):loser=a;winner=b
		elif b.hp==0 or (a.hp>0 and w.Vitals.percent(b)<w.Vitals.percent(a)-15):loser=b;winner=a
		if not loser.is_empty():w.Competition.yield_to(w,loser,winner,claim)
		else:w.Competition.relationship_loss(w,a,b);w.Competition.relationship_loss(w,b,a)
	w.event("cohort_bout_finished",a.uid,{"event":id,"partner":b.uid,"actions":count,"damage":damage,"medium":medium,"claim":claim.duplicate(true),"result":"knockout" if a.hp==0 or b.hp==0 else "exchange"})
	w.set_meta("cohort_bouts",int(w.get_meta("cohort_bouts",0))+1)
	return true
