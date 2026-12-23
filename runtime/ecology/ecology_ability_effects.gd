extends RefCounted
## Shared pure ability modifiers, usable by AI estimates and real contact.
## No additional rolls, turns, or mutable ability ledger.
const LOW_HP={"OVERGROW":"GRASS","BLAZE":"FIRE","TORRENT":"WATER","SWARM":"BUG"}
const TYPE_BOOST={"STEELWORKER":"STEEL","DRAGONSMAW":"DRAGON","TRANSISTOR":"ELECTRIC","ROCKYPAYLOAD":"ROCK"}
const WEATHER_SPEED={"CHLOROPHYLL":"sun","SWIFTSWIM":"rain","SANDRUSH":"sand","SLUSHRUSH":"snow"}
const ABSORB_STAGE={"LIGHTNINGROD":["ELECTRIC","special_attack"],"MOTORDRIVE":["ELECTRIC","speed"],"SAPSIPPER":["GRASS","attack"]}
const ABSORB_HEAL={"VOLTABSORB":"ELECTRIC","WATERABSORB":"WATER","DRYSKIN":"WATER"}
const INDIRECT_IMMUNITIES={"MAGICGUARD":true}
const DRAIN_MODES={"LIQUIDOOZE":"harm"}
const DESCRIPTIONS={
	"TECHNICIAN":"威力60以下的攻击获得1.5倍基础威力",
	"RECKLESS":"反冲或摔伤类招式基础威力提高20%",
	"UNAWARE":"伤害计算忽略对方的能力阶级变化",
	"FRIENDGUARD":"共同战斗时，附近同阵营伙伴受到的直接伤害减少25%",
	"HUSTLE":"物攻提高50%，物理招式瞄准偏差增加",
	"SNIPER":"实际暴击伤害再乘1.5",
	"SOLARPOWER":"晴天特攻提高1.5倍，同时持续损耗生命",
	"MARVELSCALE":"异常状态时物防提高1.5倍",
	"QUICKFEET":"异常状态时速度提高1.5倍",
	"MULTISCALE":"满生命时普通伤害减半",
	"SANDFORCE":"沙暴中岩石、地面、钢伤害提高30%",
	"CHLOROPHYLL":"晴天速度翻倍","SWIFTSWIM":"雨天速度翻倍","SANDRUSH":"沙暴中速度翻倍","SLUSHRUSH":"雪天速度翻倍",
	"BATTLEARMOR":"免疫暴击","SHELLARMOR":"免疫暴击",
	"TINTEDLENS":"抵抗属性的伤害翻倍","ADAPTABILITY":"本系伤害加成提升至2倍",
	"THICKFAT":"火与冰属性伤害减半","HEATPROOF":"火属性伤害减半",
	"FILTER":"受到效果绝佳的伤害降低25%","SOLIDROCK":"受到效果绝佳的伤害降低25%",
	"OVERGROW":"生命不超过三分之一时草系伤害提升50%","BLAZE":"生命不超过三分之一时火系伤害提升50%",
	"TORRENT":"生命不超过三分之一时水系伤害提升50%","SWARM":"生命不超过三分之一时虫系伤害提升50%",
	"LEVITATE":"免疫未强制接地时的地面攻击","DAMP":"阻止自爆类招式","INFILTRATOR":"穿透替身等防护",
	"OVERCOAT":"免疫粉末类异常","VITALSPIRIT":"免疫睡眠","GUTS":"异常状态提高物理伤害",
	"INSOMNIA":"免疫睡眠","LIMBER":"免疫麻痹","IMMUNITY":"免疫中毒","WATERVEIL":"免疫灼伤",
	"RAINDISH":"雨天周期恢复生命","ICEBODY":"冰雹或雪天周期恢复生命",
	"DRYSKIN":"火伤增加25%，雨天恢复、晴天失血；实际水属性攻击接触时免疫水伤并恢复四分之一最大生命",
	"HYDRATION":"雨天解除异常状态",
	"MAGICGUARD":"免疫天气、异常、反冲、污泥浆、道具等间接伤害，不免主动生命消耗",
	"REGENERATOR":"真实战斗换下后回复三分之一生命",
	"LIGHTNINGROD":"免疫电属性伤害，实际接触后提升特攻",
	"SHEERFORCE":"有可移除附加效果的伤害招式威力提高30%，取消该附加效果",
	"HARVEST":"周期性恢复本个体实际消耗的树果，晴天必定恢复",
	"IMPOSTER":"入战时尝试复制可见对手的战斗形态与招式，受真实身体空间限制",
	"AFTERMATH":"被接触攻击击倒时，攻击者损失四分之一生命",
	"ANALYTIC":"对手在自身蓄力期间完成行动时，提高本次攻击威力",
	"BIGPECKS":"免疫敌方造成的物防下降",
	"DEFIANT":"敌方实际降低能力阶级时，物攻提高两级",
	"INNERFOCUS":"免疫畏缩",
	"STEADFAST":"实际畏缩时提升速度",
	"UNBURDEN":"战斗中实际失去携带物后速度翻倍，重新持有物品后失效",
	"FRISK":"入战时察觉视野内对手的携带物",
	"ANTICIPATION":"入战时察觉视野内对手的克制招式",
	"STENCH":"无原生畏缩效果的伤害招式命中后有10%概率畏缩对手",
	"DROUGHT":"进入战斗时形成有限晴天场域",
	"CLOUDNINE":"在场时抑制战斗天气效果，不清除天气本身",
	"HEALER":"每个现有环境结算周期有30%概率治愈附近盟友的异常",
	"RUNAWAY":"面对野生对手时可脱离仅限制逃跑的束缚，仍须实际离开战场",
	"WONDERSKIN":"受到直接变化招式时将命中机会限制在50%",
	"GLUTTONY":"低血量发动的五种口味树果提前至半血消耗",
	"VOLTABSORB":"实际电属性攻击接触时免疫该元素并恢复生命",
	"WATERABSORB":"实际水属性攻击接触时免疫该元素并恢复生命",
	"IRONFIST":"拳击类招式威力增加20%",
	"RIVALRY":"同性对手伤害增加，异性对手伤害降低，无性别不变",
	"SCRAPPY":"普通与格斗攻击可命中幽灵属性",
	"ROCKHEAD":"免除伤害招式反冲，不免自身主动牺牲",
	"COMPETITIVE":"敌方实际降低能力阶级后特攻提高两级",
	"INTIMIDATE":"入战时降低可见敌方的物攻一级",
	"DOWNLOAD":"入战时根据可见对手的防御提高相应攻击能力",
	"EARLYBIRD":"睡眠恢复速度翻倍",
	"SHEDSKIN":"异常状态期间有机会提前自然恢复",
	"NATURALCURE":"真实战斗换出或收回时解除异常",
	"FOREWARN":"入战时察觉可见对手威力最高的招式"
	,"FLASHFIRE":"真实火系攻击接触后免疫火伤，当前战斗火系威力提升50%"
	,"SERENEGRACE":"伤害招式的附加异常及能力变化概率翻倍，不保证轨迹命中"
	,"LEAFGUARD":"有效晴天中阻止新异常状态，不清除原有异常"
	,"NOGUARD":"消除战斗双方额外瞄准偏差，仍保留真实轨迹与闪避"
	,"ARENATRAP":"在接触范围内阻止接地对手脱战，逃跑特性对野生对手例外"
	,"MAGNETPULL":"在接触范围内阻止钢属性对手脱战，逃跑特性对野生对手例外"
	,"LIQUIDOOZE":"吸取生命的直接攻击反而损伤攻击者，依据实际伤害结算"
	,"CURSEDBODY":"受到实际伤害后有30%概率封锁攻击者本次使用的招式"
	,"ANGERPOINT":"实际遭受暴击后物攻提升至六级"
	,"TRACE":"入战时复制可见对手的合法特性，脱战恢复自身原有特性"
	,"CUTECHARM":"异性对手的接触攻击造成实际伤害后，有30%概率使对手陷入着迷"
	,"SYNCHRONIZE":"被对手施加中毒、灼伤或麻痹时，将异常同步给符合条件的对手"
	,"PRESSURE":"以该个体为真实目标释放招式时，额外承担一次招式体力成本，不增幅实际招式能量"
	,"PICKUP":"战斗结算后可拾取身边真实存在且可接触的树果"
	,"NEUTRALIZINGGAS":"在场时抑制同场其他可抑制特性，退场或失去战斗能力后恢复"
}
const CONTACT_STATUS={"FLAMEBODY":"BURN","STATIC":"PARALYSIS","POISONTOUCH":"POISON","POISONPOINT":"POISON","EFFECTSPORE":"SPORE"}
const CONTACT_NAMES={"FLAMEBODY":"接触时有30%概率灼伤对手","STATIC":"接触时有30%概率麻痹对手","POISONTOUCH":"接触攻击有30%概率使目标中毒","POISONPOINT":"受到接触攻击时有30%概率使攻击者中毒","EFFECTSPORE":"受到接触攻击时有30%概率散播异常孢子"}
const HIT_STAGES={"MOXIE":"击倒对手后物攻提高一级","WEAKARMOR":"受到物理伤害后物防下降一级、速度提高两级","JUSTIFIED":"受到恶系伤害后物攻提高一级","RATTLED":"受到虫、恶、幽灵伤害后速度提高一级"}
static func weather(w,a:Dictionary)->String:
	return w.Realtime.Program.EnvironmentSkill.weather(w.duels.get(w.duel_of(a.uid),{}),w)
static func ability(w,a:Dictionary)->String:
	return w.Realtime.TransformSkill.ability(a,w)
static func indirect_allowed(w,a:Dictionary)->bool:
	return not INDIRECT_IMMUNITIES.has(ability(w,a))
## Resolve the direction and permission of a real vitality transfer. Both
## immediate contact and periodic fields consume the same policy; callers
## retain their established amount/receipt and HP settlement owners.
static func drain_policy(w,source:Dictionary,target:Dictionary)->Dictionary:
	var mode:String=DRAIN_MODES.get(ability(w,target),"heal")
	return {"mode":mode,"allowed":indirect_allowed(w,source) if mode=="harm" else not w.Realtime.Secondary.heal_blocked(w,source)}
static func bypasses(w,a:Dictionary)->bool:
	return ability(w,a) in ["MOLDBREAKER","TERAVOLT","TURBOBLAZE"]
## Attack-local ability override. Never changes an actor's real or copied ability.
static func defender_ability(w,a:Dictionary,b:Dictionary)->String:
	return "NONE" if a.uid!=b.uid and bypasses(w,a) else ability(w,b)
static func sound_immune(w,a:Dictionary,b:Dictionary,move:String)->bool:
	if ability(w,b)!="SOUNDPROOF" or bypasses(w,a):return false
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var c:Dictionary=w.Realtime.TransformSkill.SpecialBattle.paid_conversion(w,s,a,move)
	return w.Realtime.TransformSkill.SpecialBattle.conversion_sound(c) if not c.is_empty() else "Sound" in w.individual.catalog.get_record("moves",move).get("flags",[])
static func sturdy(w,a:Dictionary,b:Dictionary,amount:int)->bool:
	return ability(w,b)=="STURDY" and not bypasses(w,a) and b.hp>1 and amount>=b.hp and is_equal_approx(w.Vitals.percent(b),100.0)
const ENTRY_ABILITIES=["FRISK","ANTICIPATION","FOREWARN","INTIMIDATE","DOWNLOAD","TRACE","DROUGHT"]
static func enter(w,s:Dictionary,a:Dictionary)->void:
	var raw:String=w.Realtime.TransformSkill.raw_ability(a)
	if raw in ENTRY_ABILITIES and ability(w,a)=="NONE":
		s.rt.motors[a.uid].gas_entry_pending=raw
		return
	entry_notice(w,s,a)
	w.Realtime.Program.EnvironmentSkill.entry_weather(w,s,a)
static func resume_entries(w,s:Dictionary)->void:
	if s.rt.ending!="" or w.Realtime.TransformSkill.gas_source(s,w.animals)!="":return
	for uid in s.ids:
		var m:Dictionary=s.rt.motors[uid]
		var a:Dictionary=w.animals[uid]
		if not s.rt.get("retired",{}).has(uid):w.Realtime.StatusSkill.cure_immune(w,a)
		if not m.has("gas_entry_pending"):continue
		var pending:String=m.gas_entry_pending
		m.erase("gas_entry_pending")
		if not a.alive or a.hp<=0 or s.rt.get("retired",{}).has(uid) or ability(w,a)!=pending:continue
		enter(w,s,a)
static func pressure_targets(w,s:Dictionary,a:Dictionary,program:Dictionary)->Array:
	var move:String=program.get("base","TACKLE")
	var P=w.Realtime.Program
	if P.boost(move) or P.barrier(move) or P.recovery(move) or P.morph(move) or P.copy_move(move) or P.transform(move) or P.spatial_shift(move) or program.has("observe"):return []
	if not P.ranged(move) and not P.melee(move) and not P.area(move) and not P.sound(move) and program.get("carrier","body_contact")!="body_contact":return []
	var targets:Array=s.ids if P.area(move) else [w.Realtime.Group.opponent(s,a.uid)]
	var result:Array=[]
	for uid in targets:
		if uid==a.uid or not w.animals.has(uid) or s.rt.get("retired",{}).has(uid) or not w.Realtime.Group.opposing(s,a.uid,uid):continue
		var b:Dictionary=w.animals[uid]
		if b.alive and b.hp>0 and ability(w,b)=="PRESSURE" and w.Realtime.connected_pair(w,a,b):result.append(uid)
	return result
static func pickup(w,a:Dictionary,session:String)->bool:
	if not a.alive or a.hp<=0 or a.held_item!="" or ability(w,a)!="PICKUP" or w.Trainer.contained(a):return false
	var at:Vector2i=w.pos(a.cell)
	var B=w.Entities.Berries
	for uid in w.indexed_resource_ids("berry",at,1):
		var r:Dictionary=w.resources[uid]
		if r.stock<=0 or not B.contact(w,a,r):continue
		var item:String=B.id_of(r)
		if not w.Realtime.Items.berry(item) or not w.Realtime.Items.supported(item):continue
		var before:int=r.stock
		r.stock-=1
		w.Realtime.Items.write_held(w,a,item)
		w.event("ability_pickup",a.uid,{"session":session,"resource":uid,"item":item,"before":before,"after":r.stock,"cell":a.cell.duplicate()})
		w.Relations.remember(a,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":"PICKUP","detail":item}})
		return true
	return false
static func hp_ratio(w,a:Dictionary)->float:
	return (float(a.hp)+float(a.get("hp_residual",0)))/maxf(1.0,float(w.Vitals.maximum(a)))
static func stab(w,a:Dictionary,t:String)->float:
	var form:Dictionary=w.Realtime.TransformSkill.tera_state(w,a)
	if not form.is_empty():return w.Realtime.TransformSkill.SpecialBattle.stab(form,t,ability(w,a)=="ADAPTABILITY",w.Realtime.TransformSkill.SpecialBattle.used_types(w,a))
	return (2.0 if ability(w,a)=="ADAPTABILITY" else 1.5) if t in w.Realtime.TransformSkill.types(w,a) else 1.0
static func element(w,a:Dictionary,b:Dictionary,t:String,effectiveness:float)->float:
	var source:=ability(w,a);var target:=ability(w,b);var f:=1.0
	if LOW_HP.get(source,"")==t and hp_ratio(w,a)<=1.0/3.0:f*=1.5
	if TYPE_BOOST.get(source,"")==t:f*=1.5
	if source=="FLASHFIRE" and t=="FIRE" and w.duels.get(w.duel_of(a.uid),{}).get("rt",{}).get("motors",{}).get(a.uid,{}).get("flash_fire",false):f*=1.5
	if source=="SANDFORCE" and t in ["ROCK","GROUND","STEEL"] and weather(w,a)=="sand":f*=1.3
	if source in ["MOLDBREAKER","TERAVOLT","TURBOBLAZE"]:return f
	if target=="THICKFAT" and t in ["FIRE","ICE"] or target=="HEATPROOF" and t=="FIRE":f*=0.5
	if target=="DRYSKIN" and t=="FIRE":f*=1.25
	if target in ["FILTER","SOLIDROCK","PRISMARMOR"] and effectiveness>1.0:f*=0.75
	return f
static func stat(w,a:Dictionary,key:String)->float:
	var id:=ability(w,a)
	if key=="ATTACK" and id in ["HUGEPOWER","PUREPOWER"]:return 2.0
	if key=="ATTACK" and id=="HUSTLE":return 1.5
	if key=="DEFENSE" and id=="MARVELSCALE" and a.status!="NONE":return 1.5
	if key=="SPECIAL_ATTACK" and id=="SOLARPOWER" and weather(w,a)=="sun":return 1.5
	if key=="SPEED":return speed(w,a)
	return 1.0
static func speed(w,a:Dictionary)->float:
	var id:=ability(w,a)
	if id=="UNBURDEN" and a.held_item=="" and w.duels.get(w.duel_of(a.uid),{}).get("rt",{}).get("motors",{}).get(a.uid,{}).get("unburden",false):return 2.0
	if WEATHER_SPEED.has(id) and WEATHER_SPEED[id]==weather(w,a):return 2.0
	if id=="QUICKFEET" and a.status!="NONE":return 1.5
	return 1.0
static func payload_secondary(p:Dictionary)->bool:
	var rows:Array=p.get("payload",[])
	return rows.any(func(r):return r.get("kind")=="damage") and rows.any(func(r):return r.get("kind")=="status")
static func removable_secondary(spec:Dictionary)->bool:
	if spec.is_empty() or spec.has("trigger"):return false
	if spec.get("effect","") not in ["attack","defense","special_attack","special_defense","speed","accuracy","evasion","stages","flinch","confusion"]:return false
	if spec.get("recipient","target")!="self":return true
	return spec.get("effect")=="stages" and not spec.get("deltas",{}).is_empty() and spec.deltas.values().all(func(n):return n>0)
static func secondary_chance(base:int,serene:bool)->int:
	return mini(100,base*2) if serene else base
static func power(w,a:Dictionary,value:float,move:String="",program:Dictionary={})->float:
	value=w.Realtime.TransformSkill.SpecialBattle.base_power(w,a,value,move,program)
	var id:=ability(w,a)
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	var c:Dictionary=w.Realtime.TransformSkill.SpecialBattle.damage_conversion(w,a,program)
	if not c.is_empty():
		# Re-evaluate the converted attack's actual flags instead of
		# inheriting recoil/punch/pulse/secondary modifiers from its base.
		if id=="TOUGHCLAWS" and w.Realtime.TransformSkill.SpecialBattle.conversion_contact(c):return value*1.3
		return value
	if id=="MEGALAUNCHER" and "Pulse" in row.get("flags",[]):return value*1.5
	if id=="AERILATE" and aerilate(w,a,program):return value*1.2
	if id=="TOUGHCLAWS" and "Contact" in row.get("flags",[]):return value*1.3
	if id=="IRONFIST" and "Punching" in w.individual.catalog.get_record("moves",move).get("flags",[]):return value*1.2
	if id=="SHEERFORCE" and (sheer_force_move(w,move) or payload_secondary(program)):return value*1.3
	if id=="TECHNICIAN" and value>0 and value<=60:return value*1.5
	if id=="RECKLESS" and (w.Realtime.Items.EXCHANGE.get(move,0)<0 or w.Realtime.Items.SELF_COSTS.get(move,"")=="crash"):return value*1.2
	return value
static func aerilate(w,a:Dictionary,p:Dictionary)->bool:
	return ability(w,a)=="AERILATE" and p.get("mix",{})=={"NORMAL":100} and w.Realtime.Program.native_valid(w,p) and int(w.individual.catalog.get_record("moves",p.get("base","")).get("category",2))!=2
static func sheer_force_move(w,move:String)->bool:
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	if int(row.get("category",2))==2 or int(row.get("base_damage",0))<=0:return false
	var secondary:Dictionary=w.Realtime.Secondary.rule(move)
	return not w.Realtime.StatusSkill.spec(w,move).is_empty() or removable_secondary(secondary)
static func suppressed(w,a:Dictionary,b:Dictionary,move:String)->String:
	if ability(w,a)=="SHEERFORCE" and sheer_force_move(w,move):return "SHEERFORCE"
	if defender_ability(w,a,b)=="SHIELDDUST" and int(w.individual.catalog.get_record("moves",move).get("category",2))!=2:return "SHIELDDUST"
	return ""
static func analytic(w,a:Dictionary,b:Dictionary)->float:
	if ability(w,a)!="ANALYTIC":return 1.0
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	if s.get("phase")!="realtime":return 1.0
	var intent:int=s.rt.motors[a.uid].get("intent_tick",s.rt.ticks)
	for e in w.recent_events("battle_action"):
		if e.uid==b.uid and e.data.get("session")==s.id and int(e.data.get("rt",{}).get("tick",-1))>=intent:return 1.3
	return 1.0
static func stage_guard(id:String,spec:Dictionary)->bool:
	var axes:Dictionary=spec.get("deltas",{}) if spec.get("effect")=="stages" else {spec.get("effect",""):-int(spec.get("stages",1))}
	if id in ["CLEARBODY","WHITESMOKE","FULLMETALBODY"]:return not axes.is_empty() and axes.values().all(func(n):return n<0)
	if id=="BIGPECKS":return axes.size()==1 and int(axes.get("defense",0))<0
	if id=="HYPERCUTTER":return axes.size()==1 and int(axes.get("attack",0))<0
	if id in ["KEENEYE","ILLUMINATE"]:return axes.size()==1 and int(axes.get("accuracy",0))<0
	return false
static func on_secondary(w,s:Dictionary,a:Dictionary,b:Dictionary,p:Dictionary,attack:int)->void:
	if not p.get("applied",false):return
	var id:=ability(w,b)
	if id=="STEADFAST" and p.kind=="flinch":stage_gain(w,s,b,{"speed":1},id,0)
	if id not in ["DEFIANT","COMPETITIVE"] or a.uid==b.uid:return
	var lowered:bool=false
	if p.has("changes"):
		for row in p.changes.values():
			if row.after>row.before:lowered=true;break
	elif p.has("before") and p.has("after") and p.before is float and p.after is float:lowered=p.after>p.before
	if lowered:
		if id=="DEFIANT":
			var change:Dictionary=w.Realtime.Secondary.adjust(s,s.rt.motors[b.uid],"attack",2)
			w.event("ability_defiant",b.uid,{"session":s.id,"source":a.uid,"attack":attack,"tick":s.rt.ticks,"change":change})
		else:stage_gain(w,s,b,{"special_attack":2},id,0)
static func entry_notice(w,s:Dictionary,a:Dictionary)->void:
	var id:=ability(w,a)
	if id=="TRACE":
		w.Realtime.TransformSkill.trace_entry(w,s,a)
		id=ability(w,a)
	if id not in ["FRISK","ANTICIPATION","FOREWARN","INTIMIDATE","DOWNLOAD"]:return
	var defenses:=Vector2.ZERO;var count:=0
	for uid in s.ids:
		if uid==a.uid or s.rt.get("retired",{}).has(uid) or not w.Realtime.Group.opposing(s,a.uid,uid):continue
		var b:Dictionary=w.animals[uid]
		if not b.alive or b.hp<=0 or not w.Realtime.Cognition.visible(w,a,b):continue
		var info:String=""
		if id=="INTIMIDATE":
			if ability(w,b) in ["CLEARBODY","WHITESMOKE","FULLMETALBODY","HYPERCUTTER","INNERFOCUS","OBLIVIOUS","SCRAPPY","OWNTEMPO"]:continue
			if not w.Realtime.Program.EnvironmentSkill.side_witness(w,s,b.uid,"mist").is_empty():continue
			var old:float=w.Realtime.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")
			stage_gain(w,s,b,{"attack":-1},id,0,a.uid)
			var next:float=w.Realtime.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")
			if next<old:on_secondary(w,s,a,b,{"applied":true,"kind":"attack","before":-old,"after":-next},0)
			continue
		if id=="DOWNLOAD":
			defenses+=Vector2(w.Realtime.effective_stat(w,b,"DEFENSE"),w.Realtime.effective_stat(w,b,"SPECIAL_DEFENSE"));count+=1;continue
		if id=="FRISK":info=b.held_item
		elif id=="FOREWARN":
			var maximum:=-1
			for slot in b.moves:
				var row:Dictionary=w.individual.catalog.get_record("moves",slot.id)
				var power_value:int=row.get("base_damage",0)
				if power_value>maximum and power_value>0:maximum=power_value;info=slot.id
		else:
			for slot in b.moves:
				var row:Dictionary=w.individual.catalog.get_record("moves",slot.id)
				if int(row.get("base_damage",0))>0 and w.Combat.effectiveness(w,b,a,str(row.type))>1.0:info=slot.id;break
		if info!="":
			w.event("ability_notice",a.uid,{"session":s.id,"source":uid,"ability":id,"detail":info})
			w.Relations.remember(a,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":id,"detail":info}})
	if id=="DOWNLOAD" and count>0:stage_gain(w,s,a,{"attack":1} if defenses.x<defenses.y else {"special_attack":1},id,0)
static func immune_element(w,a:Dictionary,b:Dictionary,t:String)->bool:
	if ability(w,a) in ["MOLDBREAKER","TERAVOLT","TURBOBLAZE"]:return false
	var row:Array=ABSORB_STAGE.get(ability(w,b),[])
	return (not row.is_empty() and row[0]==t) or ABSORB_HEAL.get(ability(w,b),"")==t or ability(w,b)=="FLASHFIRE" and t=="FIRE"
## All contact consumers read the same physical lane and material state.
## The aggregate recipe is authorization/payment, not the delivered element.
static func impact_recipe(w,p:Dictionary,proof:Dictionary)->Dictionary:
	if p.is_empty():return {}
	var contact:Dictionary=w.Realtime.Program.Branch.contact(proof)
	var impact:=p
	if p.get("carrier")=="compound":
		var lane:=int(contact.get("branch",-1))
		if lane<0 or lane>=p.split.size():return {}
		if proof.has("payload_budget") and lane!=int(proof.payload_budget.get("branch",-1)):return {}
		impact=w.Realtime.Program.Capability.compound_leaf(p,lane)
	return w.Realtime.Program.Payload.Chemistry.damage_recipe(impact,contact.get("native",contact))
static func heal_absorption(w,s:Dictionary,a:Dictionary,b:Dictionary,p:Dictionary,attack:int)->void:
	var id:=ability(w,b);var element_id:String=ABSORB_HEAL.get(id,"")
	if element_id=="" or not b.alive or b.hp<=0 or not immune_element(w,a,b,element_id) or w.Realtime.Secondary.heal_blocked(w,b):return
	# The paid contact receipt is authoritative, not the aggregate recipe.
	# Composite lanes and conditional payloads can carry different materials
	# or no active damage at all. Never absorb an unexecuted allocation.
	var impact:=p
	if w.Realtime.Program.has_payload(p):
		var actions:Array=w.recent_events("battle_action")
		if actions.is_empty():return
		var e:Dictionary=actions.back();var d:Dictionary=e.data;var r:Dictionary=d.get("rt",{})
		if e.uid!=a.uid or d.get("target")!=b.uid or d.get("session")!=s.id or r.get("attack")!=attack or r.get("tick")!=s.rt.ticks or r.get("reason")!="contact":return
		var budget:Dictionary=r.get("payload_budget",{})
		if not budget.get("rows",[]).any(func(row):return row.kind=="damage" and int(row.share)>0):return
		impact=impact_recipe(w,p,r)
		if impact.is_empty():return
	if int(w.Realtime.Program.damage_mix(w,a,impact).get(element_id,0))<=0:return
	for e in w.recent_events("ability_element_heal"):
		if e.uid==b.uid and e.data.session==s.id and e.data.source==a.uid and e.data.attack==attack:return
	var before:float=float(b.hp)+float(b.hp_residual);var cap:int=w.Vitals.maximum(b)
	w.Vitals.change(b,25.0)
	w.event("ability_element_heal",b.uid,{"session":s.id,"source":a.uid,"attack":attack,"ability":id,"element":element_id,"before":before,"after":float(b.hp)+float(b.hp_residual),"cap":cap})
static func rivalry(w,a:Dictionary,b:Dictionary)->float:
	if ability(w,a)!="RIVALRY" or a.gender not in ["MALE","FEMALE"] or b.gender not in ["MALE","FEMALE"]:return 1.0
	return 1.25 if a.gender==b.gender else 0.75
static func electric_redirect(w,s:Dictionary,a:Dictionary,candidates:Array,original:String)->String:
	if ability(w,a) in ["MOLDBREAKER","TERAVOLT","TURBOBLAZE"]:return original
	if original=="" or not w.Realtime.Group.available_target(w,s,original):return original
	var m:Dictionary=s.rt.motors[a.uid]
	var order:Dictionary=m.get("trainer_order",{})
	if w.Realtime.Command.directly_controlled(w,a) and order.get("kind")!="move":return original
	if m.get("trainer_tactic","auto") in ["withdraw","defend"] and order.get("kind")!="move":return original
	var nearest:="";var distance:=INF
	for uid in candidates:
		if uid==a.uid or not w.Realtime.Group.available_target(w,s,uid):continue
		var b:Dictionary=w.animals[uid]
		if ability(w,b)!="LIGHTNINGROD" or not w.Realtime.Cognition.visible(w,a,b):continue
		var d:float=w.Motor.point3(w,a).distance_to(w.Motor.point3(w,b))
		if d<distance:nearest=uid;distance=d
	if nearest=="" or nearest==original:return original
	var p:Dictionary=w.Realtime.Command.recipe_for(w,a,order.move) if order.get("kind")=="move" and int(s.rt.ticks)>=int(order.react) and int(s.rt.ticks)<=int(order.expires) else w.Realtime.Program.selected(w,s,a)
	if not electric_cast(w,a,p):return original
	if w.Realtime.Program.ranged(p.base) and distance>float(w.Realtime.Carrier.spec(p.carrier).speed):return original
	return nearest
static func electric_cast(w,a:Dictionary,p:Dictionary)->bool:
	return not p.is_empty() and w.Realtime.Program.attack_power(w,p)>0.0 and not w.Realtime.Program.area(p.base) and w.Realtime.Group.redirect_recipe(w,p) and w.Realtime.Program.damage_mix(w,a,p)=={"ELECTRIC":100}
static func absorb_contact(w,s:Dictionary,a:Dictionary,b:Dictionary,program:Dictionary,proof:Dictionary)->void:
	var id:=ability(w,b);var row:Array=ABSORB_STAGE.get(id,[])
	if id=="FLASHFIRE" and immune_element(w,a,b,"FIRE") and int(w.Realtime.Program.damage_mix(w,a,program).get("FIRE",0))>0 and s.rt.motors.has(b.uid):
		var m:Dictionary=s.rt.motors[b.uid]
		if not m.get("flash_fire",false):
			m.flash_fire=true
			w.event("ability_flash_fire",b.uid,{"session":s.id,"source":a.uid,"attack":proof.attack,"tick":s.rt.ticks})
			w.Relations.remember(b,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":id}})
		return
	if row.is_empty() or not immune_element(w,a,b,row[0]) or int(w.Realtime.Program.damage_mix(w,a,program).get(row[0],0))<=0:return
	if not s.get("rt",{}).get("motors",{}).has(b.uid):return
	for e in w.recent_events("ability_absorb"):
		if e.uid==b.uid and e.data.get("session")==s.id and e.data.get("source")==a.uid and e.data.get("attack")==proof.attack:return
	var change:Dictionary=w.Realtime.Secondary.adjust(s,s.rt.motors[b.uid],row[1],1)
	w.event("ability_absorb",b.uid,{"session":s.id,"source":a.uid,"attack":proof.attack,"tick":s.rt.ticks,"ability":id,"element":row[0],"axis":row[1],"change":change})
static func aim_penalty(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->float:
	var user:=ability(w,a);var target:=defender_ability(w,a,b);var penalty:=0.0
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	if user=="HUSTLE" and (int(row.get("category",2))==0 or w.Realtime.Program.Capability.part_for(move)!=""):penalty+=0.75
	if user=="COMPOUNDEYES":penalty-=1.0
	var kind:String=w.Realtime.Program.EnvironmentSkill.weather(s,w)
	if target=="SANDVEIL" and kind=="sand" or target=="SNOWCLOAK" and kind in ["snow","hail"]:penalty+=0.75
	if target=="TANGLEDFEET" and int(s.rt.motors[b.uid].get("confusion_remaining",0))>0:penalty+=3.0
	return penalty
static func critical_allowed(w,b:Dictionary,a:Dictionary={})->bool:
	return (ability(w,b) if a.is_empty() else defender_ability(w,a,b)) not in ["BATTLEARMOR","SHELLARMOR"]
static func healer_pulse(w,s:Dictionary)->void:
	if not s.get("group",false):return
	for uid in s.ids:
		var a:Dictionary=w.animals[uid]
		if not a.alive or a.hp<=0 or s.rt.get("retired",{}).has(uid) or ability(w,a)!="HEALER":continue
		for target in s.ids:
			if target==uid or w.Realtime.Group.opposing(s,uid,target) or s.rt.get("retired",{}).has(target):continue
			var b:Dictionary=w.animals[target]
			if not b.alive or b.hp<=0 or b.status=="NONE" or w.distance(w.pos(a.cell),w.pos(b.cell))>6 or not w.Realtime.Cognition.visible(w,a,b):continue
			var roll:int=w.rng.randi_range(1,100)
			if roll>30:continue
			var previous:String=b.status
			b.status="NONE";b.status_turns=0
			w.event("ability_healer",b.uid,{"session":s.id,"source":uid,"tick":s.rt.ticks,"roll":roll,"status":previous})
			w.Relations.remember(a,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":"HEALER"}})
static func critical_factor(w,a:Dictionary)->float:
	return 2.25 if ability(w,a)=="SNIPER" else 1.5
static func damage_factor(w,a:Dictionary,b:Dictionary)->float:
	if ability(w,a) in ["MOLDBREAKER","TERAVOLT","TURBOBLAZE"]:return 1.0
	var f:=0.5 if ability(w,b)=="MULTISCALE" and hp_ratio(w,b)>=1.0 else 1.0
	var s:Dictionary=w.duels.get(w.duel_of(b.uid),{})
	if s.get("group",false):
		for uid in s.ids:
			if uid==b.uid or not w.Realtime.Group.available_target(w,s,uid) or w.Realtime.Group.opposing(s,uid,b.uid):continue
			var ally:Dictionary=w.animals[uid]
			if ally.alive and ally.hp>0 and ability(w,ally)=="FRIENDGUARD" and w.distance(w.pos(ally.cell),w.pos(b.cell))<=6:f*=0.75
	return f
static func weather_delta(id:String,kind:String,base:float)->float:
	if id in ["MAGICGUARD","OVERCOAT"] and base<0:return 0.0
	if id=="RAINDISH" and kind=="rain":return 6.25
	if id=="ICEBODY" and kind in ["hail","snow"]:return 6.25
	if id=="DRYSKIN" and kind=="rain":return 12.5
	if id in ["DRYSKIN","SOLARPOWER"] and kind=="sun":return -12.5
	if kind=="sand" and id in ["SANDRUSH","SANDFORCE","SANDVEIL"]:return 0.0
	if kind=="hail" and id=="SNOWCLOAK":return 0.0
	return base
static func description(id:String)->String:
	return DESCRIPTIONS.get(id,CONTACT_NAMES.get(id,HIT_STAGES.get(id,"")))
static func contact_move(w,move:String)->bool:
	return "Contact" in w.individual.catalog.get_record("moves",move).get("flags",[]) or w.Realtime.Program.melee(move) or move=="TACKLE"
static func physical_contact(w,move:String,hit:Dictionary)->bool:
	var p:Dictionary=hit.get("program",{})
	if p.is_empty():return contact_move(w,move)
	var impact:=impact_recipe(w,p,hit.get("rt",{}))
	return not impact.is_empty() and impact.get("carrier","") in ["body_contact","part_contact"]
static func status_proc(w,s:Dictionary,source:Dictionary,target:Dictionary,id:String,hit:int,move:String,carrier:String="")->void:
	if not target.alive or target.hp<=0 or target.status!="NONE":return
	var kind:String=CONTACT_STATUS[id]
	var roll:int=w.rng.randi_range(1,100)
	if roll>30:return
	var status:=kind if kind!="SPORE" else ("SLEEP" if roll<=11 else "PARALYSIS" if roll<=21 else "POISON")
	var types:Array=w.Realtime.TransformSkill.types(w,target)
	var target_ability:=ability(w,target)
	if w.Realtime.StatusSkill.immune(status,"SLEEPPOWDER" if kind=="SPORE" else move,types,target_ability,w.Realtime.Items.active_item(w,target)) or not w.Realtime.Program.EnvironmentSkill.status_guard(w,target,status).is_empty():return
	target.status=status;target.status_turns=w.Realtime.StatusSkill.DURATIONS[status]
	var receipt={"session":s.id,"hit":hit,"source":source.uid,"ability":id,"move":move,"roll":roll,"status":status,"duration":target.status_turns}
	if carrier!="":receipt.carrier=carrier
	w.event("ability_contact_status",target.uid,receipt)
	w.Realtime.StatusSkill.synchronize(w,s,source,target,status,"contact",hit)
	w.Relations.remember(source,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":id}})
static func stage_gain(w,s:Dictionary,a:Dictionary,axes:Dictionary,id:String,hit:int,source:String="")->void:
	if a.hp<=0 or not s.rt.motors.has(a.uid):return
	var changes:Dictionary={}
	for k in axes:changes[k]=w.Realtime.Secondary.adjust(s,s.rt.motors[a.uid],k,float(axes[k]))
	var data:Dictionary={"session":s.id,"tick":s.rt.ticks,"hit":hit,"ability":id,"changes":changes}
	if source!="":data.source=source
	w.event("ability_stage",a.uid,data)
	w.Relations.remember(w.animals[source] if source!="" else a,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":id}})
static func after_hit(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String,hit:int)->void:
	var source:=ability(w,a);var target:=ability(w,b)
	var witness:Dictionary={}
	var impact:Dictionary={};var physical:=false
	# Only recipients of a contact/element-specific effect need to decode
	# the physical lane. In particular ordinary hits never rebuild it twice.
	if source in CONTACT_STATUS or source=="TECHNICIAN" or target in CONTACT_STATUS or target in HIT_STAGES or target in ["CUTECHARM","AFTERMATH"]:
		var hits:Array=w.recent_events("hit")
		if not hits.is_empty() and hits.back().uid==b.uid and hits.back().data.get("serial")==hit and hits.back().data.get("attacker")==a.uid and hits.back().data.get("session")==s.id:witness=hits.back().data
		var program:Dictionary=witness.get("program",{})
		impact=impact_recipe(w,program,witness.get("rt",{}))
		physical=contact_move(w,move) if program.is_empty() else impact.get("carrier","") in ["body_contact","part_contact"]
		var c:Dictionary=w.Realtime.TransformSkill.SpecialBattle.paid_conversion(w,s,a,move)
		if not c.is_empty():physical=w.Realtime.TransformSkill.SpecialBattle.conversion_contact(c)
	if target=="CURSEDBODY" and a.hp>0 and w.Realtime.Secondary.rule("DISABLE").get("mode")=="disable":
		var motor:Dictionary=s.rt.motors[a.uid]
		if not w.Realtime.Secondary.restricted(s,a.uid,"disable"):
			var roll:int=w.rng.randi_range(1,100)
			if roll<=30:
				var restriction:Dictionary={"move":"DISABLE","locked":move,"serial":hit,"until":int(s.rt.ticks)+w.Realtime.Secondary.RESTRICTION}
				if not motor.has("restrictions"):motor.restrictions={}
				motor.restrictions.disable=restriction
				w.event("ability_cursed_body",a.uid,{"session":s.id,"source":b.uid,"hit":hit,"tick":s.rt.ticks,"roll":roll,"restriction":restriction})
				w.Relations.remember(b,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":target}})
	if target=="ANGERPOINT" and b.hp>0:
		var records:Array=w.recent_events("hit")
		if not records.is_empty() and records.back().data.get("serial")==hit and records.back().data.get("rt",{}).get("critical",false):
			stage_gain(w,s,b,{"attack":6.0-w.Realtime.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")},target,hit)
	if target=="CUTECHARM" and b.hp>0 and a.hp>0 and physical and w.Realtime.Secondary.can_attract(w,b,a):
		var roll:int=w.rng.randi_range(1,100)
		if roll<=30:
			var attack:Dictionary=s.rt.motors[a.uid].get("attack",{})
			if int(attack.get("id",0))>0:
				var p:Dictionary=w.Realtime.Program.EnvironmentSkill.target_offer(w,s,b,a,"ATTRACT",int(attack.id))
				if not p.is_empty():
					w.event("ability_cute_charm",a.uid,{"session":s.id,"hit":hit,"roll":roll,"condition":p})
					w.Relations.remember(b,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":target}})
	if source=="STENCH" and b.hp>0 and target!="INNERFOCUS" and w.Realtime.Secondary.rule(move).get("effect")!="flinch" and w.rng.randi_range(1,100)<=10:
		s.rt.motors[b.uid].flinch_until=int(s.rt.ticks)+w.Realtime.Secondary.FLINCH
		w.event("ability_stench",b.uid,{"session":s.id,"source":a.uid,"hit":hit,"tick":s.rt.ticks})
		if target=="STEADFAST":stage_gain(w,s,b,{"speed":1},target,hit)
	if target=="AFTERMATH" and b.hp<=0 and a.hp>0 and indirect_allowed(w,a) and physical and not s.ids.any(func(uid):return w.animals[uid].hp>0 and not s.rt.get("retired",{}).has(uid) and ability(w,w.animals[uid])=="DAMP"):
		var before:float=float(a.hp)+float(a.hp_residual)
		w.Vitals.harm(w,a,25.0)
		w.event("ability_aftermath",a.uid,{"session":s.id,"source":b.uid,"hit":hit,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":w.Vitals.maximum(a)})
		if a.hp==0:w.Motor.knockout_air(w,a);w.Realtime.note_knockout(s)
	if source not in CONTACT_STATUS and target not in CONTACT_STATUS and source not in HIT_STAGES and target not in HIT_STAGES and source!="TECHNICIAN":return
	var row:Dictionary=w.Realtime.Program.Capability.damage_record(impact) if not impact.is_empty() and w.Realtime.Program.Capability.internal(impact.base) else w.individual.catalog.get_record("moves",move)
	var mix:Dictionary=impact.get("mix",{str(row.get("type","NORMAL")):100})
	if source=="MOXIE" and b.hp<=0:stage_gain(w,s,a,{"attack":1},source,hit)
	if target=="WEAKARMOR" and int(row.get("category",0))==0:stage_gain(w,s,b,{"defense":-1,"speed":2},target,hit)
	if target=="JUSTIFIED" and int(mix.get("DARK",0))>0:stage_gain(w,s,b,{"attack":1},target,hit)
	if target=="RATTLED" and ["BUG","DARK","GHOST"].any(func(t):return int(mix.get(t,0))>0):stage_gain(w,s,b,{"speed":1},target,hit)
	if source=="TECHNICIAN" and int(row.get("base_damage",0))>0 and int(row.get("base_damage",0))<=60:
		w.Relations.remember(a,{"kind":"ability_revealed","minute":w.minute,"data":{"ability":source}})
	if not physical:return
	var carrier:String=impact.get("carrier","")
	if source=="POISONTOUCH":status_proc(w,s,a,b,source,hit,move,carrier)
	if target in ["FLAMEBODY","STATIC","POISONPOINT","EFFECTSPORE"]:status_proc(w,s,b,a,target,hit,move,carrier)
static func valid_contact_receipt(w,actors:Dictionary,e:Dictionary,prior:Dictionary)->bool:
	var d:Dictionary=e.data
	if not actors.has(e.uid) or not actors.has(d.get("source")) or not CONTACT_STATUS.has(d.get("ability")) or not d.get("session") is String or not w.Combat.integral(d.get("hit")) or not w.Combat.integral(d.get("roll")) or d.roll<1 or d.roll>30:return false
	if prior.is_empty():
		if not contact_move(w,str(d.get("move",""))) and d.get("carrier","") not in ["body_contact","part_contact"]:return false
	else:
		if not physical_contact(w,str(d.get("move","")),prior.data):return false
		if d.has("carrier") and impact_recipe(w,prior.data.get("program",{}),prior.data.get("rt",{})).get("carrier","")!=d.carrier:return false
	var kind:String=CONTACT_STATUS[d.ability]
	var status:=kind if kind!="SPORE" else ("SLEEP" if d.roll<=11 else "PARALYSIS" if d.roll<=21 else "POISON")
	if d.get("status")!=status or d.get("duration")!=w.Realtime.StatusSkill.DURATIONS[status]:return false
	if prior.is_empty():return true
	if prior.data.get("session")!=d.session or prior.data.get("move")!=d.move:return false
	return prior.uid==e.uid and prior.data.attacker==d.source if d.ability=="POISONTOUCH" else prior.uid==d.source and prior.data.attacker==e.uid
