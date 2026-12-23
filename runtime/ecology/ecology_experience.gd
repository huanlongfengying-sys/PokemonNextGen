extends RefCounted
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
## Only the canonical PokemonIndividual owns EXP and level. This module
## converts completed physical receipts into fractional EXP, never levels.
const SCALE:=1000000
const LEVEL_GAP:=0.8
const MATURITY:=0.96
const FOOD:Dictionary={"leaf":[2.5,5],"seed":[14.0,5],"nectar":[18.0,10],"water":[0.5,1],"pupal_reserve":[18.0,10]}
# Existing ordinary-diet calibration is 320 base EXP per full daily
# hunger budget (2.5 meals). Keep mass accounting separate from growth.
const DAILY_NUTRITION_EXP:=320.0
const ACTIVITY:Dictionary={"play_completed":true,"game_completed":true,"leisure_completed":true,"exercise_completed":true,"feed_chick":true,"courtship_completed":true,"nest_material":true,"region_crossed":true}
const CATEGORIES=["play","exercise","care","explore","escape","spar"]
static func gap_factor(level:int,source:int)->float:
	return pow(LEVEL_GAP,maxi(0,level-source))
static func maturity_factor(level:int)->float:
	return pow(MATURITY,maxi(0,level-10))
static func strength_band(level:int)->String:
	if level>=80: return "神兽级实力"
	if level>=50: return "霸主级实力"
	if level>=30: return "首领级实力"
	if level>=20: return "精英级实力"
	if level>=10: return "成熟级实力"
	return "基础成长"
static func effective(level:int,source:int,base:float,early_life:bool=false)->float:
	# Juvenile nutrition is fully useful through Lv10. From Lv11 onward
	# the grace source loses one rank per level until actual food quality
	# takes over; high-level food remains meaningfully different.
	var source_rank:int=maxi(10,source) if early_life and level<=10 else maxi(20-level,source) if early_life else source
	return maxf(0.0,base)*gap_factor(level,source_rank)*maturity_factor(level)
static func eligible(a:Dictionary)->bool:
	return a.get("alive",false) and not a.get("is_egg",true) and int(a.get("hp",0))>0 and int(a.get("level",100))<100 and not a.has("projection")
static func grant(w,a:Dictionary,source:int,base:float,reason:String,early_life:bool=false,proof:Dictionary={})->int:
	if not eligible(a) or not is_same(w.animals.get(a.uid,{}),a) or source<1 or source>100 or not is_finite(base) or base<=0: return 0
	var level:int=a.level; var old:int=a.exp
	var raw:=effective(level,source,base,early_life)
	var micro:=roundi(raw*SCALE)+int(a.get("exp_fraction",0))
	var whole:=floori(float(micro)/SCALE)
	var fraction:=micro%SCALE
	if whole>0 and not w.individual.add_experience(a,whole): return 0
	a.exp_fraction=0 if a.level>=100 else fraction
	var credited:int=int(a.exp)-old
	if credited>0:
		if w.duel_of(a.uid)=="": w.Realtime.Program.prune_chain(w,a)
		w.totals.exp_earned=int(w.totals.get("exp_earned",0))+credited
		w.event("experience_gained",a.uid,{"reason":reason,"source_level":source,"base":base,"before":old,"after":a.exp,"levels":[level,a.level],"amount":credited,"proof":proof})
	return credited
static func nutrition(w,a:Dictionary,kind:String,amount:float,source_level:int=0,retained_hunger:float=NAN)->int:
	if not FOOD.has(kind) or not is_finite(amount) or amount<=0 or not is_same(w.animals.get(a.uid,{}),a): return 0
	w.Waste.intake(w,a,kind,amount*w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))
	var row:Array=FOOD[kind]
	var base:float=amount*float(row[0])
	var proof:Dictionary={"amount":amount}
	if is_finite(retained_hunger):
		var retained:=clampf(retained_hunger,0.0,100.0)
		base=minf(base,DAILY_NUTRITION_EXP*retained/(w.Profiles.Size.DAILY_MEALS*w.Profiles.Size.MEAL_HUNGER))
		proof.retained_hunger=retained
	return grant(w,a,source_level if source_level>0 else int(row[1]),base,"nutrition:"+kind,true,proof)
static func repetition(w,a:Dictionary,category:String)->float:
	var day:=floori(float(w.minute)/1440.0)
	var usage:Dictionary=a.get("exp_activity",{})
	if usage.get("day",-1)!=day: usage={"day":day,"counts":{}}
	var n:int=usage.counts.get(category,0)
	usage.counts[category]=mini(64,n+1)
	a.exp_activity=usage
	return pow(0.8,n)
## Called only after the existing fieldwork transaction commits its credit.
## No new progression ledger: shared observation is a company experience.
static func shared_observation(w,owner:String,at:Vector2i,target:Dictionary,detail:String,site:Variant=null,site_id:String="")->Array[String]:
	var joined:Array[String]=[]
	if w.biology_pending() or not w.trainers.has(owner):return joined
	var landscape:bool=target.is_empty()
	if landscape:
		if not site is Vector2i or not w.inside(site) or w.distance(at,site)>2 or site_id=="":return joined
	elif not target.get("alive",false) or target.get("is_egg",false) or not is_same(w.animals.get(target.get("uid",""),{}),target):return joined
	var position:Vector2i=site if landscape else w.pos(target.cell)
	var subject:String=site_id if landscape else target.uid
	for uid in w.Trainer.team(w,owner):
		var a:Dictionary=w.animals.get(uid,{})
		if uid==subject:continue
		if not Partner.owned(w,a,owner) or w.Trainer.contained(a) or a.get("trainer_mode","") not in ["follow","free"]:continue
		if a.hp<=0 or a.energy<35 or a.hunger>=55 or a.thirst>=60 or a.stress>=70 or w.Defense.active(a) or w.duel_of(uid)!="":continue
		if a.activity in ["sleep","knockdown","hide"] or a.play_partner!="" or a.leisure_id!="" or not a.courtship.is_empty():continue
		if not Partner.reward_due(a,owner,"company",w.minute) or not w.Trainer.contact(w,owner,at,a,8):continue
		if w.distance(w.pos(a.cell),position)>10:continue
		# Curiosity and established familiarity determine willingness, not a
		# species script or a compulsory reward for the entire party.
		var traits:Dictionary=Traits.traits(a)
		if float(traits.curiosity)*0.60+w.Trainer.willingness(a,owner)*0.40<0.28:continue
		# Respond to an observation invitation using the existing social gaze.
		# Moving animals keep their motor direction; stationary partners may
		# turn only toward a physically detectable target, then must perceive it.
		if landscape:
			# A stationary landmark does not require combat target admission.
			# Use the same eye position, vision range and terrain ray, and do
			# not manufacture an animal or a new sensory channel.
			if a.has("underground") or w.Profiles.aquatic_resident(a):continue
			var eye:Vector3=w.Birds.Life.Perception.eye(w,a)
			var point:=Vector3(position.x*32.0,position.y*32.0,8.0)
			if eye.distance_to(point)>w.Birds.Life.Perception.range_px(w,a) or not w.Habitat.sight_clear(w,eye,point):continue
			if not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air"):w.Social.face(w,a,{"cell":w.xy(position)})
			else:
				var forward:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
				var offset:=Vector2(point.x-eye.x,point.y-eye.y)
				if offset.length()>32.0 and forward.dot(offset.normalized())< -0.35:continue
		elif not w.Realtime.Cognition.visible(w,a,target):
			if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("underground") or not w.Trainer.physical_contact(w,w.pos(a.cell),target,10):continue
			var facing:int=a.direction
			w.Social.face(w,a,target)
			if not w.Realtime.Cognition.visible(w,a,target):a.direction=facing;continue
		if not Partner.note(w,a,owner,"company",detail):continue
		w.Profiles.Size.pay_energy(a,a.energy-3.0)
		w.Trainer.record(w,a,"partner_shared_observation",{"trainer":owner,"target":subject,"detail":detail.left(96)})
		joined.append(uid)
	for uid in joined:
		for other in joined:
			if uid==other:continue
			var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[other]
			if not w.Realtime.Cognition.visible(w,a,b):continue
			w.Relations.contact(a,other,5,w.minute,true)
			Traits.learn_lived(a,"team",5)
	return joined
# These events are emitted by the existing damage, injury and research
# owners. The original memory ring supplies identity and time evidence.
static func lived_event(w,a:Dictionary,kind:String,d:Dictionary)->void:
	if not a.get("alive",false) or a.get("is_egg",false) or a.has("projection"):return
	match kind:
		"hit":
			var session:Dictionary=w.duels.get(d.get("session",""),{})
			var hostile:bool=d.get("hostile",false) or session.get("hostile",false) or ["predator","defender","bird_conflict","rampage"].any(func(k):return session.has(k))
			var foe:String=d.get("attacker","")
			if hostile and w.animals.has(foe) and int(d.get("amount",0))>=maxi(1,ceili(w.Vitals.maximum(a)*0.25)) and a.hp>0:
				Traits.learn_lived(a,"trauma",1)
				w.Relations.remember(a,{"kind":"life_trauma","minute":w.minute,"data":{"foe":foe,"hit":int(d.serial)}})
		"wound_healed":Traits.learn_lived(a,"resolve",1)
		"skill_mastered":
			Traits.learn_lived(a,"research",1)
			var key:String=w.Realtime.Program.recipe_key(d.get("recipe",{}))
			for m in a.get("memories",[]):
				if m.kind=="life_research_plan" and m.data.get("recipe")==key:Traits.learn_lived(a,"invention",1);break
# A bounded receipt index survives eviction of the presentation memory ring.
# One rule for either kind of outcome. Historical saves lazily seed it from
# their existing real outcome memories; no retroactive title or XP award.
static func outcome_row(a:Dictionary,key:String)->Dictionary:
	var row:Dictionary=a.get("life_outcomes",{}).get(key,{})
	if not row.is_empty():return row
	row={"subjects":{},"witnesses":[]}
	for m in a.get("memories",[]):
		if m.kind!="life_overcame" or m.data.get("reason")!=key:continue
		var foe:String=m.data.foe
		row.subjects[foe]=int(m.minute)
		if foe not in row.witnesses and row.witnesses.size()<3:row.witnesses.append(foe)
	return row
static func overcome(w,a:Dictionary,foe:String,key:String)->bool:
	if key not in ["escape","upset"] or not w.animals.has(foe) or foe==a.uid or not a.get("alive",false) or a.hp<=0 or a.is_egg or a.has("projection"):return false
	var row:=outcome_row(a,key);var subjects:Dictionary=row.subjects
	if subjects.has(foe) and w.minute-int(subjects[foe])<720:return false
	for uid in subjects.keys():
		if w.minute-int(subjects[uid])>=720:subjects.erase(uid)
	if subjects.size()>=96:return false
	subjects[foe]=w.minute
	if foe not in row.witnesses and row.witnesses.size()<3:row.witnesses.append(foe)
	var rows:Dictionary=a.get("life_outcomes",{});rows[key]=row;a.life_outcomes=rows
	Traits.learn_lived(a,key,1)
	w.Relations.remember(a,{"kind":"life_overcame","minute":w.minute,"data":{"foe":foe,"reason":key}})
	if row.witnesses.size()>=3 and Traits.lived(a,"legend_"+key)==0:
		Traits.learn_lived(a,"legend_"+key,1)
		w.event("individual_acclaim",a.uid,{"reason":key,"opponents":row.witnesses.duplicate()})
	return true
# A witnessed feeding is an actual competition for social attention.
# Hungry witnesses may seek contact; no automatic hostility or owner change.
static func witnessed_care(w,a:Dictionary,owner:String)->void:
	if not Partner.owned(w,a,owner) or w.Trainer.contained(a):return
	for uid in w.Trainer.team(w,owner):
		if uid==a.uid:continue
		var b:Dictionary=w.animals.get(uid,{})
		if not available_companion(w,b) or b.social>=45 or b.hunger<15 or not w.Realtime.Cognition.visible(w,b,a):continue
		if b.get("memories",[]).any(func(m):return m.kind=="life_attention" and w.minute-int(m.minute)<180):continue
		if w.Trainer.willingness(b,owner)<0.25:continue
		w.Relations.remember(b,{"kind":"life_attention","minute":w.minute,"data":{"owner":owner,"other":a.uid}})
		b.social=maxf(0.0,float(b.social)-5.0)
		w.event("partner_attention_sought",b.uid,{"owner":owner,"other":a.uid})
# One social request shares the normal movement owner with following and
# excursions. Only a perceived, present owner is a valid destination.
static func attention_request(a:Dictionary,owner:String,now:int)->Dictionary:
	for i in range(a.get("memories",[]).size()-1,-1,-1):
		var m:Dictionary=a.memories[i]
		if m.data.get("owner","")!=owner:continue
		if m.kind=="life_attention_arrived":return {}
		if m.kind=="life_attention" and now-int(m.minute)<=120:return m
	return {}
static func owner_body(w,owner:String)->Dictionary:
	var uid:String=w.get_meta("native_player_uid","") if owner==w.Trainer.PLAYER else owner.trim_prefix("trainer:human:") if owner.begins_with("trainer:human:") else ""
	var a:Dictionary=w.animals.get(uid,{})
	return a if not a.is_empty() and a.alive and a.hp>0 and w.visible_body(a) and not a.has("containment") else {}
# The former partner must still be wild and remember this specific owner.
# Recognition grants neither custody nor a party slot.
static func former_affection(w,a:Dictionary,owner:String)->bool:
	return a.get("custody","")=="wild" and not a.get("partner_story",{}).is_empty() and a.get("alive",false) and not a.get("is_egg",false) and not a.has("projection") and Partner.count(a,owner,"joined")>0 and Partner.count(a,owner,"company")>=3 and w.Trainer.willingness(a,owner)>=0.65 and w.Relations.interaction_attitude(a,owner,w.minute)>=0
static func social_available(w,a:Dictionary)->bool:
	return w.Profiles.mobile(a) and a.hp>0 and a.energy>=45 and a.hunger<39 and a.thirst<50 and a.stress<70 and not w.Injury.needs_rest(a) and not w.Defense.active(a) and w.duel_of(a.uid)=="" and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and not a.has("underground") and a.attached=="" and a.activity not in ["sleep","knockdown","hide"]
static func attention_tick(w,a:Dictionary)->bool:
	var former:bool=a.get("custody","")=="wild"
	var owner:String=a.get("trainer_id","")
	if former:
		if a.get("partner_story",{}).is_empty() or a.has("region_journey") or not social_available(w,a):return false
		# Player plus a currently pursued former NPC, no global trainer scan.
		owner=str(a.get("target","")) if w.Trainer.trainer_id(str(a.get("target",""))) else w.Trainer.PLAYER
		if not former_affection(w,a,owner):return false
	elif not available_companion(w,a):return false
	var request:=attention_request(a,owner,w.minute)
	if request.is_empty():
		# Strong, earned familiarity may motivate reunion independently of
		# feeding. A healthy content partner need not constantly follow.
		if not w.optional_due(a,30) or (not former and a.social>=35) or w.Trainer.willingness(a,owner)<0.65 or Partner.count(a,owner,"company")<3:return false
		if a.get("memories",[]).any(func(m):return m.kind in ["life_attention","life_attention_arrived"] and m.data.get("owner")==owner and w.minute-int(m.minute)<180):return false
	var hero:=owner_body(w,owner)
	if hero.is_empty() or not w.Realtime.connected_pair(w,a,hero):return false
	var at:Vector2i=w.pos(hero.cell);var here:Vector2i=w.pos(a.cell)
	if request.is_empty():
		# Reunion requests require the same physical perception as rescue.
		if not w.Realtime.Cognition.visible(w,a,hero):return false
		var detail:Dictionary={"owner":owner,"other":hero.uid}
		w.Relations.remember(a,{"kind":"life_attention","minute":w.minute,"data":detail})
		w.event("partner_reunion_sought",a.uid,detail)
	if w.Trainer.physical_contact(w,at,a,2):
		w.Social.face(w,a,hero)
		# Physical arrival is not player consent or a free trust reward.
		# The ordinary greet/feed transaction remains the bond authority.
		w.Profiles.Size.pay_energy(a,maxf(0.0,float(a.energy)-1.0))
		a.social=minf(100.0,float(a.social)+4.0);a.target=""
		var detail:Dictionary={"owner":owner,"other":hero.uid,"cell":a.cell.duplicate()}
		w.Relations.remember(a,{"kind":"life_attention_arrived","minute":w.minute,"data":detail})
		w.event("partner_attention_arrived",a.uid,detail)
		if former:w.event("former_partner_reunion",a.uid,detail)
		return true
	var options:Array=[]
	for d in w.DIRS:
		var p:Vector2i=at+d*2
		if w.inside(p) and w.walkable(p) and w.SpatialMotion.landing_clear(w,a,p) and w.Defense.risk_cost(w,a,p)<=0:options.append(p)
	options.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	for p in options:
		w.approach(a,{"id":owner,"goal":p},"fly" if w.Profiles.flies(a) else "crawl")
		if a.has("rt_walk") or a.has("rt_space"):return true
	return false
static func available_companion(w,a:Dictionary)->bool:
	var owner:String=a.get("trainer_id","")
	return owner!="" and Partner.owned(w,a,owner) and a.get("trainer_mode","") in ["follow","free"] and not w.Trainer.contained(a) and social_available(w,a)
static func excursion_memory(a:Dictionary)->Dictionary:
	for i in range(a.get("memories",[]).size()-1,-1,-1):
		var m:Dictionary=a.memories[i]
		if m.kind=="life_excursion":return m
	return {}
static func excursion_mark(w,a:Dictionary,data:Dictionary,phase:String)->void:
	var d:=data.duplicate(true);d.phase=phase
	w.Relations.remember(a,{"kind":"life_excursion","minute":w.minute,"data":d})
	w.event("partner_excursion_"+phase,a.uid,d)
static func excursion_tick(w,a:Dictionary)->bool:
	# Free-roaming partners may undertake a local outing. The existing
	# custody, anchor, pathfinding, energy and movement owner are unchanged.
	if a.get("custody","")!="trainer" or a.get("trainer_mode","")!="free" or w.Profiles.aquatic_resident(a):return false
	var m:=excursion_memory(a);var d:Dictionary=m.get("data",{});var owner:String=a.trainer_id
	var region:String=w.get_meta("region_id","");var here:Vector2i=w.pos(a.cell)
	var active:bool=d.get("phase","") in ["outbound","returning"] and d.get("owner","")==owner and d.get("region","")==region and d.get("anchor",[])==a.trainer_anchor
	if active and (int(d.get("until",0))<w.minute or not available_companion(w,a)):
		# Needs and danger regain the same ordinary decision slot.
		excursion_mark(w,a,d,"interrupted");return false
	if not available_companion(w,a):return false
	var home:Vector2i=w.pos(a.trainer_anchor)
	if not active:
		if w.minute%60!=0 or (not m.is_empty() and w.minute-int(m.minute)<1440) or a.energy<80 or a.hunger>=20 or a.thirst>=25 or Traits.curiosity(a)<65 or w.distance(here,home)>3:return false
		var offset:=posmod(hash(a.uid+":"+str(int(w.minute/1440))),w.DIRS.size())
		for i in range(w.DIRS.size()):
			var dest:Vector2i=home+w.DIRS[(i+offset)%w.DIRS.size()]*8
			# The old WEST/EAST seam is presentation inside this single model.
			# Real collision/path admission governs it, not a second ownership rule.
			if not w.inside(dest) or not w.walkable(dest) or not w.SpatialMotion.landing_clear(w,a,dest) or w.Defense.risk_cost(w,a,dest)>0:continue
			w.approach(a,{"id":owner,"goal":dest},"fly" if w.Profiles.flies(a) else "crawl")
			if not a.has("rt_walk") and not a.has("rt_space"):continue
			d={"owner":owner,"region":region,"anchor":a.trainer_anchor.duplicate(),"goal":w.xy(dest),"until":w.minute+180,"started":w.minute}
			excursion_mark(w,a,d,"outbound");return true
		return false
	var goal:Vector2i=w.pos(d.goal)
	if d.phase=="outbound" and here==goal:
		d=d.duplicate(true);d.phase="returning";excursion_mark(w,a,d,"returning")
	if d.phase=="returning":
		if w.distance(here,home)<=2:
			Traits.learn_lived(a,"explore",30);excursion_mark(w,a,d,"returned");a.target="";return false
		var choices:Array=[]
		for dir in w.DIRS:
			var dest:Vector2i=home+dir
			if w.inside(dest) and w.walkable(dest) and w.SpatialMotion.landing_clear(w,a,dest):choices.append(dest)
		choices.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		for dest in choices:
			w.approach(a,{"id":owner,"goal":dest},"fly" if w.Profiles.flies(a) else "crawl")
			if a.has("rt_walk") or a.has("rt_space"):return true
		return false
	w.approach(a,{"id":owner,"goal":goal},"fly" if w.Profiles.flies(a) else "crawl")
	return a.has("rt_walk") or a.has("rt_space")
static func rescue_tick(w,a:Dictionary)->bool:
	if not available_companion(w,a) or not w.realtime_combat_enabled:return false
	var owner:String=a.trainer_id
	var hero:=owner_body(w,owner)
	var hero_id:String=hero.get("uid","")
	if hero.is_empty() or not hero.alive or hero.hp<=0 or not w.Realtime.connected_pair(w,a,hero):return false
	var threat:Dictionary=hero.get("defense",{})
	var sid:String=w.duel_of(hero_id);var s:Dictionary=w.duels.get(sid,{})
	var foe_id:String=str(threat.get("source","")) if threat.get("kind","") in ["hit","predator"] and w.minute-int(threat.get("last_seen",-999))<=15 else ""
	if s.get("hostile",false) and s.get("group",false):
		for uid in s.ids:
			var motor:Dictionary=s.rt.motors[uid]
			if w.Realtime.Group.opposing(s,uid,hero_id) and motor.get("opponent","")==hero_id and motor.phase in ["windup","dash"]:foe_id=uid;break
	var foe:Dictionary=w.animals.get(foe_id,{})
	if foe.is_empty() or not foe.alive or foe.hp<=0 or foe.get("trainer_id","")==owner or not w.Realtime.Cognition.visible(w,a,foe):return false
	if w.Trainer.willingness(a,owner)*0.55+float(Traits.traits(a).courage)*0.25+float(Traits.traits(a).cooperation)*0.20<0.52:return false
	if w.Vitals.percent(a)<65 or Traits.fear(a,foe_id,w.minute)>0.20:return false
	if not w.Realtime.Group.live_member(w,a) or not w.Realtime.Group.live_member(w,foe) or not w.Realtime.connected_pair(w,a,foe):return false
	var other:String=w.duel_of(foe_id)
	if other!="" and not w.Realtime.Group.bridge_possible(w,a,foe):return false
	var edge:Dictionary={"source":a.uid,"target":foe_id,"self_intent":true}
	if w.field_requests.any(func(q):return q.edge==edge):return true
	w.event("actor_engagement_intent",a.uid,{"edge":edge,"reason":"partner_rescue","protected":hero_id})
	var ok:bool=w.Realtime.Group.request(w,a,foe,edge) if other!="" else w.Realtime.Group.start(w,[a.uid,foe_id],true,[edge])
	if ok:w.Relations.remember(a,{"kind":"life_rescue_intent","minute":w.minute,"data":{"owner":owner,"foe":foe_id,"protected":hero_id}})
	return ok
static func rescue_contact(w,a:Dictionary,s:Dictionary,receipt:Dictionary)->void:
	if not s.get("hostile",false) or a.get("custody","")!="trainer":return
	for i in range(a.get("memories",[]).size()-1,-1,-1):
		var m:Dictionary=a.memories[i]
		if m.kind!="life_rescue_intent":continue
		if w.minute-int(m.minute)>30 or m.data.get("owner","")!=a.trainer_id or m.data.get("foe","")!=receipt.target:return
		if Partner.note(w,a,a.trainer_id,"rescue",str(m.data.protected)):
			Traits.learn_lived(a,"team",10)
			w.event("partner_rescue_contact",a.uid,{"protected":m.data.protected,"foe":receipt.target,"serial":receipt.serial})
		return
static func activity(w,a:Dictionary,kind:String,d:Dictionary)->void:
	if not eligible(a) or not ACTIVITY.has(kind) or w.duel_of(a.uid)!="": return
	var base:=0.0; var level:=10; var category:="play"
	match kind:
		"play_completed","game_completed","leisure_completed":
			if d.get("role","performer")=="watcher": return
			var minutes:float=clampf(float(d.get("minutes",0)),0.0,180.0)
			var strenuous:bool=str(d.get("mode","")) in ["chase","race","hop","roll","tree_circuit","glide_course","dive_course","obstacle_course","formation_flight","stretching"]
			category="exercise" if strenuous else "play"
			base=minutes*(1.0 if strenuous else 0.5)
			level=15 if strenuous else 10
		"exercise_completed":
			if d.get("session","")!="": return # same leisure session pays once on completion
			if not d.get("route") is Array or d.route.size()<2: return
			category="exercise"; level=15; base=minf(20.0,float(d.route.size())*2.0)
		"feed_chick":
			category="care"; level=15; base=clampf(float(d.get("amount",0)),0.0,5.0)*2.0
		"courtship_completed":
			category="care"; level=10; base=10.0
		"nest_material":
			category="care"; level=15; base=clampf(float(d.get("amount",0)),0.0,10.0)
		"region_crossed":
			var region:String=str(d.get("to",""))
			if region=="" or not w.inside(w.pos(a.cell)) or str(w.region_id(w.pos(a.cell)))!=region: return
			var seen:Array=a.get("exp_regions",[])
			if region in seen: return
			seen.append(region); a.exp_regions=seen
			Traits.learn_lived(a,"explore",5)
			category="explore"; level=10; base=20.0
			var owner:String=a.get("trainer_id","")
			# The formal atlas transfer owns travel milestones and its 72-hour
			# destination cooldown. A local map seam is only exploration XP.
			if not w.expanded_formal_kanto and owner==w.Trainer.PLAYER and w.Trainer.contact(w,owner,w.player_obstacle,a,6):
				Partner.note(w,a,owner,"travel",region)
	if base<=0: return
	grant(w,a,level,base*repetition(w,a,category),kind,true,{"category":category})
	if kind=="play_completed" and w.animals.has(d.get("partner")):
		var partner:Dictionary=w.animals[d.partner]
		if eligible(partner) and partner.get("play_partner","")==a.uid and int(partner.get("play_minutes",0))==int(d.minutes):
			grant(w,partner,level,base*repetition(w,partner,category),kind,true,{"category":category,"partner":a.uid})
static func escape(w,a:Dictionary,d:Dictionary)->void:
	if not a.get("alive",false) or a.get("is_egg",false) or a.hp<=0 or a.has("projection") or d.get("kind") not in ["enemy","predator","hit"] or not w.animals.has(d.get("source")): return
	var foe:Dictionary=w.animals[d.source]
	if not d.get("origin") is Array or d.origin.size()!=2: return
	if d.phase!="hidden" and w.distance(w.pos(d.origin),w.pos(a.cell))<2: return
	if d.get("countered",false): return # actual combat settlement owns reward
	if not overcome(w,a,foe.uid,"escape"):return
	grant(w,a,int(foe.level),maxf(5.0,float(w.individual.species(foe).base_exp)*float(foe.level)/25.0)*repetition(w,a,"escape"),"escape",false,{"enemy":foe.uid})
static func settle_combat(w,s:Dictionary,result:String)->void:
	# Called only at removal of an authoritative session. A second finish
	# cannot pay; no experience on attack starts, misses or fake victories.
	if result not in ["knockout","round_limit","interrupted"]: return
	if s.get("group",false):
		settle_group(w,s); return
	var rows:Dictionary={}
	for e in w.recent_events("battle_action"):
		if e.data.get("session")!=s.id or e.uid not in s.ids or e.data.get("target") not in s.ids or e.data.get("effect") not in ["damage","combo"]: continue
		var amount:int=int(e.data.get("combo_damage",e.data.get("damage",0)))
		if amount<=0: continue
		var row:Dictionary=rows.get(e.uid,{"damage":0,"ko":false})
		row.damage+=amount; row.ko=bool(row.ko) or int(e.data.hp_after)==0
		rows[e.uid]=row
	var contest_owners:Array=w.HumanNPC.contest_settle(w,s,result,rows)
	# Freeze pre-settlement opponent levels before either participant grows.
	var levels:Dictionary={}; var records:Dictionary={}; var max_hp:Dictionary={}
	for uid in s.ids:
		levels[uid]=int(w.animals[uid].level); records[uid]=w.individual.species(w.animals[uid])
		max_hp[uid]=int(w.individual.stats(w.animals[uid]).HP)
	for uid in s.ids:
		if not rows.has(uid): continue
		var a:Dictionary=w.animals[uid]; var foe_id:String=s.ids[1] if uid==s.ids[0] else s.ids[0]
		var b:Dictionary=w.animals[foe_id]; var row:Dictionary=rows[uid]
		var won:bool=result=="knockout" and row.ko and int(b.hp)==0
		if rows.has(foe_id) and a.get("trainer_id","")!="" and a.get("trainer_id","")==b.get("trainer_id","") and not s.get("hostile",false):
			if not a.get("memories",[]).any(func(m):return m.kind=="life_rivalry" and m.data.get("foe")==foe_id and w.minute-int(m.minute)<720):
				w.Relations.contact(a,foe_id,5,w.minute,true);Traits.learn_lived(a,"rivalry",1)
				w.Relations.remember(a,{"kind":"life_rivalry","minute":w.minute,"data":{"foe":foe_id}})
		if won and a.alive and a.hp>0 and int(levels[foe_id])>=int(levels[uid])+5:overcome(w,a,foe_id,"upset")
		var owner:String=a.get("trainer_id","")
		if a.alive and a.hp>0 and owner!="" and (owner in contest_owners or owner in [str(s.get("trainer_bout","")),str(s.get("field_trainer",""))]):
			var opponent:String=w.Profiles.name_of(b.species_id)+" Lv.%d"%int(levels[foe_id])
			# A weak captive or the same repeated opponent is not a new
			# milestone. Normal XP is still owned by the native gap rule.
			if int(levels[foe_id])>=maxi(1,int(levels[uid])-5):
				var earned:=Partner.earned(w,a,owner,"victory" if won else "practice",opponent,foe_id,720)
				if earned and won and int(levels[foe_id])>=int(levels[uid])+5:Partner.note(w,a,owner,"upset",opponent)
				if earned and won and float(a.hp)+float(a.get("hp_residual",0))<=float(max_hp[uid])*0.2:Partner.note(w,a,owner,"resolve",opponent)
		if not eligible(a): continue
		var hostile:bool=s.has("predator") or s.has("defender") or s.has("bird_conflict") or s.has("rampage")
		var base:float=float(records[foe_id].base_exp)*float(levels[foe_id])/5.0
		if not won:
			base*=0.35*minf(1.0,float(row.damage)/maxf(1.0,float(max_hp[foe_id])))
		if not hostile: base*=0.65*repetition(w,a,"spar")
		grant(w,a,int(levels[foe_id]),base,"battle_victory" if won else "battle_practice",false,{"session":s.id,"enemy":foe_id,"damage":row.damage})
		if won:
			var p=w.individual.unit(a)
			for stat in records[foe_id].get("evs",{}):
				p.add_ev(str(stat),floori(float(records[foe_id].evs[stat])*gap_factor(int(levels[uid]),int(levels[foe_id]))))
static func settle_group(w,s:Dictionary)->void:
	var rows:Dictionary={}
	for e in w.recent_events("hit"):
		var d:Dictionary=e.data
		if d.get("session")!=s.id or d.get("attacker") not in s.ids or e.uid not in s.ids: continue
		var key:String=d.attacker+"|"+e.uid
		rows[key]=int(rows.get(key,0))+int(d.amount)
	var levels:Dictionary={}; var caps:Dictionary={}; var species:Dictionary={}
	for uid in s.ids:
		levels[uid]=int(w.animals[uid].level); caps[uid]=int(w.individual.stats(w.animals[uid]).HP); species[uid]=w.individual.species(w.animals[uid])
	for uid in s.ids:
		var a:Dictionary=w.animals[uid]
		var owner:String=a.get("trainer_id","")
		if a.alive and a.hp>0 and owner!="" and s.get("conflict_edges",[]).any(func(e):return e.get("source")==uid and e.get("intent")==owner) and s.ids.any(func(foe):return int(rows.get(uid+"|"+foe,0))>0):
			var opponents:Array=s.ids.filter(func(foe):return int(rows.get(uid+"|"+foe,0))>0 and int(levels[foe])>=maxi(1,int(levels[uid])-5) and w.Realtime.Group.opposing(s,uid,foe))
			opponents.sort()
			if not opponents.is_empty():Partner.earned(w,a,owner,"practice","多人实战",str(opponents[0]),720)
		if not eligible(a): continue
		for foe in s.ids:
			var amount:int=int(rows.get(uid+"|"+foe,0))
			if amount<=0: continue
			var base:float=float(species[foe].base_exp)*float(levels[foe])/5.0*0.35*minf(1.0,float(amount)/maxf(1.0,float(caps[foe])))*0.65*repetition(w,a,"spar")
			grant(w,a,int(levels[foe]),base,"battle_practice",false,{"session":s.id,"enemy":foe,"damage":amount})
static func valid(w,a:Dictionary,now:int)->bool:
	if not Partner.valid(a,now):return false
	if a.has("life_outcomes"):
		var ledger:Variant=a.life_outcomes
		if not ledger is Dictionary or ledger.size()>2 or ledger.is_empty():return false
		for key in ledger:
			var row:Variant=ledger[key]
			if key not in ["escape","upset"] or not row is Dictionary or row.size()!=2 or not row.get("subjects") is Dictionary or row.subjects.size()>96 or not row.get("witnesses") is Array or row.witnesses.is_empty() or row.witnesses.size()>3:return false
			var seen:Dictionary={}
			for uid in row.witnesses:
				if not uid is String or uid==a.uid or uid.is_empty() or uid.length()>96 or seen.has(uid):return false
				seen[uid]=true
			for uid in row.subjects:
				if not uid is String or uid==a.uid or uid.is_empty() or uid.length()>96 or not w.Combat.integral(row.subjects[uid]) or row.subjects[uid]<0 or row.subjects[uid]>now:return false

	if a.has("move_memory"):
		if not a.move_memory is Dictionary or a.move_memory.size()>100: return false
		for move in a.move_memory:
			var row:Variant=a.move_memory[move]
			if (not w.Realtime.Program.Capability.internal(str(move)) and not w.individual.catalog.has_record("moves",str(move))) or not row is Dictionary or row.size()!=4: return false
			for k in ["seen","hit","avoided","last_serial"]:
				if not w.Combat.integral(row.get(k)) or row[k]<0: return false
			if row.seen<1 or row.seen>10000 or row.hit+row.avoided>row.seen or row.last_serial<row.seen: return false
	if a.has("exp_fraction") and (not w.Combat.integral(a.exp_fraction) or a.exp_fraction<0 or a.exp_fraction>=SCALE or (a.level>=100 and a.exp_fraction!=0)): return false
	if a.has("exp_activity"):
		var d:Variant=a.exp_activity
		if not d is Dictionary or not w.Combat.integral(d.get("day")) or d.day<0 or d.day>floori(float(now)/1440.0) or not d.get("counts") is Dictionary: return false
		for k in d.counts:
			if k not in CATEGORIES or not w.Combat.integral(d.counts[k]) or d.counts[k]<1 or d.counts[k]>64: return false
	if a.has("exp_regions"):
		if not a.exp_regions is Array or a.exp_regions.size()>2: return false
		var seen:Dictionary={}
		for r in a.exp_regions:
			if r not in [str(w.WEST_ID),str(w.EAST_ID)] or seen.has(r): return false
			seen[r]=true
	return true
static func move_familiarity(a:Dictionary,move:String)->float:
	var row:Dictionary=a.get("move_memory",{}).get(move,{})
	var evidence:=float(row.get("seen",0))+0.5*float(row.get("hit",0))+0.75*float(row.get("avoided",0))
	var smart:=clampf(float(a.get("contest",{}).get("smart",0))/255.0,0,1)
	return 1.0-exp(-evidence/(20.0-12.0*smart))
static func observe_move(a:Dictionary,move:String,serial:int,hit:bool,avoided:bool)->bool:
	if serial<=0 or a.is_egg or move=="" or (hit and avoided): return false
	var ledger:Dictionary=a.get("move_memory",{})
	if not ledger.has(move) and ledger.size()>=100:
		var oldest:="";var first:=9223372036854775807
		for k in ledger:
			if int(ledger[k].last_serial)<first:first=int(ledger[k].last_serial);oldest=k
		ledger.erase(oldest)
	var row:Dictionary=ledger.get(move,{"seen":0,"hit":0,"avoided":0,"last_serial":0})
	if serial<=int(row.last_serial): return false
	row.last_serial=serial
	if int(row.seen)<10000:
		row.seen=int(row.seen)+1
		if hit: row.hit=int(row.hit)+1
		if avoided: row.avoided=int(row.avoided)+1
	ledger[move]=row; a.move_memory=ledger
	return true
