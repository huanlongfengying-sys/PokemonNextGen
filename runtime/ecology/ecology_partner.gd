extends RefCounted
## A read-only appraisal and a bounded record of completed shared events.
## IV, aptitude, size, EXP, skills and pair relationships remain authoritative.
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const GENES={"learning":"学习","energy":"能量","reaction":"反应","fertility":"繁殖"}
const LABELS={"joined":"初次结伴","company":"共同相处","food":"投喂树果","care":"接受照料","victory":"共同获胜","practice":"共同实战","training":"招式训练","upset":"以弱胜强","resolve":"逆境取胜","travel":"共同探索","rescue":"共同解围"}
const INTERVALS={"joined":0,"company":120,"food":180,"care":180,"victory":60,"practice":180,"training":180,"upset":0,"resolve":0,"travel":60,"rescue":180}
const WEIGHTS={"joined":0,"company":1,"food":1,"care":2,"victory":2,"practice":1,"training":1,"upset":0,"resolve":0,"travel":1,"rescue":3}
static func visible_clue(a:Dictionary)->String:
	if a.get("is_egg",false) or not a.get("alive",false) or a.get("species_id","")=="HUMAN":return ""
	var q:=Size.percentile(a)
	if q<0.01:return "极小体型"
	if q>=0.99:return "极大体型"
	# Learning/reaction potential is not visible simply by being nearby.
	# Only a proven practice record or repeated combat observation exposes
	# a clue; detailed genetics remain in the deliberate appraisal.
	var genes:Dictionary=a.get("birth_aptitude",{})
	if int(genes.get("learning",50))>=85:
		for minutes in a.get("practice_minutes",{}).values():
			if int(minutes)>=60:return "异常熟练的动作"
	if int(genes.get("reaction",50))>=85:
		for m in a.get("move_memory",{}).values():
			if int(m.get("avoided",0))>=3:return "敏锐的闪避反应"
	for e in a.get("memories",[]):
		if e.kind=="ability_revealed" and e.data.get("ability","")==a.get("ability",""):return "显露特殊战斗特性"
	return ""
static func appraisal(w,a:Dictionary)->Array[String]:
	var out:Array[String]=[]
	if a.get("shiny",false):out.append("异色")
	var q:=Size.percentile(a)
	if q<0.01 or q>=0.99:out.append(Size.label(a)+"体型")
	var genes:Dictionary=a.get("birth_aptitude",{})
	for k in GENES:
		var n:int=genes.get(k,50)
		if n>=85:out.append(GENES[k]+"天赋 %d"%n)
	var sum:=0;var perfect:=0
	for v in a.get("iv",{}).values():
		sum+=int(v);perfect+=int(int(v)==31)
	if sum>=145:out.append("优秀综合个体值 %d/186"%sum)
	if perfect>=2:out.append("%d项满个体值"%perfect)
	var spec:Dictionary=w.individual.species(a)
	if a.get("ability","") in spec.get("hidden_abilities",[]) and not a.get("ability","") in spec.get("abilities",[]):out.append("隐藏特性")
	if not a.get("inherited_moves",a.get("birth_moves",{}).get("moves",[])).is_empty():out.append("遗传招式")
	return out
static func owned(w,a:Dictionary,owner:String)->bool:
	return a.get("custody","")=="trainer" and a.get("trainer_id","")==owner and w.trainers.has(owner) and is_same(w.animals.get(a.get("uid",""),{}),a) and a.get("alive",false) and not a.get("is_egg",false) and not a.has("projection") and a.get("species_id","")!="HUMAN"
static func appraisal_guidance(a:Dictionary)->String:
	var g:Dictionary=a.get("birth_aptitude",{})
	var out:Array[String]=[]
	var q:=Size.percentile(a)
	if q<0.01 or q>=0.99:out.append("体型食量约为同种标准的 %.2f 倍"%Size.demand(a))
	if int(g.get("learning",50))>=85:out.append("有效靶练额外 +1 努力值")
	if int(g.get("energy",50))>=85:out.append("能量熟练成长系数 %.2f"%(0.70+0.006*float(g.energy)))
	if int(g.get("reaction",50))>=85:out.append("同等状态下基础反应耗时约 %.0f%%"%(100.0*(1.25-0.005*float(g.reaction))))
	if int(g.get("fertility",50))>=85:out.append("高繁殖资质可遗传，仍需适配亲代与环境")
	return "；".join(out)
static func reward_due(a:Dictionary,owner:String,kind:String,now:int)->bool:
	var row:=owner_row(a,owner,kind)
	return row.get("trainer","")!=owner or int(row.get("reward",-1))<0 or now-int(row.reward)>=int(INTERVALS[kind])
static func owner_row(a:Dictionary,owner:String,kind:String)->Dictionary:
	var history:Dictionary=a.get("partner_story",{})
	var row:Dictionary=history.get(kind,{})
	if row.get("trainer","")==owner:return row
	return history.get(kind+"|"+owner,{})
static func note(w,a:Dictionary,owner:String,kind:String,detail:String="",bonus:int=0)->bool:
	if not LABELS.has(kind) or not owned(w,a,owner):return false
	var history:Dictionary=a.get("partner_story",{})
	var previous:Dictionary=history.get(kind,{})
	var row:=owner_row(a,owner,kind)
	if row.is_empty():row={"trainer":owner,"first":w.minute,"last":w.minute,"reward":-1,"count":0,"detail":""}
	if kind=="joined" and int(row.count)>0:return false
	var old_traits:Array[String]=[]
	if kind in ["company","care","victory","training","resolve","travel","rescue"]:old_traits=specialties(a,owner)
	var due:=reward_due(a,owner,kind,w.minute)
	if kind in ["company","travel","care","food","rescue"] and not due:return false
	row.last=w.minute;row.count=mini(1000000,int(row.count)+1);row.detail=detail.left(96)
	if due and int(WEIGHTS[kind])>0:
		var t:=Traits.traits(a)
		var weight:int=WEIGHTS[kind]+clampi(bonus,0,1)
		if kind=="company" and float(t.social)>=0.65:weight+=1
		if kind=="victory" and float(t.courage)>=0.65:weight+=1
		# Comfort and food can establish familiarity, but cannot buy
		# complete trust. Higher trust needs shared action and adversity.
		if kind in ["company","food","care"]:
			weight=mini(weight,maxi(0,(36-int(a.get("relationships",{}).get(owner,{}).get("trust",0)))/2))
		if weight>0:Relations.interaction(a,owner,"partner_"+kind,weight,w.minute)
		row.reward=w.minute
	if not previous.is_empty() and previous.trainer!=owner:history[kind+"|"+str(previous.trainer)]=previous
	history.erase(kind+"|"+owner)
	history[kind]=row;a.partner_story=history
	if kind in ["company","care","victory","training","resolve","travel","rescue"]:
		var unlocked:Array=specialties(a,owner).filter(func(t):return t not in old_traits)
		if not unlocked.is_empty():w.event("partner_growth",a.uid,{"trainer":owner,"specialties":unlocked,"reason":kind})
	return true
static func count(a:Dictionary,owner:String,kind:String)->int:
	var row:=owner_row(a,owner,kind)
	return int(row.get("count",0)) if row.get("trainer","")==owner else 0
## Only completed source transactions use this gate. Keep recent subjects
## on the existing owner/kind row so ordinary memory eviction cannot replay
## a milestone. The interval limits bound the table (travel <=72 entries).
static func earned(w,a:Dictionary,owner:String,kind:String,detail:String,subject:String,minutes:int)->bool:
	if kind not in ["victory","practice","travel","training"] or subject.is_empty() or subject.length()>96 or not reward_due(a,owner,kind,w.minute):return false
	var subjects:Dictionary=owner_row(a,owner,kind).get("subjects",{}).duplicate()
	if subjects.has(subject) and w.minute-int(subjects[subject])<minutes:return false
	if kind in ["victory","practice"]:
		var adjacent:Dictionary=owner_row(a,owner,"practice" if kind=="victory" else "victory").get("subjects",{})
		if adjacent.has(subject) and w.minute-int(adjacent[subject])<minutes:return false
	for key in subjects.keys():
		if w.minute-int(subjects[key])>=minutes:subjects.erase(key)
	# A previous checkpoint can have the original bounded memory receipt
	# without the optional subject table. Preserve that cooldown too.
	for e in a.get("memories",[]):
		if e.kind=="partner_milestone" and e.data.get("trainer")==owner and (e.data.get("kind")==kind or kind in ["victory","practice"] and e.data.get("kind") in ["victory","practice"]) and e.data.get("subject")==subject and w.minute-int(e.minute)<minutes:return false
	if subjects.size()>=96:return false
	if not note(w,a,owner,kind,detail):return false
	subjects[subject]=w.minute
	owner_row(a,owner,kind).subjects=subjects
	return true
static func specialties(a:Dictionary,owner:String)->Array[String]:
	var result:Array[String]=[]
	var trust:int=a.get("relationships",{}).get(owner,{}).get("trust",0)
	if trust>=35 and count(a,owner,"victory")>=5:result.append("coordination")
	if trust>=35 and count(a,owner,"resolve")>=3:result.append("resolve")
	if trust>=25 and count(a,owner,"training")>=10:result.append("training")
	if trust>=25 and count(a,owner,"care")>=3 and count(a,owner,"company")>=3:result.append("companion")
	if trust>=35 and count(a,owner,"care")>=3 and (count(a,owner,"resolve")>=1 or count(a,owner,"rescue")>=2):result.append("crisis")
	if trust>=40 and count(a,owner,"rescue")>=3:result.append("rescue")
	if trust>=50 and count(a,owner,"travel")>=3:result.append("explorer")
	return result
static func order_factor(a:Dictionary,owner:String,kind:String)->float:
	var traits:=specialties(a,owner)
	return (0.85 if "coordination" in traits else 1.0)*(0.85 if "resolve" in traits and kind in ["guard","evade","counter","retreat"] else 1.0)
static func training_gain(a:Dictionary,owner:String)->int:
	return 1+int("training" in specialties(a,owner))+int(int(a.get("birth_aptitude",{}).get("learning",50))>=85)
static func follow_radius(a:Dictionary,owner:String)->int:
	return 2 if "companion" in specialties(a,owner) else 3
static func field_pressure(a:Dictionary,owner:String)->float:
	return 1.15 if "rescue" in specialties(a,owner) else 1.0
static func free_radius(a:Dictionary,owner:String)->int:
	return 12 if "explorer" in specialties(a,owner) else 8
## Learned response to a familiar attack cue. This changes the existing
## cognition decision, never grants immunity or a free movement action.
static func learned_caution(a:Dictionary,move:String)->bool:
	var owner:String=a.get("trainer_id","")
	if owner=="" or a.get("custody","")!="trainer" or a.energy<25.0 or a.stress>=85.0:return false
	var row:Dictionary=a.get("move_memory",{}).get(move,{})
	return int(row.get("hit",0))+int(row.get("avoided",0))>=3 and "resolve" in specialties(a,owner)
## Only the existing target selector uses this bias, at its normal decision
## cadence. A companion can protect an actual endangered teammate but not
## acquire an unseen enemy, ignore its own injuries or override an order.
static func rescue_bias(w,s:Dictionary,a:Dictionary,b:Dictionary,foe:Dictionary,visible:bool)->float:
	var owner:String=a.get("trainer_id","")
	if not visible or owner=="" or not owned(w,a,owner) or w.Vitals.percent(a)<45.0 or a.energy<35.0 or a.stress>=75.0:return 0.0
	if foe.get("phase") not in ["windup","dash"] or not "rescue" in specialties(a,owner):return 0.0
	var uid:String=foe.get("opponent","")
	if uid==a.uid or uid not in s.ids or s.rt.get("retired",{}).has(uid):return 0.0
	var ally:Dictionary=w.animals.get(uid,{})
	if ally.is_empty() or ally.get("trainer_id","")!=owner or not ally.alive or ally.hp<=0 or w.Realtime.Group.opposing(s,a.uid,uid) or w.Vitals.percent(ally)>45.0:return 0.0
	if not w.Realtime.Cognition.visible(w,a,ally):return 0.0
	return 60.0+40.0*(1.0-w.Vitals.percent(ally)/45.0)
static func combat_specialties(w,a:Dictionary)->Array[String]:
	var owner:String=a.get("trainer_id","")
	if owner!="" and owned(w,a,owner) and a.stress<75.0:return specialties(a,owner)
	var empty:Array[String]=[]
	return empty
static func recovery_threshold(a:Dictionary,traits:Array[String])->float:
	if not "crisis" in traits:return 45.0
	return 65.0-10.0*float(Traits.traits(a).courage)
static func refuse_risk(w,a:Dictionary,kind:String,p:Dictionary)->bool:
	if kind!="counter" and (kind!="move" or w.Realtime.Program.attack_power(w,p)<=0.0):return false
	return w.Vitals.percent(a)<15.0 and a.energy<40.0 and float(Traits.traits(a).courage)<0.45
static func move_preference(w,a:Dictionary,b:Dictionary,p:Dictionary,traits:Array[String],merit:float)->float:
	if not is_finite(merit) or traits.is_empty():return merit
	# A trained partner values a familiar, efficient legal attack more
	# when tired. The original energy price, range and permission still own it.
	if "training" in traits and w.Realtime.Program.attack_power(w,p)>0.0:
		var lesson:Dictionary=w.Realtime.Program.Wisdom.lookup(a,p,b.uid)
		var practice:Dictionary=a.get("skill_research",{})
		var trained:float=clampf(float(practice.get("hits",0))/3.0,0.0,1.0) if w.Realtime.Program.same_recipe(practice.get("recipe",{}),p) else 0.0
		var familiarity:float=maxf(trained,float(lesson.get("success",0))/maxf(3.0,float(lesson.get("n",0))))
		var fatigue:float=clampf((65.0-float(a.energy))/65.0,0.0,1.0)
		merit*=1.0+0.35*familiarity*fatigue
	if "resolve" in traits and w.Realtime.Program.recovery(p.base) and w.Vitals.percent(a)<45.0:merit+=25.0
	if "crisis" in traits and w.Realtime.Program.recovery(p.base):merit+=40.0
	return merit
## Called on explicit fieldwork scans, not on frame updates. Scouts must
## be out of the ball, healthy, in actual contact and independently willing.
static func available_scouts(w,trainer:String,at:Vector2i)->Array:
	var scouts:Array=[]
	if not w.trainers.has(trainer):return scouts
	for uid in w.Trainer.team(w,trainer):
		var a:Dictionary=w.animals[uid]
		if a.get("trainer_mode","") not in ["follow","free"] or a.hp<=0 or a.energy<35.0 or a.stress>=70.0 or a.hunger>=55.0 or a.thirst>=60.0 or w.Trainer.contained(a) or w.Defense.active(a) or w.duel_of(uid)!="":continue
		if not "explorer" in specialties(a,trainer) or not w.Trainer.physical_contact(w,at,a,12):continue
		scouts.append(a)
	return scouts
static func scout_witness(w,a:Dictionary,scouts:Array)->String:
	# The scout can signal observable size or colour, not read genes or
	# report an unseen hidden ability. The player still has to approach.
	if not a.shiny and Size.percentile(a)>=0.01 and Size.percentile(a)<0.99:return ""
	for scout in scouts:
		if w.distance(w.pos(scout.cell),w.pos(a.cell))<=8 and w.Realtime.Cognition.visible(w,scout,a):return scout.uid
	return ""
static func scout_still_valid(w,trainer:String,at:Vector2i,a:Dictionary,uid:String)->bool:
	var scout:Dictionary=w.animals.get(uid,{})
	if scout.is_empty() or not owned(w,scout,trainer) or scout.hp<=0 or scout.energy<35.0 or scout.stress>=70.0 or scout.hunger>=55.0 or scout.thirst>=60.0 or scout.get("trainer_mode","") not in ["follow","free"] or w.Trainer.contained(scout) or w.Defense.active(scout) or w.duel_of(uid)!="" or not "explorer" in specialties(scout,trainer):return false
	return w.Trainer.physical_contact(w,at,scout,12) and scout_witness(w,a,[scout])==uid
# These are learned cooperative techniques, not the old exclusive
# species traits. Every entry uses the same paid motor and known move.
# Exact old forms have no legal instance in the current base-form catalog.
const TACTICS={
	"setup":{"moves":["IRONTAIL"],"trait":"coordination","cue":"own","previous":["ELECTROWEB"],"name":"电网衔接"},
	"counter":{"moves":["SEISMICTOSS"],"trait":"resolve","cue":"defense","previous":[],"name":"防御反制"},
	"solar":{"moves":["SOLARBEAM","SOLARBLADE"],"trait":"training","cue":"seed","previous":["LEECHSEED"],"name":"寄生蓄能"},
	"water":{"moves":["SKULLBASH"],"trait":"coordination","cue":"own","previous":["HYDROPUMP"],"name":"水炮衔接"},
	"thermal":{"moves":["SEISMICTOSS"],"trait":"resolve","cue":"own","previous":["OVERHEAT"],"name":"破冰反击"},
	"charge":{"moves":["TAKEDOWN","HORNATTACK"],"trait":"resolve","cue":"hurt","previous":[],"name":"抢攻蓄力"},
	"rescue":{"moves":["WHIRLWIND","ROAR"],"trait":"rescue","cue":"rescue","previous":[],"name":"紧急解围"},
	"element":{"moves":["EMBER","FLAMETHROWER","FIREBLAST","FLAMECHARGE"],"trait":"training","cue":"own","previous":[],"name":"交替能量"},
	"tide":{"moves":["WATERGUN","WATERPULSE","HYDROPUMP","BUBBLEBEAM"],"trait":"training","cue":"own","previous":[],"name":"水流变奏"},
	"branch":{"moves":["GROWTH","AGILITY","PROTECT","TAILWIND"],"trait":"rescue","cue":"own","previous":[],"name":"攻守转换"}
}
const TACTIC_MOVES=["IRONTAIL","SEISMICTOSS","SOLARBEAM","SOLARBLADE","SKULLBASH","TAKEDOWN","HORNATTACK","WHIRLWIND","ROAR","EMBER","FLAMETHROWER","FIREBLAST","FLAMECHARGE","WATERGUN","WATERPULSE","HYDROPUMP","BUBBLEBEAM","GROWTH","AGILITY","PROTECT","TAILWIND"]
const EFFECTS={"powder":{"name":"蝶粉变奏","move":"STUNSPORE","trait":"training"},"recharge":{"name":"连战恢复","move":"HYPERBEAM","trait":"coordination"},"soft":{"name":"以柔克刚","move":"","trait":"resolve"},"sky":{"name":"恢复期地面防护","move":"HYPERBEAM","trait":"resolve"}}
# Exact legacy identity is never inferred from the base species or nickname.
# Absent catalog forms cannot activate a legacy-exclusive identity.
const LEGACY_FORMS={"ASHPIKACHU1":"setup","ASHBUTTERFREE":"powder","ASHPIDGEOT":"rescue","ASHBULBASAUR":"solar","ASHCHARIZARD":"thermal","ASHSQUIRTLE":"water","ASHKINGLER":"recharge","ASHPRIMEAPE":"counter","ASHMUK":"soft","ASHTAUROS":"charge","ASHLAPRAS":"ice_route","ASHSNORLAX":"sky","BROWT":"branch","POMBON":"element","GECQUA":"tide"}
static func legacy_identity(w,a:Dictionary)->String:
	var id:String=a.get("species_id","")
	return LEGACY_FORMS.get(id,"") if w.individual.catalog.has_record("species",id) else ""
static func tactic_name(kind:String)->String:return str(TACTICS.get(kind,EFFECTS.get(kind,{})).get("name","协作"))
static func effect_ready(w,s:Dictionary,a:Dictionary,kind:String)->bool:
	if not EFFECTS.has(kind) or not s.get("rt",{}).get("motors",{}).has(a.uid):return false
	var m:Dictionary=s.rt.motors[a.uid]
	return not m.get("partner_tactics_used",{}).has(kind) and a.energy>=20.0 and a.stress<75.0 and EFFECTS[kind].trait in combat_specialties(w,a)
static func effect_used(w,s:Dictionary,a:Dictionary,b:Dictionary,kind:String,serial:int,move:String="")->void:
	var m:Dictionary=s.rt.motors[a.uid];var used:Dictionary=m.get("partner_tactics_used",{})
	used[kind]={"serial":serial,"foe":b.uid,"tick":s.rt.ticks,"move":move if move!="" else EFFECTS[kind].move,"advance":0}
	m.partner_tactics_used=used
	w.event("partner_tactical_effect",a.uid,{"session":s.id,"trainer":a.trainer_id,"kind":kind,"source":serial,"target":b.uid,"tick":s.rt.ticks})
# A learned defensive response is earned by this partner, never inherited
# from the species name. The ordinary paid attack still reaches contact.
static func soft_guard(w,s:Dictionary,a:Dictionary,b:Dictionary,attack:Dictionary)->Dictionary:
	if b.get("custody","")!="trainer" or b.status in ["SLEEP","FROZEN"]:return {}
	var program:Dictionary=attack.get("program",{})
	var move:String=program.get("base","TACKLE")
	var cues:Dictionary=s.rt.motors[b.uid].get("partner_cues",{})
	var own:Dictionary=cues.get("own",{})
	var P=w.Realtime.Program
	# The source is a completed, paid Hyper Beam, not merely a cooldown
	# or a declared intention. Do not protect mixed non-ground energy.
	if program.get("mix",{}).size()==1 and program.mix.get("GROUND",0)==100 and P.attack_power(w,program)>0.0 and own.get("move")=="HYPERBEAM" and not P.EnvironmentSkill.gravity(s) and not P.EnvironmentSkill.forced_ground(s,b.uid) and effect_ready(w,s,b,"sky"):
		var S=w.Realtime.Stamina
		var threshold:int=int(S.COOLDOWNS.HYPERBEAM)-int(P.Registry.MOTION.HYPERBEAM.recovery)
		if S.cooldown(b,"HYPERBEAM")>threshold and int(s.rt.ticks)>int(own.tick) and int(s.rt.ticks)-int(own.tick)<=180:
			effect_used(w,s,b,a,"sky",int(own.serial))
			return {"kind":"sky","source":int(own.serial),"tick":int(own.tick)}
	if not effect_ready(w,s,b,"soft"):return {}
	if not w.Realtime.Program.native_valid(w,program) or int(w.individual.catalog.get_record("moves",move).get("category",2))!=0 or not w.Realtime.Program.AbilityEffects.contact_move(w,move):return {}
	var cue:Dictionary=cues.get("hurt",{})
	if cue.get("foe")!=a.uid or cue.get("move")!=move or int(s.rt.ticks)<=int(cue.get("tick",-10000)) or int(s.rt.ticks)-int(cue.get("tick",-10000))>180:return {}
	effect_used(w,s,b,a,"soft",int(cue.serial),move)
	return {"kind":"soft","source":int(cue.serial),"tick":int(cue.tick)}
static func apply_soft_guard(w,s:Dictionary,a:Dictionary,b:Dictionary,attack:Dictionary,proof:Dictionary)->bool:
	var guard:=soft_guard(w,s,a,b,attack)
	if guard.is_empty():return false
	proof.partner_guard=guard
	return true
static func valid_soft_guard(w,d:Dictionary)->bool:
	var g:Variant=d.rt.get("partner_guard")
	if not g is Dictionary or g.size()!=3 or g.get("kind") not in ["soft","sky"] or not w.Combat.integral(g.get("source")) or g.source<=0 or g.source>=d.serial or not w.Combat.integral(g.get("tick")) or g.tick<0 or d.rt.tick<=g.tick or d.rt.tick-g.tick>180 or d.damage!=0 or d.effect!="miss":return false
	var P=w.Realtime.Program
	if g.kind=="sky":return P.valid_program(d.get("program",{})) and d.program.mix.size()==1 and d.program.mix.get("GROUND",0)==100 and P.attack_power(w,d.program)>0.0
	return P.native_valid(w,d.get("program",{})) and int(w.individual.catalog.get_record("moves",d.move).get("category",2))==0 and P.AbilityEffects.contact_move(w,d.move)
static func powder_witness(w,s:Dictionary,a:Dictionary,b:Dictionary)->Dictionary:
	if b.status!="SLEEP" or not effect_ready(w,s,a,"powder"):return {}
	var actions:Array=w.recent_events("battle_action")
	for i in range(actions.size()-1,-1,-1):
		var e:Dictionary=actions[i];var d:Dictionary=e.data
		if d.session!=s.id:continue
		var status:Dictionary=d.get("rt",{}).get("status_effect",{})
		if d.get("target")!=b.uid or not status.get("applied",false):continue
		if e.uid!=a.uid or d.move!="SLEEPPOWDER" or status.status!="SLEEP":return {}
		if int(s.rt.ticks)-int(d.rt.tick)>360 or int(b.status_turns)!=int(status.duration)-int((w.minute-int(e.minute))/5):return {}
		return {"serial":d.serial,"turns":b.status_turns}
	return {}
static func finish_recharge(w,s:Dictionary,a:Dictionary,b:Dictionary,d:Dictionary)->bool:
	if d.move!="HYPERBEAM" or d.damage<=0 or d.hp_after!=0 or not effect_ready(w,s,a,"recharge"):return false
	var S=w.Realtime.Stamina
	var remaining:int=S.cooldown(a,d.move)
	var normal:int=int(S.COOLDOWNS[d.move])-int(w.Realtime.Program.Registry.MOTION[d.move].recovery)
	if remaining<=normal:return false
	# Only remove the global recharge lock; do not refund SP or allow
	# another immediate Hyper Beam. Normal movement recovery is retained.
	a.skill_clock.cooldowns[d.move]=normal
	effect_used(w,s,a,b,"recharge",int(d.serial))
	return true
static func cue(w,s:Dictionary,a:Dictionary,kind:String,foe:String,serial:int,move:String)->void:
	var owner:String=a.get("trainer_id","")
	if owner=="" or not owned(w,a,owner) or not s.rt.motors.has(a.uid) or serial<=0:return
	var m:Dictionary=s.rt.motors[a.uid];var rows:Dictionary=m.get("partner_cues",{})
	rows[kind]={"serial":serial,"foe":foe,"tick":s.rt.ticks,"move":move}
	m.partner_cues=rows
static func action(w,s:Dictionary,a:Dictionary,b:Dictionary,d:Dictionary)->void:
	var own:bool=a.get("custody","")=="trainer";var other:bool=b.get("custody","")=="trainer"
	if not own and not other and not s.get("group",false):return
	var move:String=d.move
	if own and (int(d.damage)>0 or move=="ELECTROWEB" and int(d.rt.get("net_until",0))>int(d.rt.tick)):
		cue(w,s,a,"own",b.uid,int(d.serial),move)
	if other and int(d.damage)>0:
		cue(w,s,b,"hurt",a.uid,int(d.serial),move)
	if other and (d.rt.has("evade") or d.rt.get("reason")=="guard_blocked") and w.Realtime.Program.AbilityEffects.contact_move(w,move):
		cue(w,s,b,"defense",a.uid,int(d.serial),move)
	if other and b.hp==0 and int(d.damage)>0 and s.get("group",false):
		for uid in s.ids:
			var ally:Dictionary=w.animals[uid]
			if ally.hp>0 and uid!=b.uid and ally.get("trainer_id","")==b.trainer_id and not w.Realtime.Group.opposing(s,uid,b.uid) and w.Realtime.Cognition.visible(w,ally,a):
				cue(w,s,ally,"rescue",a.uid,int(d.serial),move)
	if own and move=="HYPERBEAM":finish_recharge(w,s,a,b,d)
static func opportunity(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,move:String,traits:Array[String])->Dictionary:
	if move not in TACTIC_MOVES:return {}
	var cues:Dictionary=m.get("partner_cues",{})
	if cues.is_empty() or traits.is_empty() or a.energy<35 or a.stress>=70:return {}
	var used:Dictionary=m.get("partner_tactics_used",{})
	for k in TACTICS:
		var rule:Dictionary=TACTICS[k]
		if used.has(k) or move not in rule.moves or rule.trait not in traits:continue
		var r:Dictionary=cues.get(rule.cue,{})
		if r.get("foe","")!=b.uid or int(s.rt.ticks)-int(r.get("tick",-10000))>180 or not rule.previous.is_empty() and r.move not in rule.previous:continue
		var previous:Dictionary=w.individual.catalog.get_record("moves",r.move)
		var hurt:Dictionary=cues.get("hurt",{})
		var foe:Dictionary=s.rt.motors[b.uid]
		match k:
			"solar":
				if w.Realtime.Program.EnvironmentSkill.weather(s,w)=="sun" or w.Realtime.Program.EnvironmentSkill.active(s,"target:leech:"+b.uid).get("source","")!=a.uid:continue
			"thermal":
				if hurt.get("foe","")!=b.uid or int(s.rt.ticks)-int(hurt.get("tick",-10000))>180 or w.individual.catalog.get_record("moves",hurt.get("move","")).get("type","") not in ["ICE","FLYING"]:continue
			"charge":
				if int(previous.get("category",2))!=1 or foe.phase!="windup":continue
			"element":
				if previous.get("type","") in ["","FIRE"]:continue
			"tide":
				if previous.get("type","")!="WATER" or int(previous.get("category",2))!=1 or r.move==move or hurt.get("foe","")!=b.uid or int(hurt.get("tick",-1))<int(r.tick):continue
			"branch":
				if previous.get("type","") not in ["GRASS","FLYING"] or hurt.get("foe","")!=b.uid or int(hurt.get("tick",-1))>int(r.tick) or int(r.tick)-int(hurt.get("tick",-10000))>180:continue
		return {"kind":k,"source":r}
	return {}
static func tactical_followup(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,move:String,windup:int)->void:
	if move not in TACTIC_MOVES:return
	var owner:String=a.get("trainer_id","")
	if owner=="" or not owned(w,a,owner) or a.stress>=70 or a.energy<35 or windup<4:return
	var traits:=specialties(a,owner)
	var used:Dictionary=m.get("partner_tactics_used",{})
	var match_row:=opportunity(w,s,a,b,m,move,traits)
	if not match_row.is_empty():
		var kind:String=match_row.kind;var d:Dictionary=match_row.source
		var advance:=maxi(1,floori(float(windup)*0.25))
		used[kind]={"serial":d.serial,"foe":b.uid,"tick":s.rt.ticks,"move":move,"advance":advance}
		m.partner_tactics_used=used;m.age=mini(windup-1,advance)
		w.event("partner_tactical_followup",a.uid,{"session":s.id,"trainer":owner,"kind":kind,"source":d.serial,"target":b.uid,"move":move,"advance":advance,"tick":s.rt.ticks})
		return
	var kind:="setup" if move=="IRONTAIL" and "coordination" in traits else "counter" if move=="SEISMICTOSS" and "resolve" in traits else ""
	if kind=="" or used.has(kind) or m.has("partner_cues"):return
	# Legacy champion/arena ideas: exact same opponent and genuine result,
	# not a turn number or a species-wide passive bonus. A paid strike is
	# still required by the original motor.
	var events:Array=w.recent_events("battle_action")
	for i in range(events.size()-1,-1,-1):
		var e:Dictionary=events[i];var d:Dictionary=e.data
		if d.get("session")!=s.id:continue
		var tick:int=d.get("rt",{}).get("tick",-1)
		if tick<0 or s.rt.ticks-tick>180:continue
		if kind=="setup" and e.uid==a.uid:
			if d.get("target")!=b.uid or d.get("move")!="ELECTROWEB" or int(d.get("rt",{}).get("net_until",0))<=tick:return
		elif kind=="counter" and e.uid==b.uid and d.get("target")==a.uid:
			if not d.get("rt",{}).has("evade") and d.get("rt",{}).get("reason")!="guard_blocked":return
			if not w.Realtime.Program.AbilityEffects.contact_move(w,str(d.get("move",""))):return
		else:continue
		var advance:=maxi(1,floori(float(windup)*0.25))
		used[kind]={"serial":d.serial,"foe":b.uid,"tick":s.rt.ticks,"move":move,"advance":advance}
		m.partner_tactics_used=used;m.age=mini(windup-1,advance)
		w.event("partner_tactical_followup",a.uid,{"session":s.id,"trainer":owner,"kind":kind,"source":d.serial,"target":b.uid,"move":move,"advance":advance})
		return
static func valid_tactics(s:Dictionary,m:Dictionary)->bool:
	var rows:Variant=m.get("partner_tactics_used",{})
	if not rows is Dictionary or rows.size()>TACTICS.size()+EFFECTS.size():return false
	for k in rows:
		var r:Variant=rows[k]
		var moves:Array=TACTICS[k].moves if TACTICS.has(k) else [EFFECTS[k].move] if EFFECTS.has(k) else []
		if not r is Dictionary or r.size()!=5 or r.get("foe") not in s.ids or (r.get("move") not in moves and not (k=="soft" and r.get("move") is String and not r.move.is_empty())):return false
		for field in ["serial","tick","advance"]:
			if not (r.get(field) is int or r.get(field) is float) or r[field]!=floorf(float(r[field])) or r[field]<0:return false
		if r.serial<=0 or r.tick>s.rt.ticks or r.advance<(0 if EFFECTS.has(k) else 1) or r.advance>(0 if EFFECTS.has(k) else 120):return false
	var cues:Variant=m.get("partner_cues",{})
	if not cues is Dictionary or cues.size()>5:return false
	for k in cues:
		var r:Variant=cues[k]
		if k not in ["own","hurt","defense","seed","rescue"] or not r is Dictionary or r.size()!=4 or r.get("foe") not in s.ids or not r.get("move") is String or r.move.is_empty():return false
		for field in ["serial","tick"]:
			if not (r.get(field) is int or r.get(field) is float) or r[field]!=floorf(float(r[field])) or r[field]<0:return false
		if r.serial<=0 or r.tick>s.rt.ticks:return false
	return true
static func specialty_text(a:Dictionary,owner:String)->String:
	var names={"crisis":"危机处理：经历救护与逆境后，较早选择合法回复技能","coordination":"临场协作：指令判断时间减少15%，可用电网衔接铁尾","resolve":"顽强反制：更警惕曾多次承受或闪避的招式，重伤时更倾向自救；可用防御衔接地球上投","training":"专注培养：有效靶练努力值+1，疲劳时优先熟练攻击","companion":"贴心同行：主动跟随距离缩短1格","rescue":"可靠护卫：优先拦截正在攻击重伤伙伴的可见对手，解围威慑提高15%","explorer":"同行探索：活动范围扩大4格，可通过实际感知发现玩家视线外的罕见外观"}
	var out:Array[String]=[]
	for k in specialties(a,owner):out.append(names[k])
	return "、".join(out) if not out.is_empty() else "尚未形成专长；实战、训练及照料可形成不同方向"
static func learned_combinations(a:Dictionary,owner:String)->Array[String]:
	var traits:=specialties(a,owner)
	var known:Array=a.get("moves",[]).map(func(m):return m.id)
	var result:Array[String]=[]
	for k in TACTICS:
		var r:Dictionary=TACTICS[k]
		if r.trait not in traits or not r.moves.any(func(move):return move in known):continue
		if not r.previous.is_empty() and not r.previous.any(func(move):return move in known):continue
		result.append(r.name)
	for k in EFFECTS:
		var r:Dictionary=EFFECTS[k]
		if r.trait in traits and (k=="soft" or r.move in known) and (k!="powder" or "SLEEPPOWDER" in known):result.append(r.name)
	return result
static func title(a:Dictionary,owner:String)->String:
	var r:Dictionary=a.get("relationships",{}).get(owner,{})
	var trust:int=r.get("trust",0)
	if trust>=60 and count(a,owner,"victory")>=10 and count(a,owner,"travel")>=3:return "并肩历险的"
	if trust>=35 and count(a,owner,"upset")>=3:return "以弱胜强的"
	if trust>=35 and count(a,owner,"resolve")>=3:return "顽强不屈的"
	if trust>=25 and count(a,owner,"training")>=10:return "勤学苦练的"
	if trust>=35 and count(a,owner,"victory")>=5:return "久经协作的"
	if trust>=25 and count(a,owner,"care")>=3:return "受悉心照料的"
	if trust>=15 and count(a,owner,"company")>=3:return "熟悉的伙伴"
	return "初识的伙伴" if trust<15 else "逐渐信赖的伙伴"
static func goal(a:Dictionary,owner:String)->String:
	var trust:int=a.get("relationships",{}).get(owner,{}).get("trust",0)
	if trust<15:return "共同相处 %d/3 · 信任 %d/15"%[mini(3,count(a,owner,"company")),trust]
	var options:Array[String]=[]
	if not "crisis" in specialties(a,owner) and count(a,owner,"care")>=2:options.append("危机处理：照料 %d/3 · 逆境取胜 %d/1 或解围 %d/2"%[mini(3,count(a,owner,"care")),mini(1,count(a,owner,"resolve")),mini(2,count(a,owner,"rescue"))])
	if not "coordination" in specialties(a,owner):options.append("与相近实力对手实战获胜 %d/5 · 信任 %d/35"%[mini(5,count(a,owner,"victory")),mini(35,trust)])
	if not "training" in specialties(a,owner):options.append("分时段有效训练（靶练或实战）%d/10 · 信任 %d/25"%[mini(10,count(a,owner,"training")),mini(25,trust)])
	if not "explorer" in specialties(a,owner):options.append("探索不同区域 %d/3 · 信任 %d/50"%[mini(3,count(a,owner,"travel")),mini(50,trust)])
	if not "resolve" in specialties(a,owner):options.append("逆境胜利 %d/3 · 信任 %d/35"%[mini(3,count(a,owner,"resolve")),mini(35,trust)])
	if not "rescue" in specialties(a,owner):options.append("共同解围 %d/3 · 信任 %d/40"%[mini(3,count(a,owner,"rescue")),mini(40,trust)])
	if not "companion" in specialties(a,owner):options.append("照料 %d/3 · 相处 %d/3 · 信任 %d/25"%[mini(3,count(a,owner,"care")),mini(3,count(a,owner,"company")),mini(25,trust)])
	if options.is_empty():return "已形成主要专长；继续寻找真实挑战与共同解围"
	return "；".join(options.slice(0,2))
static func summary(a:Dictionary,owner:String)->String:
	var r:Dictionary=a.get("relationships",{}).get(owner,{})
	return "%s · 信任 %d / 好感 %d"%[title(a,owner),int(r.get("trust",0)),int(r.get("affinity",0))]
static func story_lines(a:Dictionary,owner:String)->Array[String]:
	var out:Array[String]=[]
	for k in LABELS:
		var row:=owner_row(a,owner,k)
		if row.get("trainer","")!=owner:continue
		out.append("%s ×%d · 首次第%d日%s"%[LABELS[k],int(row.count),int(row.first)/1440+1," · "+row.detail if row.detail!="" else ""])
	return out
static func valid(a:Dictionary,now:int=-1)->bool:
	var history:Variant=a.get("partner_story",{})
	if not history is Dictionary:return false
	for k in history:
		var row:Variant=history[k]
		if not k is String or not row is Dictionary or row.size()!=6+int(row.has("subjects")):return false
		if not row.get("trainer") is String or not row.trainer.begins_with("trainer:") or row.trainer.length()>96 or not row.get("detail") is String or row.detail.length()>96:return false
		var kind:String=k.get_slice("|",0)
		if not LABELS.has(kind) or k!=kind and k!=kind+"|"+row.trainer:return false
		if k!=kind:
			var primary:Variant=history.get(kind,{})
			if not primary is Dictionary or primary.get("trainer","")==row.trainer:return false
		for f in ["first","last","reward","count"]:
			var n:Variant=row.get(f)
			if not (n is int or n is float) or not is_finite(float(n)) or n!=floorf(float(n)):return false
		if row.first<0 or row.last<row.first or row.reward< -1 or row.reward>row.last or (row.reward>=0 and row.reward<row.first) or row.count<1 or row.count>1000000:return false
		if now>=0 and row.last>now:return false
		if row.has("subjects"):
			if kind not in ["victory","practice","travel","training"] or not row.subjects is Dictionary or row.subjects.size()>96:return false
			for subject in row.subjects:
				var when:Variant=row.subjects[subject]
				if not subject is String or subject.is_empty() or subject.length()>96 or not (when is int or when is float) or not is_finite(float(when)) or when!=floorf(float(when)) or when<row.first or when>row.last:return false
	return true
